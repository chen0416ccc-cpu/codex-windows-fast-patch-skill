param([Parameter(Mandatory = $true)][string]$TemporaryRoot)
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'lib\msix-payload.ps1')
Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem

$base = [IO.Path]::GetFullPath($TemporaryRoot).TrimEnd('\')
$root = Join-Path $base ('msix-payload-' + [guid]::NewGuid().ToString('N'))
if (-not $root.StartsWith($base + '\', [StringComparison]::OrdinalIgnoreCase)) { throw 'test path escaped temporary root' }
New-Item -ItemType Directory -Path $root -Force | Out-Null
function New-Fixture([string]$Name, [switch]$Corrupt, [switch]$Missing, [switch]$Extra, [switch]$Empty) {
  $path = Join-Path $root ($Name + '.msix')
  $bytes = [Text.Encoding]::UTF8.GetBytes(('a' * 65536) + 'end')
  if ($Empty) { $bytes = New-Object byte[] 0 }
  $sha = [Security.Cryptography.SHA256]::Create()
  $blocks = ''
  for ($offset = 0; $offset -lt $bytes.Length; $offset += 65536) {
    $length = [Math]::Min(65536, $bytes.Length - $offset)
    $hash = [Convert]::ToBase64String($sha.ComputeHash($bytes, $offset, $length))
    $blocks += '<Block Hash="' + $hash + '"/>'
  }
  $sha.Dispose()
  $xml = '<BlockMap xmlns="http://schemas.microsoft.com/appx/2010/blockmap" HashMethod="http://www.w3.org/2001/04/xmlenc#sha256"><File Name="app\@scope\file.bin" Size="' + $bytes.Length + '" LfhSize="0">' + $blocks + '</File></BlockMap>'
  if ($Corrupt) { $bytes[65536] = $bytes[65536] -bxor 1 }
  $zip = [IO.Compression.ZipFile]::Open($path, [IO.Compression.ZipArchiveMode]::Create)
  try {
    $entry = $zip.CreateEntry('AppxBlockMap.xml')
    $writer = [IO.StreamWriter]::new($entry.Open()); $writer.Write($xml); $writer.Dispose()
    if (-not $Missing) {
      $entry = $zip.CreateEntry('app/%40scope/file.bin')
      $s = $entry.Open(); $s.Write($bytes, 0, $bytes.Length); $s.Dispose()
    }
    $null = $zip.CreateEntry('AppxMetadata/CodeIntegrity.cat')
    if ($Extra) { $null = $zip.CreateEntry('unmapped.bin') }
  } finally { $zip.Dispose() }
  return $path
}
function Assert-Fails([scriptblock]$Action, [string]$Pattern) {
  try { & $Action | Out-Null } catch {
    if ($_.Exception.Message -notlike $Pattern) { throw }
    return
  }
  throw "expected failure: $Pattern"
}
try {
  $src = Join-Path $root 'source'
  $dst = Join-Path $root 'copy'
  foreach ($dir in @($src, $dst)) {
    $resource = New-Item -ItemType Directory -Path (Join-Path $dir 'app\resources') -Force
    [IO.File]::WriteAllText((Join-Path $resource.FullName 'app.asar'), 'app')
  }
  Assert-DesktopArchiveCopy $src $dst
  $webview = Join-Path $dst 'app\resources\webview.asar'
  [IO.File]::WriteAllText($webview, 'view')
  Assert-Fails { Assert-DesktopArchiveCopy $src $dst } '*Unexpected*webview.asar*'
  [IO.File]::WriteAllText((Join-Path $src 'app\resources\webview.asar'), 'view')
  Assert-DesktopArchiveCopy $src $dst
  [IO.File]::WriteAllText($webview, 'viEw')
  Assert-Fails { Assert-DesktopArchiveCopy $src $dst } '*original webview.asar bytes*'
  Remove-Item -LiteralPath $webview
  Assert-Fails { Assert-DesktopArchiveCopy $src $dst } '*original webview.asar bytes*'
  [IO.File]::WriteAllText((Join-Path $dst 'app\resources\app.asar'), 'aPp')
  Assert-Fails { Assert-DesktopArchiveCopy $src $dst } '*original app.asar bytes*'

  # Exercise the real reuse branch without signing or deploying anything.
  $tokens = $null; $errors = $null
  $ast = [Management.Automation.Language.Parser]::ParseFile((Join-Path $PSScriptRoot 'patch_codex_fast_mode_windows_msix.ps1'), [ref]$tokens, [ref]$errors)
  if ($errors.Count) { throw 'patcher parse failed' }
  $copyFn = $ast.Find({ param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Copy-PackageLayout' }, $true)
  . ([scriptblock]::Create($copyFn.Extent.Text))
  function Write-Log([string]$Message) {}
  $ForceRebuild = $false
  $record = Join-Path $root 'desktop-archives.sha256'
  $app = Join-Path $dst 'app\resources\app.asar'
  [IO.File]::WriteAllText($app, 'app')
  [IO.File]::WriteAllText($webview, 'view')
  $original = Copy-PackageLayout $src $dst $record
  if ($original -cne (Get-DesktopArchiveHashes $src) -or (Test-Path -LiteralPath $record)) { throw 'Original reuse failed' }
  [IO.File]::WriteAllText($app, 'proxy')
  Assert-Fails { Copy-PackageLayout $src $dst $record } '*ForceRebuild*'
  Save-DesktopArchiveRecord $record $original $dst
  if ((Copy-PackageLayout $src $dst $record) -cne $original) { throw 'Proxy-only reuse failed' }
  [IO.File]::WriteAllText($webview, 'modified')
  Assert-Fails { Copy-PackageLayout $src $dst $record } '*ForceRebuild*'
  Save-DesktopArchiveRecord $record $original $dst
  if ((Copy-PackageLayout $src $dst $record) -cne $original) { throw 'Updated split reuse failed' }
  Assert-Fails { Assert-DesktopArchiveCopy $src $dst } '*original app.asar bytes*'
  [IO.File]::WriteAllText($app, 'changed')
  Assert-Fails { Copy-PackageLayout $src $dst $record } '*ForceRebuild*'
  [IO.File]::WriteAllText($app, 'proxy')
  [IO.File]::WriteAllText((Join-Path $src 'app\resources\app.asar'), 'new source')
  Assert-Fails { Copy-PackageLayout $src $dst $record } '*ForceRebuild*'
  [IO.File]::WriteAllText((Join-Path $src 'app\resources\app.asar'), 'app')
  [IO.File]::WriteAllText($record, 'truncated')
  Assert-Fails { Copy-PackageLayout $src $dst $record } '*ForceRebuild*'
  [IO.File]::Delete($webview)
  Assert-Fails { Save-DesktopArchiveRecord $record $original $dst } '*layout changed*'
  [IO.File]::Delete((Join-Path $src 'app\resources\webview.asar'))
  $legacy = Get-DesktopArchiveHashes $src
  Save-DesktopArchiveRecord $record $legacy $dst
  if ((Copy-PackageLayout $src $dst $record) -cne $legacy) { throw 'Single archive reuse failed' }

  $valid = New-Fixture 'valid'
  $v = Test-MsixPayload $valid
  if ($v.Files -ne 1 -or $v.Blocks -ne 2) { throw 'valid fixture counts differ' }
  $v = Test-MsixPayload (New-Fixture 'empty' -Empty)
  if ($v.Files -ne 1 -or $v.Blocks -ne 0) { throw 'empty-file fixture counts differ' }
  $bad = New-Fixture 'corrupt' -Corrupt
  Assert-Fails { Test-MsixPayload $bad } '*block hash mismatch*block=1*'
  Assert-Fails { Test-MsixPayload (New-Fixture 'missing' -Missing) } '*payload is missing*'
  Assert-Fails { Test-MsixPayload (New-Fixture 'extra' -Extra) } '*unmapped MSIX payload*'

  # Exercise the actual installation function with deployment/process stubs.
  $fn = $ast.Find({ param($n) $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Install-PatchedPackage' }, $true)
  . ([scriptblock]::Create($fn.Extent.Text))
  $Launch = $false; $NoLaunch = $true
  function Stop-CodexDesktopProcesses { throw 'unexpected process stop' }
  function Remove-AppxPackage { throw 'unexpected package removal' }
  function Add-AppxPackage { throw 'deployment must use shared guarded installer' }
  function Invoke-TransactionalMsixInstall {
    param($MsixPath, $PackageName)
    $script:deployments++
    if ($PackageName -ne 'test') { throw 'package identity was not forwarded' }
    if ($script:deploymentFails) { throw 'test deployment failed' }
    [pscustomobject]@{ PackageFullName = 'test-updated-package' }
  }
  $script:deployments = 0
  Assert-Fails { Install-PatchedPackage $bad 'test' } '*block hash mismatch*'
  if ($script:deployments -ne 0) { throw 'corrupt package reached deployment' }
  $script:deploymentFails = $true
  Assert-Fails { Install-PatchedPackage $valid 'test' } 'test deployment failed'
  if ($script:deployments -ne 1) { throw 'deployment failure path differs' }
  $script:deploymentFails = $false
  Install-PatchedPackage $valid 'test'
  if ($script:deployments -ne 2) { throw 'valid package did not reach guarded deployment' }
  Write-Output 'MSIX_PAYLOAD_TESTS_PASSED cases=25'
} finally {
  if (Test-Path -LiteralPath $root) { Remove-Item -LiteralPath $root -Recurse -Force }
}
