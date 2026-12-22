# Only runs created by start-provider-routing-repair.ps1 have these markers.
# The elevated copy is pinned in the same plan as the installation helpers.
function Get-ProviderStagePath([string]$Run) {
  $full = Assert-RepairLocalDirectory -Path $Run
  $id = Split-Path -Leaf $full
  $parent = Split-Path -Parent $full
  if ($full -ine $Run -or $id -cnotmatch '^[0-9a-f]{32}$' -or
      (Split-Path -Leaf $parent) -ine 'provider-routing-runs') {
    throw 'Unexpected provider run directory.'
  }
  $layout = Get-RepairStorageLayout -DataRoot (Split-Path -Parent $parent)
  $stage = Join-Path $layout.TemporaryRoot ('pr-' + $id.Substring(0,10))
  if ($Run.StartsWith($stage+'\',[StringComparison]::OrdinalIgnoreCase)) { throw 'Overlapping run and stage.' }
  return $stage
}

function Set-ProviderArtifactMarker([string]$Path,[string]$Run) {
  $full = Assert-RepairLocalDirectory -Path $Path
  $marker = Join-Path $full '.cwfp-owner'
  $file = [IO.File]::Open($marker,'CreateNew','Write','None')
  try {
    $bytes = [Text.Encoding]::UTF8.GetBytes($Run)
    $file.Write($bytes,0,$bytes.Length)
  } finally { $file.Dispose() }
}

function Assert-ProviderTree([string]$Path,[string]$Run) {
  $full = Assert-RepairLocalDirectory -Path $Path
  if ($full -ine $Path) { throw 'Ambiguous artifact directory.' }
  $marker = Get-Item -LiteralPath (Join-Path $full '.cwfp-owner') -Force -ErrorAction Stop
  if ($marker.PSIsContainer -or ($marker.Attributes -band [IO.FileAttributes]::ReparsePoint) -or
      $marker.Length -gt 4096 -or [IO.File]::ReadAllText($marker.FullName) -cne $Run) {
    throw 'Provider artifact ownership mismatch.'
  }
  foreach ($p in Get-CimInstance -ClassName Win32_Process -ErrorAction Stop) {
    if ($p.ProcessId -eq $PID) { continue }
    foreach ($v in @($p.ExecutablePath,$p.CommandLine)) {
      if ($v -and $v.Replace('/','\').IndexOf($full,[StringComparison]::OrdinalIgnoreCase) -ge 0) {
        throw "Provider artifacts in use by PID $($p.ProcessId)."
      }
    }
  }
  return Get-RepairTreeSnapshot -Path $full
}

function Clear-ProviderArtifacts {
  [CmdletBinding(DefaultParameterSetName='Installed')]
  param(
    [Parameter(Mandatory)][string]$Run,
    [Parameter(Mandatory,ParameterSetName='Preview')][ValidateSet('patched','already-patched')][string]$Preview,
    [Parameter(Mandatory,ParameterSetName='Installed')]$Plan,
    [Parameter(Mandatory,ParameterSetName='Installed')]$State,
    [Parameter(ParameterSetName='Preview')][switch]$KeepArtifacts
  )
  $stage = Get-ProviderStagePath $Run
  $targets = @($stage)
  $backupStatus = 'none'
  if ($PSCmdlet.ParameterSetName -eq 'Installed') {
    if ($State.stage -cne 'installed' -or $Plan.id -cnotmatch '^[0-9a-f]{32}$' -or $State.run -cne $Plan.id -or
        $State.windowSeen -isnot [bool] -or !$State.windowSeen -or $State.coreSeen -isnot [bool] -or !$State.coreSeen -or
        [int]$State.desktopPid -le 0 -or !$State.version -or $State.version -cne $Plan.patch.version -or $State.error) {
      throw 'Incomplete provider installation evidence. Retaining artifacts.'
    }
    if ($Plan.keepArtifacts -isnot [bool] -or $Plan.removeRunBackup -isnot [bool]) {
      throw 'Unknown artifact policy.'
    }
    $backupStatus = 'retained'
    if ($Plan.keepArtifacts) { return 'retained-requested' }
    if (![IO.Path]::GetFullPath($Plan.patch.path).StartsWith("$stage\b\",[StringComparison]::OrdinalIgnoreCase) -or
        $Plan.patch.path -ine [IO.Path]::GetFullPath($Plan.patch.path) -or
        $Plan.recovery.path -ine (Join-Path $stage "original-recovery-$($Plan.recovery.version).msix")) {
      throw 'Stage does not match the verified plan.'
    }
    if ($Plan.removeRunBackup) {
      $leaf = Split-Path -Leaf $Plan.backup
      if ($leaf -notmatch '^\d{8}-\d{6}(-[0-9a-f]{8})?$' -or
          $Plan.backup -ine (Join-Path $Run "backup\$leaf")) { throw 'Unexpected snapshot path.' }
      $targets += $Plan.backup
      $backupStatus = 'removed'
    }
  } elseif ($KeepArtifacts) { return 'retained-requested' }
  $allowed = @('.cwfp-owner','d','t','node-compile-cache','npm-cache','codex-windows-sdk-buildtools','windowssdk')
  if ($PSCmdlet.ParameterSetName -eq 'Installed') {
    $allowed += @('b','r','verify',(Split-Path -Leaf $Plan.recovery.path))
  }
  $snapshotNames = @('.cwfp-owner','config.toml','mcp_servers.json','chrome-native-hosts.json','skills','marketplaces',
    'manifest.json','.codex-global-state.json','session_index.jsonl','state_5.sqlite','cwfp-provider-routing-v1.sqlite')
  $sizes = @{}
  foreach ($target in $targets) {
    $sizes[$target] = Assert-ProviderTree $target $Run
    $names = if ($target -ieq $stage) { $allowed } else { $snapshotNames }
    foreach ($child in Get-ChildItem -LiteralPath $target -Force -ErrorAction Stop) {
      if ($child.Name -notin $names) { throw "Unknown provider artifact $($child.Name)." }
    }
  }
  [long]$bytes = 0
  foreach ($target in $targets) {
    $check = Assert-ProviderTree $target $Run
    $original = $sizes[$target]
    if ($check.Bytes -ne $original.Bytes -or $check.Files -ne $original.Files -or $check.Directories -ne $original.Directories) {
      throw 'Provider artifacts changed during cleanup.'
    }
    Remove-DirectoryTreeRobust -Path $target
    $bytes += $check.Bytes
  }
  return "stage=removed backup=$backupStatus bytes=$bytes"
}
