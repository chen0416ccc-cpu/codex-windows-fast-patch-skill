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

function Resolve-DesktopProbeNode {
  param([string]$PackageNode)

  # Prefer the extracted runtime. On WindowsApps, try an external Node first
  # but keep the package runtime available on machines without a working PATH entry.
  $external = Get-Command node.exe -CommandType Application -ErrorAction SilentlyContinue |
    Select-Object -First 1 -ExpandProperty Source
  $candidates = if ($PackageNode -match '(?i)[\\/]WindowsApps[\\/]') {
    @([string]$external, $PackageNode)
  } else {
    @($PackageNode, [string]$external)
  }
  foreach ($exe in ($candidates | Select-Object -Unique)) {
    if (-not $exe -or -not (Test-Path -LiteralPath $exe -PathType Leaf)) { continue }
    try {
      # Check the JS features used by the probes before starting a single app-server.
      $ready = & $exe -e "require('node:assert/strict'); process.stdout.write([1].at(-1)?.toString() ?? '')" 2>$null
      if ($LASTEXITCODE -eq 0 -and $ready -ceq '1') { return $exe }
    } catch { continue }
  }
  throw 'No runnable node.exe for the Desktop model probe. Check the package runtime or Node.js on PATH.'
}

# Windows can disallow child-process execution directly from WindowsApps.
# Run only the exact package bytes, never a different CLI found on PATH.
function Invoke-DesktopModelProbe {
  param([string]$NodePath, [string]$Probe, [string]$CliPath, [string]$WebviewPath, [string[]]$ProbeArgs = @())
  $copy = $null
  try {
    if ($CliPath -match '(?i)[\\/]WindowsApps[\\/]') {
      $copy = Join-Path ([IO.Path]::GetTempPath()) ('codex-model-probe-' + [guid]::NewGuid().ToString('N') + '.exe')
      [IO.File]::Copy($CliPath, $copy, $false)
      if ((Get-FileHash -LiteralPath $CliPath -Algorithm SHA256 -ErrorAction Stop).Hash -cne
          (Get-FileHash -LiteralPath $copy -Algorithm SHA256 -ErrorAction Stop).Hash) {
        throw 'Temporary Desktop model probe CLI hash mismatch.'
      }
      $CliPath = $copy
    }
    if ($WebviewPath) {
      & $NodePath $Probe @ProbeArgs $WebviewPath --cli $CliPath
    } else {
      & $NodePath $Probe $CliPath
    }
  } finally {
    if ($copy -and [IO.File]::Exists($copy)) { [IO.File]::Delete($copy) }
  }
}

function Get-DesktopFastReplayRequests {
  param([version]$Version)
  $build = $Version.ToString(3)
  if ($build -ceq '26.1212.4238') { return 4 }
  if ($build -in @('26.1218.5643','26.1218.6710','26.1218.14179')) { return 1 }
  if ($build -in @('26.1215.4371','26.1215.5372')) { return 7 }
  $table = Join-Path (Split-Path -Parent $PSScriptRoot) 'desktop-2612155372-model-variants.json'
  $variants = Get-Content -LiteralPath $table -Raw -Encoding UTF8 | ConvertFrom-Json
  if (($build + '.0') -in @($variants.version)) { return 7 }
  return 0
}

function Get-DesktopFastReplayUi {
  param([version]$Version)
  $build = $Version.ToString(3)
  if ($build -in @('26.1218.5643','26.1218.6710','26.1218.14179')) { return 1 }
  if (Get-DesktopFastReplayRequests $Version) { return 6 }
  return 0
}

