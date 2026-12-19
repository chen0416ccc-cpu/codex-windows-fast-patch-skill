[CmdletBinding()]
param([Parameter(Mandatory = $true)][string]$HelperPath)

$ErrorActionPreference = 'Stop'
$patcher = Join-Path $PSScriptRoot 'patch-computer-use-helper-win10.ps1'
$baseline = '0D89485AE06573C5F65DB35C6E3999C338F2F1B08BEABEA9F9EB429C448E41CD'
$expected = 'BAF8C5542B41B167EA04BA46C864C445F1365BBC096F1C9646748FCFF3E106E3'
$skyVersion = '0.7.21'
if ((Get-FileHash -LiteralPath $HelperPath).Hash -eq 'D8CC8D34C32FD9D84014ECE633A2F181F3118FD9B687CA9CA5791BA24085A27F') {
  $baseline = 'D8CC8D34C32FD9D84014ECE633A2F181F3118FD9B687CA9CA5791BA24085A27F'
  $expected = '9192AA5FE33ED1A7CFAE98DD2E27746E413217D7B91116022A30A727C5B6211C'
  $skyVersion = '0.8.0'
}
if ((Get-FileHash -LiteralPath $HelperPath).Hash -eq '978003CC9EAB90CF23D90E646152406CBF681B09CC78E16164F9E97D5D1FB00A') {
  $baseline = '978003CC9EAB90CF23D90E646152406CBF681B09CC78E16164F9E97D5D1FB00A'
  $expected = 'A6DE607E79BFCEA329FEDAC1E010B0B41646D969DE6187935E76C47878F05696'
  $skyVersion = '0.8.0'
}
if ((Get-FileHash -LiteralPath $HelperPath).Hash -eq '430D2BDE630C996ED897166377A0C39C10EDF8A8FA0587FEE1A674B28AA3CB6F') {
  $baseline = '430D2BDE630C996ED897166377A0C39C10EDF8A8FA0587FEE1A674B28AA3CB6F'
  $expected = '2A3FDED00D316901F69AB71C10A2D3655596328DDC0A60CC57E7D1CA3919099F'
  $skyVersion = '0.8.1'
}
function Assert-Equal($actual, $wanted, [string]$message) {
  if ($actual -ne $wanted) { throw "$message`: actual=$actual expected=$wanted" }
}
Assert-Equal (Get-FileHash -LiteralPath $HelperPath).Hash $baseline 'baseline fixture'
$temporaryBase = [IO.Path]::GetFullPath([IO.Path]::GetTempPath())
$testRoot = Join-Path $temporaryBase ('codex-window-capture-test-' + [guid]::NewGuid().ToString('N'))
if (-not ([IO.Path]::GetFullPath($testRoot)).StartsWith($temporaryBase.TrimEnd('\') + '\', [StringComparison]::OrdinalIgnoreCase)) {
  throw 'Test directory escaped temporary root'
}
try {
  $skyRoot = Join-Path $testRoot 'sky'
  $testHelper = Join-Path $skyRoot 'bin\windows\codex-computer-use.exe'
  $backupRoot = Join-Path $testRoot 'state'
  New-Item -ItemType Directory -Path (Split-Path -Parent $testHelper) -Force | Out-Null
  Copy-Item -LiteralPath $HelperPath -Destination $testHelper
  [IO.File]::WriteAllText((Join-Path $skyRoot 'package.json'), ('{"version":"' + $skyVersion + '"}'))
  $argsForPatch = @{HelperPath=$testHelper; CodexHome=$backupRoot; WindowCapture=$true}
  $before = @(& $patcher @argsForPatch) | Select-Object -Last 1
  Assert-Equal $before.State 'original-patchable' 'overlay input status'
  Assert-Equal (@(& $patcher @argsForPatch -ComputeCandidateHash) | Select-Object -Last 1) $expected 'candidate hash'
  if ($before.WindowsBuild -ge 22000) {
    $rejected = $false
    try { & $patcher @argsForPatch -Install } catch { $rejected = $_.Exception.Message -like '*limited to Windows 10*' }
    Assert-Equal $rejected $true 'Windows 11 install guard'
    Assert-Equal (Get-FileHash -LiteralPath $testHelper).Hash $baseline 'Windows 11 changed the fixture'
    # Simulate only the OS query for the isolated file lifecycle. Never run the helper.
    function Get-CimInstance {
      param([string]$ClassName, $ErrorAction)
      if ($ClassName -ne 'Win32_OperatingSystem') { throw 'Unexpected CIM request' }
      [pscustomobject]@{BuildNumber=19045}
    }
    Write-Output 'Using a simulated Windows 10 OS query for temporary copies only.'
  }
  & $patcher @argsForPatch -Install -WhatIf
  Assert-Equal (Get-FileHash -LiteralPath $testHelper).Hash $baseline 'WhatIf modified fixture'
  & $patcher @argsForPatch -Install
  $after = @(& $patcher -HelperPath $testHelper -CodexHome $backupRoot) | Select-Object -Last 1
  Assert-Equal $after.State 'patched' 'ordinary verification must recognize overlay'
  Assert-Equal $after.Sha256 $expected 'installed candidate hash'
  Assert-Equal (Get-FileHash -LiteralPath $after.BackupPath).Hash $baseline 'overlay rollback baseline'
  & $patcher -HelperPath $testHelper -CodexHome $backupRoot -Install
  Assert-Equal (Get-FileHash -LiteralPath $testHelper).Hash $expected 'ordinary repair must preserve overlay'
  & $patcher @argsForPatch -Rollback
  Assert-Equal (Get-FileHash -LiteralPath $testHelper).Hash $baseline 'rollback must preserve earlier compatibility patch'
  & $patcher @argsForPatch -Rollback
  $bytes = [IO.File]::ReadAllBytes($testHelper)
  $bytes[$bytes.Length - 1] = $bytes[$bytes.Length - 1] -bxor 1
  [IO.File]::WriteAllBytes($testHelper, $bytes)
  $unknownHash = (Get-FileHash -LiteralPath $testHelper).Hash
  $rejected = $false
  try { & $patcher @argsForPatch -Install } catch { $rejected = $_.Exception.Message -like '*unsupported helper SHA-256*' }
  Assert-Equal $rejected $true 'unknown fixture must be rejected'
  Assert-Equal (Get-FileHash -LiteralPath $testHelper).Hash $unknownHash 'unknown fixture must remain unchanged'
  Assert-Equal (Get-FileHash -LiteralPath $HelperPath).Hash $baseline 'source fixture changed'
  Write-Output 'WINDOW_CAPTURE_LIFECYCLE_TESTS_PASSED; runtime occlusion validation is separate'
} finally {
  if (Test-Path -LiteralPath $testRoot) { Remove-Item -LiteralPath $testRoot -Recurse -Force }
}
