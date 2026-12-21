# Run in a fresh Windows PowerShell process after building the update.
param(
  [Parameter(Mandatory=$true)][string]$Stage,
  [Parameter(Mandatory=$true)][string]$Expected,
  [Parameter(Mandatory=$true)][string]$Run,
  [Parameter(Mandatory=$true)][ValidatePattern('^[0-9A-Fa-f]{40}$')][string]$Signer
)
$Scripts=Split-Path -Parent $PSScriptRoot
$ErrorActionPreference='Stop'
$env:TEMP=$Stage
$env:TMP=$Stage
function Write-Log([string]$Message){Write-Host $Message}
. "$Scripts\lib\msix-safe-install.ps1"
. "$Scripts\lib\msix-payload.ps1"
function Find-SdkTool {
  param([string]$Name)
  $roots = @(
    (Join-Path $env:TEMP 'codex-windows-sdk-buildtools'),
    (Join-Path $env:USERPROFILE '.nuget\packages\microsoft.windows.sdk.buildtools'),
    (Join-Path ([Environment]::GetEnvironmentVariable('ProgramFiles(x86)')) 'Windows Kits\10\bin'),
    (Join-Path $env:ProgramFiles 'Windows Kits\10\bin')
  ) | Where-Object { $_ -and (Test-Path -LiteralPath $_) }
  foreach ($root in $roots) {
    $tool = Get-ChildItem -LiteralPath $root -Recurse -Filter $Name -File -ErrorAction SilentlyContinue |
      Where-Object { $_.FullName -match '\\x64\\' } |
      Sort-Object FullName -Descending |
      Select-Object -First 1
    if ($tool) { return $tool.FullName }
  }
  throw "Windows SDK tool not found after patch preparation: $Name"
}
function Copy-RecoveryPackageLayout {
  param(
    [string]$SourceRoot,
    [string]$DestinationRoot
  )
  New-Item -ItemType Directory -Force -Path $DestinationRoot | Out-Null
  & robocopy.exe $SourceRoot $DestinationRoot /E /COPY:DAT /DCOPY:DAT /XJ /R:2 /W:1 /NFL /NDL /NJH /NJS /NP | Out-Null
  if ($LASTEXITCODE -gt 7) {
    throw "Recovery package copy failed with robocopy exit code $LASTEXITCODE"
  }
  foreach ($relativePath in @('AppxSignature.p7x', 'AppxBlockMap.xml', 'AppxMetadata\CodeIntegrity.cat')) {
    $path = Join-Path $DestinationRoot $relativePath
    if (Test-Path -LiteralPath $path -PathType Leaf) {
      Remove-Item -LiteralPath $path -Force
    }
  }
  $sourceAsar = Join-Path $SourceRoot 'app\resources\app.asar'
  $recoveryAsar = Join-Path $DestinationRoot 'app\resources\app.asar'
  if (-not (Test-Path -LiteralPath $recoveryAsar -PathType Leaf) -or
      (Get-FileHash -LiteralPath $sourceAsar -Algorithm SHA256).Hash -cne
      (Get-FileHash -LiteralPath $recoveryAsar -Algorithm SHA256).Hash) {
    throw 'The recovery package does not preserve the original app.asar bytes.'
  }
}
$pkg=Get-AppxPackage -Name OpenAI.Codex | Sort-Object Version -Descending | Select-Object -First 1
if ($pkg.PackageFullName -cne $Expected) {throw 'Source changed'}
$src=$pkg.InstallLocation
$files=@('app\resources\app.asar','app\resources\webview.asar','app\ChatGPT.exe','app\resources\codex.exe')
$recoveryRoot=Join-Path $Stage 'r'
$v=[version]$pkg.Version
if($v.Revision -ge 65534){throw 'Not enough revision numbers for a recovery package'}
$patchVersion=[version]::new($v.Major,$v.Minor,$v.Build,$v.Revision+1)
$recoveryVersion=[version]::new($v.Major,$v.Minor,$v.Build,$v.Revision+2)
$recovery=Join-Path $Stage "original-recovery-$recoveryVersion.msix"
if ((Test-Path -LiteralPath $recoveryRoot) -or (Test-Path -LiteralPath $recovery)){throw 'Existing recovery'}
Copy-RecoveryPackageLayout -SourceRoot $src -DestinationRoot $recoveryRoot
foreach($rel in $files){
  if((Get-FileHash -LiteralPath (Join-Path $src $rel)).Hash -cne (Get-FileHash -LiteralPath (Join-Path $recoveryRoot $rel)).Hash){throw "Recovery files changed $rel"}
}
$ver=Set-MsixUpdateVersion -ManifestPath (Join-Path $recoveryRoot 'AppxManifest.xml') -MinimumVersion ($patchVersion)
if ($ver -ne $recoveryVersion){throw 'Incorrect recovery version'}
$makeAppx=Find-SdkTool 'makeappx.exe'
$signtool=Find-SdkTool 'signtool.exe'
foreach($tool in @($makeAppx,$signtool)){
  $sig=Get-AuthenticodeSignature -LiteralPath $tool
  if ($sig.Status -ne 'Valid' -or $sig.SignerCertificate.Subject -notlike '*Microsoft Corporation*'){throw "Invalid Windows SDK tool $tool"}
}
$cert=Get-Item -LiteralPath "Cert:\CurrentUser\My\$Signer"
if(!$cert.HasPrivateKey -or $cert.Subject -cne $pkg.Publisher -or $cert.NotAfter -le (Get-Date)){throw 'Invalid signing certificate'}
& $makeAppx pack /d $recoveryRoot /p $recovery /o /ml 1610612736 *> "$Run\recovery-pack.log"
if($LASTEXITCODE -ne 0){throw "Recovery failed to pack: $LASTEXITCODE"}
& $signtool sign /fd SHA256 /sha1 $cert.Thumbprint $recovery
if($LASTEXITCODE -ne 0){throw 'Recovery signature failed'}
$sig=Get-AuthenticodeSignature -LiteralPath $recovery
if($sig.Status -ne 'Valid' -or $sig.SignerCertificate.Subject -cne $pkg.Publisher -or $sig.SignerCertificate.Thumbprint -cne $Signer){throw 'Recovery preflight failed'}
$payload=Test-MsixPayload -Path $recovery
Write-Output "Recovery signed, payload validated: $ver $($payload.Files) files $($payload.Blocks) blocks"
