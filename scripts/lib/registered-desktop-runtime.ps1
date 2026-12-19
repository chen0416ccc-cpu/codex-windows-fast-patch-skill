function Get-RegisteredCodexDesktopPackage {
  $packages = @(Get-AppxPackage -Name OpenAI.Codex -ErrorAction Stop | Where-Object Name -EQ 'OpenAI.Codex')
  if ($packages.Count -ne 1 -or $packages[0].Status -ne 'Ok' -or -not $packages[0].InstallLocation) {
    throw 'Cannot identify one healthy, registered OpenAI.Codex Desktop package.'
  }
  return $packages[0]
}

function Get-RegisteredDesktopRuntimePaths {
  param([Parameter(Mandatory=$true)]$Package)
  $resources = Join-Path $Package.InstallLocation 'app\resources'
  $bin = Join-Path $resources 'cua_node\bin'
  return [pscustomobject]@{
    Resources = $resources; Bin = $bin; Cli = (Join-Path $resources 'codex.exe')
    Node = (Join-Path $bin 'node.exe'); NodeRepl = (Join-Path $bin 'node_repl.exe')
  }
}

function Get-DesktopProcessRuntimeEvidence {
  param(
    [string]$DesktopPath,
    [object[]]$Processes
  )
  $byId = @{}
  foreach ($process in $Processes) { $byId[[int]$process.ProcessId] = $process }
  $backends = @($Processes | Where-Object {
    $parent = $byId[[int]$_.ParentProcessId]
    $_.Name -eq 'codex.exe' -and $_.ExecutablePath -and $_.CommandLine -match '(?i)(?:^|\s)app-server(?:\s|$)' -and
    $parent -and $parent.ExecutablePath -ieq $DesktopPath -and $parent.SessionId -eq $_.SessionId -and
    $parent.CreationDate -and $_.CreationDate -and $parent.CreationDate -le $_.CreationDate
  })
  $repls = @(foreach ($process in $Processes) {
    if ($process.Name -ine 'node_repl.exe' -or -not $process.ExecutablePath) { continue }
    $ancestor = $process
    for ($depth = 0; $depth -lt 8; $depth++) {
      $parent = $byId[[int]$ancestor.ParentProcessId]
      if (-not $parent -or $parent.SessionId -ne $process.SessionId -or
          -not $parent.CreationDate -or -not $ancestor.CreationDate -or $parent.CreationDate -gt $ancestor.CreationDate) { break }
      if ($parent.ProcessId -in $backends.ProcessId) { $process; break }
      $ancestor = $parent
    }
  })
  return [pscustomobject]@{
    Backends = @($backends | Select-Object -ExpandProperty ExecutablePath -Unique)
    NodeRepls = @($repls | Select-Object -ExpandProperty ExecutablePath -Unique)
  }
}

function Get-RegisteredDesktopRuntimeEvidence {
  param([Parameter(Mandatory=$true)]$Package)
  $manifest = Get-AppxPackageManifest -Package $Package -ErrorAction Stop
  $applications = @($manifest.Package.Applications.Application)
  $entry = @($applications | Where-Object Id -CEQ 'App')
  if ($entry.Count -eq 0 -and $applications.Count -eq 1) { $entry = $applications }
  if ($entry.Count -ne 1 -or [string]$entry[0].Executable -notmatch '(?i)^app[\\/](ChatGPT|Codex)\.exe$') {
    throw 'The registered Desktop manifest does not declare a recognized application entry.'
  }
  $desktopPath = Join-Path $Package.InstallLocation ([string]$entry[0].Executable).Replace('/', '\')
  $session = (Get-Process -Id $PID -ErrorAction Stop).SessionId
  $processes = @(Get-CimInstance Win32_Process -Filter "SessionId=$session" -ErrorAction Stop)
  Get-DesktopProcessRuntimeEvidence $desktopPath $processes
}

function Get-RegisteredCodexModelCli {
  param($Package = (Get-RegisteredCodexDesktopPackage))
  $path = (Get-RegisteredDesktopRuntimePaths $Package).Cli
  if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { throw 'The registered Desktop CLI is missing.' }
  return $path
}
