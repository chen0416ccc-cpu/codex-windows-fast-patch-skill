# The launcher runs without elevation. Query all-user registrations only in
# the independent elevated worker, before preparation and again before install.
function Get-RepairSourceFingerprint {
  param([Parameter(Mandatory = $true)]$Package)
  function Fail([string]$Message) { throw $Message }
  $app = [IO.Path]::GetFullPath((Join-Path $Package.InstallLocation 'app')).TrimEnd('\')
  $entry = Get-InstalledAppxApplicationEntry -Package $Package
  $exe = [IO.Path]::GetFullPath($entry.Executable)
  if (-not $exe.StartsWith($app + '\', [StringComparison]::OrdinalIgnoreCase)) {
    throw 'Desktop launcher is outside the registered application directory.'
  }
  $paths = @($exe, (Join-Path $app 'resources\app.asar'), (Join-Path $app 'resources\codex.exe'))
  $webview = Join-Path $app 'resources\webview.asar'
  if (Test-Path -LiteralPath $webview) { $paths += $webview }

  $parts = @([string]$Package.PackageFullName)
  foreach ($path in $paths) {
    $file = Get-Item -LiteralPath $path -Force -ErrorAction Stop
    if ($file.PSIsContainer -or ($file.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
      throw "Expected a regular Desktop file at $path"
    }
    # Windows PowerShell may skip Get-FileHash path resolution under -WhatIf.
    # Open a read-only stream so preview and install hash the very same files.
    $inputFile = [IO.File]::OpenRead($path)
    try { $hash = (Get-FileHash -InputStream $inputFile -Algorithm SHA256 -ErrorAction Stop).Hash }
    finally { $inputFile.Dispose() }
    if ($hash -notmatch '^[a-f0-9]{64}$') { throw "Missing Desktop file hash for $path" }
    $parts += $path.Substring($app.Length) + '=' + $hash
  }
  $stream = [IO.MemoryStream]::new([Text.Encoding]::UTF8.GetBytes(($parts -join '|')))
  try { return (Get-FileHash -InputStream $stream -Algorithm SHA256 -ErrorAction Stop).Hash }
  finally { $stream.Dispose() }
}

function Assert-RepairSourceUnchanged {
  param(
    [Parameter(Mandatory = $true)]$Package,
    [Parameter(Mandatory = $true)][string]$UserSid,
    [Parameter(Mandatory = $true)][string]$ExpectedFingerprint
  )
  if ([string]$Package.Status -ne 'Ok' -or (Get-RepairSourceFingerprint $Package) -cne $ExpectedFingerprint) {
    throw 'Registered Desktop package or its contents changed. Review the current build before retrying.'
  }
  foreach ($other in @(Get-AppxPackage -Name OpenAI.Codex -AllUsers -ErrorAction Stop)) {
    if ([version]$other.Version -le [version]$Package.Version) { continue }
    foreach ($registration in @($other.PackageUserInformation)) {
      $id = $registration.UserSecurityId
      if (-not $id) { continue }
      $sid = if ($id.PSObject.Properties['Sid']) { [string]$id.Sid }
        elseif ($id.PSObject.Properties['Value']) { [string]$id.Value }
        else { [string]$id }
      $state = [string]$registration.InstallState
      if (($sid -eq 'S-1-5-18' -and $state -eq 'Staged') -or
          ($sid -eq $UserSid -and $state -in @('Staged', 'Installed'))) {
        throw "A newer Desktop package is pending or installed: $($other.PackageFullName). Review it before retrying."
      }
    }
  }
}