function Assert-DesktopProviderRouting {
  param([Parameter(Mandatory=$true)]$Package, [string]$Asar)
  $runtime = Get-RegisteredDesktopRuntimePaths $Package
  if (!$Asar) { $Asar = Join-Path $runtime.Resources 'app.asar' }
  $node = Resolve-DesktopProbeNode -PackageNode $runtime.Node
  $patcher = Join-Path (Split-Path -Parent $PSScriptRoot) 'patch-provider-routing.cjs'
  $raw = & $node $patcher --inspect $Asar
  if ($LASTEXITCODE -ne 0) { throw 'Could not read back the requested provider routing modules.' }
  $result = $raw | ConvertFrom-Json
  if ($result.from -cne 'current' -or $result.modules -ne 6 -or
      $result.profile -cne (([version]$Package.Version).ToString(3) + '.0')) {
    throw 'Provider routing is incomplete or differs from the current build.'
  }
}

function Test-DesktopFastReplay {
  param([Parameter(Mandatory=$true)]$Package, [string]$WebviewPath)
  $expected = Get-DesktopFastReplayRequests $Package.Version
  $expectedUi = Get-DesktopFastReplayUi $Package.Version
  if (!$expected -or !$expectedUi) { throw 'Unsupported Desktop Fast replay version.' }
  $profile = ([version]$Package.Version).ToString(3) + '.0'
  $cli = Get-RegisteredCodexModelCli $Package
  if (-not $WebviewPath) { $WebviewPath = Join-Path (Split-Path -Parent $cli) 'webview.asar' }
  $scriptPath = Join-Path (Split-Path -Parent $PSScriptRoot) 'verify-desktop-fast.cjs'
  $node = Resolve-DesktopProbeNode -PackageNode (Get-RegisteredDesktopRuntimePaths $Package).Node
  $output = Invoke-DesktopModelProbe -NodePath $node -Probe $scriptPath -CliPath $cli -WebviewPath $WebviewPath -ProbeArgs @($profile)
  if ($LASTEXITCODE -ne 0) { throw 'Desktop Fast replay failed; model/list and CLI wire evidence alone are insufficient.' }
  $result = ($output -join '') | ConvertFrom-Json -ErrorAction Stop
  $hasConfiguredPriority = $null -ne $result.PSObject.Properties['configuredSupportsPriority']
  $configuredPriorityIsBool = $hasConfiguredPriority -and ($result.configuredSupportsPriority -is [bool])
  if ($result.replay -ne 'local-read-only' -or -not $result.model -or @($result.serviceTiers) -notcontains 'priority' -or
      -not $result.PSObject.Properties['replayModel'] -or [string]$result.replayModel -cne [string]$result.model -or
      -not $result.configuredModel -or -not $result.PSObject.Properties['configuredServiceTiers'] -or
      -not $configuredPriorityIsBool -or $null -eq $result.desktopFast -or
      $result.desktopFast.ui -ne $expectedUi -or $result.desktopFast.requests -ne $expected -or
      $result.desktopFast.explicitFast -ne 'priority' -or
      -not $result.desktopFast.PSObject.Properties['configuredExplicitFast'] -or
      $null -ne $result.desktopFast.standard -or
      -not $result.desktopFast.PSObject.Properties['standard']) {
    throw 'Incomplete Desktop Fast replay evidence.'
  }
  $configuredTierSupportsPriority = [bool](@($result.configuredServiceTiers) -contains 'priority')
  $expectedConfiguredExplicitFast = if ($result.configuredSupportsPriority) { 'priority' } else { 'rejected' }
  if ($configuredTierSupportsPriority -ne [bool]$result.configuredSupportsPriority -or
      ($result.configuredModel -ceq $result.replayModel) -ne $configuredTierSupportsPriority -or
      [string]$result.desktopFast.configuredExplicitFast -cne $expectedConfiguredExplicitFast) {
    throw 'Inconsistent Desktop Fast replay model evidence.'
  }
  return $result
}

# Retain the original entry point for 4238-only repair handoffs.
function Test-DesktopFastReplay4238 {
  param([Parameter(Mandatory=$true)]$Package, [string]$WebviewPath)
  if (([version]$Package.Version).ToString(3) -ne '26.1212.4238') { throw 'Expected Desktop 26.1212.4238.' }
  Test-DesktopFastReplay -Package $Package -WebviewPath $WebviewPath
}
