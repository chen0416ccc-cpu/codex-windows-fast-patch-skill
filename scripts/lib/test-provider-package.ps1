# Verify the signed artifact, its block map and its extracted application files.
param(
  [Parameter(Mandatory=$true)][string]$staging,
  [Parameter(Mandatory=$true)][string]$expected,
  [Parameter(Mandatory=$true)][ValidateSet('patch','recovery')][string]$mode,
  [Parameter(Mandatory=$true)][string]$deploy,
  [ValidateSet('stock','v1','v2','v3','v4','v5','v6','v7','v8','stale-current')][string]$from
)
$ErrorActionPreference='Stop'
function Write-Log([string]$Message){Write-Host $Message}
function Fail([string]$Message){throw $Message}
. "$PSScriptRoot\asar-integrity.ps1"
. "$PSScriptRoot\msix-safe-install.ps1"
. "$PSScriptRoot\msix-payload.ps1"
$pkg=Get-AppxPackage -Name OpenAI.Codex | Sort-Object Version -Descending | Select-Object -First 1
if ($pkg.PackageFullName -cne $expected){throw 'Source changed'}
$original=$pkg.InstallLocation
$v=[version]$pkg.Version
if($mode -eq 'patch'){
  if(!$from){throw 'Missing source profile'}
  $short="OpenAI.Codex_$v-routing"
  $dir=Join-Path $staging "b\$short"
  $layout=Join-Path $dir 'package'
  $file=Join-Path $dir "artifacts\$($short)_patched.msix"
  $wanted=[version]::new($v.Major,$v.Minor,$v.Build,$v.Revision+1).ToString()
} else {
  $wanted=[version]::new($v.Major,$v.Minor,$v.Build,$v.Revision+2).ToString()
  $layout=Join-Path $staging 'r'
  $file=Join-Path $staging "original-recovery-$wanted.msix"
}
$info=Get-MsixManifestInfo -MsixPath $file
$sig=Get-AuthenticodeSignature -LiteralPath $file
if($sig.Status -ne 'Valid' -or $sig.SignerCertificate.Subject -cne $pkg.Publisher -or $info.Name -cne $pkg.Name -or $info.Publisher -cne $pkg.Publisher -or $info.Version.ToString() -cne $wanted -or $info.Architecture -ine $pkg.Architecture){throw 'Unexpected identity or signature'}
Assert-AsarIntegrityConsistent -ExePath "$layout\app\ChatGPT.exe" -AppRoot "$layout\app"
if($mode -eq 'patch'){
  $checker=Join-Path (Split-Path -Parent $PSScriptRoot) 'patch-provider-routing.cjs'
  foreach($target in @($original,$layout)){
    $test=& node $checker --inspect "$target\app\resources\app.asar"
    if($LASTEXITCODE -ne 0){throw 'Routing profile inspection failed'}
    $inspection=$test | ConvertFrom-Json
    $expectedFrom=if($target -ceq $original){$from}else{'current'}
    if($inspection.profile -cne ($v.ToString(3)+'.0') -or $inspection.from -cne $expectedFrom -or $inspection.modules -ne 6){throw 'Routing profile or source changed'}
  }
}
$payload=Test-MsixPayload -Path $file
$zip=[IO.Compression.ZipFile]::OpenRead($file)
$hashes=[ordered]@{}
$sha=[Security.Cryptography.SHA256]::Create()
try{
 foreach($part in @('app\resources\app.asar','app\resources\webview.asar','app\ChatGPT.exe','app\resources\codex.exe')){
  $entry=$zip.GetEntry($part.Replace('\','/'))
  if(!$entry){$entry=$zip.GetEntry($part)}
  if(!$entry){throw "Entry missing: $part"}
  $data=$entry.Open()
  try{$packed=[BitConverter]::ToString($sha.ComputeHash($data)).Replace('-','')}finally{$data.Dispose()}
  $inputHash=(Get-FileHash -LiteralPath (Join-Path $original $part)).Hash
  if((Get-FileHash -LiteralPath (Join-Path $layout $part)).Hash -cne $packed){throw "MSIX readback mismatch: $part"}
  $shouldMatch = ($mode -eq 'recovery' -or $part -eq 'app\resources\codex.exe')
  if($shouldMatch -ne ($inputHash -ceq $packed)){throw "Unexpected source comparison: $part"}
  $hashes[$part]=$packed
 }
} finally {$zip.Dispose(); $sha.Dispose()}
[ordered]@{path=$file;source=$expected;profile=($v.ToString(3)+'.0');version=$wanted;files=$payload.Files;blocks=$payload.Blocks;sha256=(Get-FileHash -LiteralPath $file).Hash;hashes=$hashes;signer=$sig.SignerCertificate.Thumbprint} | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath "$deploy\$mode.json" -Encoding UTF8
Write-Host "Validated $mode version $wanted, signature=$($sig.Status) files=$($payload.Files) blocks=$($payload.Blocks) content=ok"
