param(
  [string]$AppPath,
  [string]$OutputRoot = (Join-Path ([Environment]::GetFolderPath('UserProfile')) 'Downloads\codex-msix-repack'),
  [string]$AsarWorkRoot,
  [switch]$InstallPrerequisites,
  [switch]$Install,
  [switch]$Launch,
  [switch]$NoLaunch,
  [switch]$ForceRebuild,
  [switch]$KeepWorkDir,
  [switch]$CleanupAfter,
  [switch]$CleanupWindowsSdkAfterInstall,
  [switch]$AddLocalPluginMarketplace,
  [string]$LocalPluginMarketplaceSource = (Join-Path $env:USERPROFILE '.codex\.tmp\plugins'),
  [string]$LocalPluginMarketplaceName = 'openai-curated-local',
  [string[]]$CustomModels = @('gpt-6-astra', 'gpt-6-sol', 'gpt-5.6-sol', 'gpt-5.6-terra', 'gpt-5.6-luna'),
  [switch]$VerifyFastModeRequest,
  [switch]$OnlyBundledMarketplaceCopy,
  [switch]$OnlyComputerUseSurface,
  [switch]$OnlyNodeReplProxyEnv,
  [switch]$OnlyProjectArchiveState,
  [switch]$OnlyThreadAutomations,
  [switch]$PatchThreadAutomations,
  [switch]$OnlyToolGates,
  [switch]$PatchToolGates,
  [switch]$OnlyComputerUseSurfaceAndProxyEnv,
  [switch]$PatchWindows10ScreenshotHelper,
  [switch]$PatchWindowsStoreUpdateFallback,
  [Alias('OnlyCustomModels')]
  [switch]$OnlyModelExperience,
  [switch]$DryRun,
  [switch]$WithProviderRouting,
  [switch]$OnlyProviderRouting
)

$ErrorActionPreference = 'Stop'
$CustomModels = @($CustomModels | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim() } | Where-Object { $_ } | Select-Object -Unique)
if ($CustomModels.Count -eq 0) { throw 'CustomModels must contain at least one model identifier.' }
. (Join-Path $PSScriptRoot 'lib\windows-cua-runtime.ps1')
. (Join-Path $PSScriptRoot 'lib\msix-safe-install.ps1')
. (Join-Path $PSScriptRoot 'lib\appx-launch.ps1')
$LogPrefix = '[codex-msix-patch-win]'
$OutputRootWasExplicit = $PSBoundParameters.ContainsKey('OutputRoot')
$WindowsSdkBuildToolsPackageId = 'microsoft.windows.sdk.buildtools'
$WindowsSdkBuildToolsVersion = '10.0.26100.7705'
$WindowsSdkInstallTimeoutSeconds = 300
$script:InstalledWindowsSdkViaNuGet = $false
$script:InstalledWindowsSdkViaWinget = $false

function Write-Log {
  param([string]$Message)
  Write-Host "$LogPrefix $Message"
}

function Fail {
  param([string]$Message)
  throw "$LogPrefix error: $Message"
}

function Assert-ComputerUseSurfaceOptions {
  if ($OnlyToolGates -and ($PatchToolGates -or $OnlyProviderRouting -or $OnlyComputerUseSurface -or $OnlyNodeReplProxyEnv -or
      $OnlyBundledMarketplaceCopy -or $OnlyModelExperience -or $OnlyComputerUseSurfaceAndProxyEnv -or
      $OnlyProjectArchiveState -or $OnlyThreadAutomations -or $PatchThreadAutomations -or $AddLocalPluginMarketplace -or
      $PatchWindows10ScreenshotHelper -or $PatchWindowsStoreUpdateFallback -or $VerifyFastModeRequest -or $WithProviderRouting -or $Install)) {
    Fail '-OnlyToolGates must run separately from other targeted modes and unrelated repairs'
  }
  if ($PatchToolGates -and ($WithProviderRouting -or $PatchWindows10ScreenshotHelper -or $PatchWindowsStoreUpdateFallback -or
      $OnlyComputerUseSurface -or $OnlyNodeReplProxyEnv -or $OnlyBundledMarketplaceCopy -or $OnlyModelExperience -or
      $OnlyComputerUseSurfaceAndProxyEnv -or $OnlyProjectArchiveState)) {
    Fail '-PatchToolGates cannot be combined with provider routing or the Windows Store/screenshot fallback repairs'
  }
  if ($WithProviderRouting -and ($OnlyProviderRouting -or $OnlyComputerUseSurface -or $OnlyNodeReplProxyEnv -or
      $OnlyBundledMarketplaceCopy -or $OnlyModelExperience -or $OnlyComputerUseSurfaceAndProxyEnv -or
      $OnlyProjectArchiveState -or $OnlyThreadAutomations -or $PatchThreadAutomations -or $AddLocalPluginMarketplace -or
      $OnlyToolGates -or $PatchToolGates -or
      $PatchWindows10ScreenshotHelper -or $PatchWindowsStoreUpdateFallback -or $Install -or !$VerifyFastModeRequest)) {
    Fail 'WithProviderRouting requires a full preview or recoverable build with VerifyFastModeRequest'
  }
  if ($OnlyProviderRouting -and
      ($OnlyToolGates -or $PatchToolGates -or $OnlyComputerUseSurface -or $OnlyNodeReplProxyEnv -or $OnlyBundledMarketplaceCopy -or $OnlyModelExperience -or
       $OnlyComputerUseSurfaceAndProxyEnv -or $OnlyProjectArchiveState -or $OnlyThreadAutomations -or
       $PatchThreadAutomations -or $AddLocalPluginMarketplace -or $VerifyFastModeRequest -or
       $PatchWindows10ScreenshotHelper -or $PatchWindowsStoreUpdateFallback)) {
    Fail '-OnlyProviderRouting must run separately from other targeted modes and unrelated repairs'
  }
  if (($OnlyThreadAutomations -or $PatchThreadAutomations) -and
      ($OnlyToolGates -or $PatchToolGates -or $OnlyComputerUseSurface -or $OnlyNodeReplProxyEnv -or $OnlyBundledMarketplaceCopy -or $OnlyModelExperience -or
       $OnlyComputerUseSurfaceAndProxyEnv -or $OnlyProjectArchiveState)) {
    Fail 'Thread automation repair cannot be combined with other targeted modes'
  }
  if ($OnlyThreadAutomations -and
      ($PatchThreadAutomations -or $AddLocalPluginMarketplace -or $VerifyFastModeRequest -or
       $PatchWindows10ScreenshotHelper -or $PatchWindowsStoreUpdateFallback)) {
    Fail '-OnlyThreadAutomations cannot be combined with unrelated repairs; use -PatchThreadAutomations with full mode'
  }
  if ($OnlyProjectArchiveState -and
      ($OnlyComputerUseSurface -or $OnlyNodeReplProxyEnv -or $OnlyBundledMarketplaceCopy -or $OnlyModelExperience -or
       $OnlyComputerUseSurfaceAndProxyEnv -or $AddLocalPluginMarketplace -or $VerifyFastModeRequest -or
       $PatchWindows10ScreenshotHelper -or $PatchWindowsStoreUpdateFallback)) {
    Fail '-OnlyProjectArchiveState cannot be combined with other targeted modes or unrelated repairs'
  }
  if ($OnlyComputerUseSurfaceAndProxyEnv -and
      ($OnlyComputerUseSurface -or $OnlyNodeReplProxyEnv -or $OnlyBundledMarketplaceCopy -or $OnlyModelExperience -or
       $AddLocalPluginMarketplace -or $VerifyFastModeRequest -or $PatchWindows10ScreenshotHelper -or $PatchWindowsStoreUpdateFallback)) {
    Fail '-OnlyComputerUseSurfaceAndProxyEnv cannot be combined with other targeted modes, marketplace registration, or unrelated verification/patches'
  }
  if ($OnlyNodeReplProxyEnv -and
      ($OnlyComputerUseSurface -or $OnlyBundledMarketplaceCopy -or $OnlyModelExperience -or
       $AddLocalPluginMarketplace -or $VerifyFastModeRequest -or $PatchWindows10ScreenshotHelper -or $PatchWindowsStoreUpdateFallback)) {
    Fail '-OnlyNodeReplProxyEnv cannot be combined with other targeted modes, marketplace registration, or unrelated verification/patches'
  }
  if ($OnlyComputerUseSurface -and
      ($OnlyBundledMarketplaceCopy -or $OnlyModelExperience -or
       $AddLocalPluginMarketplace -or $VerifyFastModeRequest -or $PatchWindows10ScreenshotHelper)) {
    Fail '-OnlyComputerUseSurface cannot be combined with other targeted modes, marketplace registration, or Fast Mode verification'
  }
  if ($PatchWindows10ScreenshotHelper -and ($OnlyBundledMarketplaceCopy -or $OnlyModelExperience -or $OnlyNodeReplProxyEnv)) {
    Fail '-PatchWindows10ScreenshotHelper requires the full repair mode'
  }
  if ($PatchWindowsStoreUpdateFallback -and ($OnlyBundledMarketplaceCopy -or $OnlyModelExperience -or $OnlyComputerUseSurface -or $OnlyNodeReplProxyEnv)) {
    Fail '-PatchWindowsStoreUpdateFallback requires the full repair mode'
  }
}

function Test-IsAdministrator {
  $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
  $principal = [Security.Principal.WindowsPrincipal]::new($identity)
  return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Get-RequiredCommand {
  param([string]$Name)
  $cmd = Get-Command $Name -ErrorAction SilentlyContinue | Select-Object -First 1
  if (-not $cmd) {
    Fail "required command not found: $Name"
  }
  return $cmd
}

function Normalize-AppPath {
  param([string]$Candidate)
  if ([string]::IsNullOrWhiteSpace($Candidate)) {
    return $null
  }
  $resolved = Resolve-Path -LiteralPath $Candidate -ErrorAction SilentlyContinue
  if ($resolved) {
    $Candidate = $resolved.ProviderPath
  }
  if ((Split-Path -Leaf $Candidate) -ne 'app') {
    $nested = Join-Path $Candidate 'app'
    if (Test-Path -LiteralPath $nested -PathType Container) {
      $Candidate = $nested
    }
  }
  return $Candidate
}

function Test-CodexAppPath {
  param([string]$Candidate)
  if ([string]::IsNullOrWhiteSpace($Candidate)) {
    return $false
  }
  $app = Normalize-AppPath $Candidate
  # The Electron launcher name is build-dependent: Codex.exe before 26.9xx, ChatGPT.exe after.
  # Accept either so a renamed launcher does not make a valid package undiscoverable.
  $hasLauncher = (Test-Path -LiteralPath (Join-Path $app 'ChatGPT.exe') -PathType Leaf) -or
    (Test-Path -LiteralPath (Join-Path $app 'Codex.exe') -PathType Leaf)
  return (
    (Test-Path -LiteralPath $app -PathType Container) -and
    $hasLauncher -and
    (Test-Path -LiteralPath (Join-Path $app 'resources\app.asar') -PathType Leaf) -and
    (Test-Path -LiteralPath (Join-Path $app 'resources\rg.exe') -PathType Leaf)
  )
}

function Get-CodexAppVersion {
  param([string]$Candidate)
  $app = Normalize-AppPath $Candidate
  if ([string]::IsNullOrWhiteSpace($app)) {
    return [version]'0.0.0.0'
  }

  $packageName = Split-Path -Leaf (Split-Path -Parent $app)
  if ($packageName -match '^OpenAI\.Codex_(?<version>\d+(?:\.\d+){1,3})_') {
    try {
      return [version]$Matches.version
    } catch {
      return [version]'0.0.0.0'
    }
  }
  return [version]'0.0.0.0'
}

function Find-CodexAppPath {
  if ($AppPath) {
    $manual = Normalize-AppPath $AppPath
    if (-not (Test-CodexAppPath $manual)) {
      Fail "-AppPath is not a Codex app directory: $AppPath"
    }
    $manualVersion = Get-CodexAppVersion $manual
    Write-Log "selected Codex app: $manual version=$manualVersion source=explicit-AppPath"
    return $manual
  }

  $candidates = [System.Collections.Generic.List[object]]::new()
  $seen = @{}
  $addCandidate = {
    param(
      [string]$Candidate,
      [object]$Version,
      [int]$Priority,
      [string]$Source
    )
    $normalized = Normalize-AppPath $Candidate
    if (-not (Test-CodexAppPath $normalized)) {
      return
    }
    $key = $normalized.TrimEnd('\').ToLowerInvariant()
    if ($seen.ContainsKey($key)) {
      return
    }
    $resolvedVersion = $null
    if ($null -ne $Version) {
      try {
        $resolvedVersion = [version]$Version
      } catch {
        $resolvedVersion = $null
      }
    }
    if ($null -eq $resolvedVersion) {
      $resolvedVersion = Get-CodexAppVersion $normalized
    }
    $seen[$key] = $true
    $candidates.Add([pscustomobject]@{
      AppPath = $normalized
      Version = $resolvedVersion
      Priority = $Priority
      Source = $Source
    })
  }

  # Store updates can leave the newest package Staged for SYSTEM while the
  # user's package query still returns the older installed build. Keep only
  # the current-user and SYSTEM-Staged registrations from the all-user view.
  $currentPackages = @(Get-AppxPackage -Name 'OpenAI.Codex' -ErrorAction SilentlyContinue)
  foreach ($pkg in ($currentPackages | Sort-Object Version -Descending)) {
    if ($pkg -and $pkg.InstallLocation) {
      & $addCandidate (Join-Path $pkg.InstallLocation 'app') $pkg.Version 3 'appx-package-current-user'
    }
  }

  $allUsersPackages = @()
  $allUsersQueryFailed = $false
  try {
    $allUsersPackages = @(Get-AppxPackage -Name 'OpenAI.Codex' -AllUsers -ErrorAction Stop)
  } catch {
    $allUsersQueryFailed = $true
    Write-Log "warning: could not query all user Codex packages: $($_.Exception.Message)"
  }

  $currentUserSid = $null
  try {
    $currentUserSid = [System.Security.Principal.WindowsIdentity]::GetCurrent().User.Value
  } catch {
    Write-Log "warning: could not determine current user SID: $($_.Exception.Message)"
  }
  foreach ($pkg in ($allUsersPackages | Sort-Object Version -Descending)) {
    if (-not ($pkg -and $pkg.InstallLocation)) {
      continue
    }

    $source = $null
    foreach ($userInfo in @($pkg.PackageUserInformation)) {
      $sid = $null
      $securityId = $userInfo.UserSecurityId
      if ($securityId) {
        if ($securityId.PSObject.Properties['Sid']) {
          $sid = [string]$securityId.Sid
        } elseif ($securityId.PSObject.Properties['Value']) {
          $sid = [string]$securityId.Value
        } else {
          $sid = [string]$securityId
        }
      }
      $installState = [string]$userInfo.InstallState
      if ($sid -eq 'S-1-5-18' -and $installState -eq 'Staged') {
        $source = 'appx-package-system-staged'
        break
      }
      if ($currentUserSid -and $sid -eq $currentUserSid -and $installState -in @('Installed', 'Staged')) {
        $source = 'appx-package-current-user'
      }
    }
    if ($source) {
      & $addCandidate (Join-Path $pkg.InstallLocation 'app') $pkg.Version 3 $source
    } else {
      Write-Log "warning: ignoring all-user Codex package without current-user or SYSTEM-Staged registration: $($pkg.PackageFullName)"
    }
  }

  $validRunningCandidateFound = $false
  $running = @(Get-Process -Name 'Codex', 'ChatGPT' -ErrorAction SilentlyContinue |
    Where-Object {
      $_.Path -and (
        $_.Path -like '*\WindowsApps\OpenAI.Codex_*\app\Codex.exe' -or
        $_.Path -like '*\WindowsApps\OpenAI.Codex_*\app\ChatGPT.exe'
      )
    })
  foreach ($process in @($running)) {
    $candidate = Split-Path -Parent $process.Path
    if (Test-CodexAppPath $candidate) {
      $validRunningCandidateFound = $true
    }
    & $addCandidate $candidate $null 2 'running-process'
  }

  $validWindowsAppsDirectoryFound = $false
  if ($allUsersQueryFailed -or $allUsersPackages.Count -eq 0) {
    $windowsApps = Join-Path $env:ProgramFiles 'WindowsApps'
    try {
      $dirs = Get-ChildItem -LiteralPath $windowsApps -Directory -Filter 'OpenAI.Codex_*_x64__*' -ErrorAction Stop |
        Sort-Object LastWriteTime -Descending
      foreach ($dir in $dirs) {
        $candidate = Join-Path $dir.FullName 'app'
        if (Test-CodexAppPath $candidate) {
          $validWindowsAppsDirectoryFound = $true
        }
        & $addCandidate $candidate $null 1 'WindowsApps-directory'
      }
    } catch {
      Write-Log "warning: could not enumerate WindowsApps Codex packages: $($_.Exception.Message)"
    }
  }

  if ($allUsersQueryFailed -and -not $validWindowsAppsDirectoryFound -and -not $validRunningCandidateFound) {
    Fail 'could not confirm Codex package candidates because the all-user query and WindowsApps fallback failed. Pass -AppPath explicitly.'
  }

  $selected = $candidates |
    Sort-Object @{Expression = 'Version'; Descending = $true}, @{Expression = 'Priority'; Descending = $true} |
    Select-Object -First 1
  if ($selected) {
    Write-Log "selected Codex app: $($selected.AppPath) version=$($selected.Version) source=$($selected.Source)"
    return $selected.AppPath
  }

  Fail 'could not find Windows Store/MSIX Codex app. Pass -AppPath explicitly.'
}

function Resolve-OutputRoot {
  param(
    [Parameter(Mandatory = $true)][string]$Candidate,
    [bool]$WasExplicit
  )
  if ([string]::IsNullOrWhiteSpace($Candidate)) {
    Fail 'OutputRoot is empty'
  }

  $expanded = [Environment]::ExpandEnvironmentVariables($Candidate)
  $fullPath = [System.IO.Path]::GetFullPath($expanded)

  $item = Get-Item -LiteralPath $fullPath -Force -ErrorAction SilentlyContinue
  if ($item -and (($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0)) {
    $targets = @($item.Target) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) }
    $target = $targets | Select-Object -First 1
    if (-not [string]::IsNullOrWhiteSpace($target) -and -not (Test-Path -LiteralPath $target)) {
      try {
        New-Item -ItemType Directory -Force -Path $target | Out-Null
        Write-Log "recreated missing OutputRoot reparse target: $fullPath -> $target"
      } catch {
        if ($WasExplicit) {
          Fail "OutputRoot is a broken reparse point and its target could not be recreated: $fullPath -> $target ($($_.Exception.Message))"
        }
        $fallback = Join-Path ([System.IO.Path]::GetTempPath()) 'codex-msix-repack'
        Write-Log "warning: default OutputRoot is a broken reparse point and could not be repaired: $fullPath -> $target"
        Write-Log "warning: falling back to temporary OutputRoot: $fallback"
        $fullPath = [System.IO.Path]::GetFullPath($fallback)
      }
    }
  }

  New-Item -ItemType Directory -Force -Path $fullPath | Out-Null
  return (Resolve-Path -LiteralPath $fullPath -ErrorAction Stop).ProviderPath
}

function Get-PackageRoot {
  param([string]$App)
  return (Split-Path -Parent $App)
}

function Get-PackageShortId {
  param([string]$PackageRoot)
  $name = Split-Path -Leaf $PackageRoot
  if ($name -match '^(OpenAI\.Codex_[^_]+)_') {
    return $matches[1]
  }
  return $name
}

function Find-WindowsSdkTool {
  param([string]$ToolName)
  $nugetTempRoot = Join-Path $env:TEMP 'codex-windows-sdk-buildtools'
  $nugetUserRoot = Join-Path $env:USERPROFILE ".nuget\packages\$WindowsSdkBuildToolsPackageId"
  $roots = @(
    $nugetTempRoot,
    $nugetUserRoot,
    (Join-Path ${env:ProgramFiles(x86)} 'Windows Kits\10\bin'),
    (Join-Path $env:ProgramFiles 'Windows Kits\10\bin')
  ) | Where-Object { $_ -and (Test-Path -LiteralPath $_) }
  foreach ($root in $roots) {
    $hit = Get-ChildItem -LiteralPath $root -Recurse -Filter $ToolName -ErrorAction SilentlyContinue |
      Where-Object { $_.FullName -match '\\x64\\' } |
      Sort-Object FullName -Descending |
      Select-Object -First 1
    if ($hit) {
      return $hit.FullName
    }
  }
  return $null
}

function Stop-ProcessTree {
  param([int]$ProcessId)
  $children = @(Get-CimInstance Win32_Process -Filter "ParentProcessId=$ProcessId" -ErrorAction SilentlyContinue)
  foreach ($child in $children) {
    Stop-ProcessTree -ProcessId ([int]$child.ProcessId)
  }
  Stop-Process -Id $ProcessId -Force -ErrorAction SilentlyContinue
}

function Invoke-ProcessWithTimeout {
  param(
    [string]$FilePath,
    [string[]]$ArgumentList,
    [int]$TimeoutSeconds,
    [string]$Description
  )

  Write-Log "$Description (timeout ${TimeoutSeconds}s)"
  $process = Start-Process -FilePath $FilePath -ArgumentList $ArgumentList -PassThru -WindowStyle Hidden
  if (-not $process.WaitForExit($TimeoutSeconds * 1000)) {
    Stop-ProcessTree -ProcessId $process.Id
    Fail "$Description timed out after ${TimeoutSeconds}s"
  }
  if ($process.ExitCode -ne 0) {
    Fail "$Description failed with exit code $($process.ExitCode)"
  }
}

function Remove-DirectoryRobust {
  param(
    [Parameter(Mandatory = $true)][string]$Path,
    [string]$RequiredRoot,
    [switch]$BestEffort
  )
  if (-not (Test-Path -LiteralPath $Path)) {
    return
  }

  $resolved = (Resolve-Path -LiteralPath $Path -ErrorAction Stop).ProviderPath
  if (-not [string]::IsNullOrWhiteSpace($RequiredRoot)) {
    if (-not (Test-Path -LiteralPath $RequiredRoot)) {
      Fail "safe deletion root does not exist: $RequiredRoot"
    }
    $root = (Resolve-Path -LiteralPath $RequiredRoot -ErrorAction Stop).ProviderPath.TrimEnd('\')
    $comparison = [StringComparison]::OrdinalIgnoreCase
    if ($resolved.Equals($root, $comparison) -or -not $resolved.StartsWith($root + '\', $comparison)) {
      Fail "refusing to recursively delete outside safe root: $resolved"
    }
  }

  $emptyDir = Join-Path ([System.IO.Path]::GetTempPath()) ('codex-empty-' + [guid]::NewGuid().ToString('N'))
  New-Item -ItemType Directory -Force -Path $emptyDir | Out-Null
  try {
    & robocopy.exe $emptyDir $resolved /MIR /R:2 /W:1 /NFL /NDL /NJH /NJS /NP | Out-Null
    if ($LASTEXITCODE -gt 7) {
      Write-Log "warning: robocopy empty mirror cleanup failed with exit code $LASTEXITCODE for $resolved"
    }
  } finally {
    Remove-Item -LiteralPath $emptyDir -Recurse -Force -ErrorAction SilentlyContinue
  }

  Remove-Item -LiteralPath $resolved -Recurse -Force -ErrorAction SilentlyContinue
  if (Test-Path -LiteralPath $resolved) {
    try {
      [System.IO.Directory]::Delete($resolved, $true)
    } catch {
      $message = "failed to remove directory: $resolved ($($_.Exception.Message))"
      if ($BestEffort) {
        Write-Log "warning: $message"
      } else {
        Fail $message
      }
    }
  }
}

function Install-WindowsSdkBuildToolsViaNuGet {
  $cacheRoot = Join-Path $env:TEMP 'codex-windows-sdk-buildtools'
  $packageRoot = Join-Path $cacheRoot $WindowsSdkBuildToolsVersion
  $x64Root = Join-Path $packageRoot 'bin'
  if ((Find-WindowsSdkTool 'makeappx.exe') -and (Find-WindowsSdkTool 'signtool.exe')) {
    return
  }

  if (Test-Path -LiteralPath $packageRoot) {
    Remove-DirectoryRobust -Path $packageRoot -RequiredRoot $cacheRoot
  }
  New-Item -ItemType Directory -Force -Path $cacheRoot | Out-Null
  New-Item -ItemType Directory -Force -Path $packageRoot | Out-Null

  $packageId = $WindowsSdkBuildToolsPackageId.ToLowerInvariant()
  $nupkg = Join-Path $cacheRoot "$packageId.$WindowsSdkBuildToolsVersion.nupkg"
  $zip = Join-Path $cacheRoot "$packageId.$WindowsSdkBuildToolsVersion.zip"
  $url = "https://api.nuget.org/v3-flatcontainer/$packageId/$WindowsSdkBuildToolsVersion/$packageId.$WindowsSdkBuildToolsVersion.nupkg"

  Write-Log "downloading Windows SDK BuildTools from NuGet: $WindowsSdkBuildToolsVersion"
  $oldProgress = $ProgressPreference
  try {
    $ProgressPreference = 'SilentlyContinue'
    Invoke-WebRequest -Uri $url -OutFile $nupkg -UseBasicParsing -TimeoutSec 120
  } finally {
    $ProgressPreference = $oldProgress
  }

  Copy-Item -LiteralPath $nupkg -Destination $zip -Force
  Expand-Archive -LiteralPath $zip -DestinationPath $packageRoot -Force
  Remove-Item -LiteralPath $zip -Force -ErrorAction SilentlyContinue

  $makeappx = Get-ChildItem -LiteralPath $x64Root -Recurse -Filter 'makeappx.exe' -ErrorAction SilentlyContinue |
    Where-Object { $_.FullName -match '\\x64\\' } |
    Select-Object -First 1
  $signtool = Get-ChildItem -LiteralPath $x64Root -Recurse -Filter 'signtool.exe' -ErrorAction SilentlyContinue |
    Where-Object { $_.FullName -match '\\x64\\' } |
    Select-Object -First 1

  if (-not $makeappx -or -not $signtool) {
    Fail "NuGet Windows SDK BuildTools did not provide required x64 MSIX tools: $packageRoot"
  }
  $script:InstalledWindowsSdkViaNuGet = $true
  Write-Log "using NuGet Windows SDK BuildTools: $packageRoot"
}

function Install-WindowsSdkPrerequisites {
  try {
    Install-WindowsSdkBuildToolsViaNuGet
    if ((Find-WindowsSdkTool 'makeappx.exe') -and (Find-WindowsSdkTool 'signtool.exe')) {
      return
    }
  } catch {
    Write-Log "warning: NuGet Windows SDK BuildTools install failed: $($_.Exception.Message)"
  }

  Write-Log 'installing Windows SDK via winget fallback'
  $winget = Get-Command winget.exe -ErrorAction SilentlyContinue | Select-Object -First 1
  if (-not $winget) {
    Fail 'winget.exe not found and NuGet Windows SDK BuildTools install failed; install Windows SDK manually or install App Installer first'
  }
  Invoke-ProcessWithTimeout `
    -FilePath $winget.Source `
    -ArgumentList @('install', '--id', 'Microsoft.WindowsSDK.10.0.26100', '-e', '--source', 'winget', '--accept-source-agreements', '--accept-package-agreements') `
    -TimeoutSeconds $WindowsSdkInstallTimeoutSeconds `
    -Description 'winget Windows SDK install'
  $script:InstalledWindowsSdkViaWinget = $true
}

function Require-WindowsSdkTool {
  param([string]$ToolName)
  $tool = Find-WindowsSdkTool $ToolName
  if (-not $tool -and $InstallPrerequisites) {
    Install-WindowsSdkPrerequisites
    $tool = Find-WindowsSdkTool $ToolName
  }
  if (-not $tool) {
    Fail "$ToolName not found. Re-run with -InstallPrerequisites or install Windows SDK manually."
  }
  return [string]$tool
}

function Copy-FileDataOnly {
  param(
    [Parameter(Mandatory = $true)][string]$Source,
    [Parameter(Mandatory = $true)][string]$Destination
  )
  New-Item -ItemType Directory -Force -Path (Split-Path -Parent $Destination) | Out-Null
  $inputStream = [System.IO.File]::Open($Source, [System.IO.FileMode]::Open, [System.IO.FileAccess]::Read, [System.IO.FileShare]::ReadWrite -bor [System.IO.FileShare]::Delete)
  try {
    $outputStream = [System.IO.File]::Open($Destination, [System.IO.FileMode]::Create, [System.IO.FileAccess]::Write, [System.IO.FileShare]::None)
    try {
      $inputStream.CopyTo($outputStream)
    } finally {
      $outputStream.Dispose()
    }
  } finally {
    $inputStream.Dispose()
  }
  try {
    $sourceItem = Get-Item -LiteralPath $Source -Force
    [System.IO.File]::SetLastWriteTimeUtc($Destination, $sourceItem.LastWriteTimeUtc)
  } catch {
    Write-Log "warning: could not preserve timestamp for $Destination`: $($_.Exception.Message)"
  }
}

function Copy-DirectoryDataOnly {
  param(
    [Parameter(Mandatory = $true)][string]$Source,
    [Parameter(Mandatory = $true)][string]$Destination
  )
  if (-not (Test-Path -LiteralPath $Source -PathType Container)) {
    Fail "source directory not found: $Source"
  }
  New-Item -ItemType Directory -Force -Path $Destination | Out-Null
  foreach ($item in Get-ChildItem -LiteralPath $Source -Force) {
    $target = Join-Path $Destination $item.Name
    if ($item.PSIsContainer -and (($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -eq 0)) {
      Copy-DirectoryDataOnly -Source $item.FullName -Destination $target
    } elseif ($item.PSIsContainer) {
      Write-Log "warning: copying reparse directory as an empty directory: $($item.FullName)"
      New-Item -ItemType Directory -Force -Path $target | Out-Null
    } else {
      Copy-FileDataOnly -Source $item.FullName -Destination $target
    }
  }
}

function Copy-PackageLayout {
  param(
    [string]$SourcePackageRoot,
    [string]$WorkPackageRoot,
    [string]$ArchiveRecord
  )
  if ((Test-Path -LiteralPath $WorkPackageRoot) -and $ForceRebuild) {
    Remove-DirectoryRobust -Path $WorkPackageRoot -RequiredRoot (Split-Path -Parent $WorkPackageRoot)
  }
  if (-not (Test-Path -LiteralPath $WorkPackageRoot)) {
    New-Item -ItemType Directory -Force -Path $WorkPackageRoot | Out-Null
    Write-Log "copying package layout to: $WorkPackageRoot"
    $asarPath = Join-Path $WorkPackageRoot 'app\resources\app.asar'
    $robocopyFailed = $false
    & robocopy.exe $SourcePackageRoot $WorkPackageRoot /MIR /J /R:2 /W:1 /NFL /NDL /NJH /NJS /NP | Out-Null
    if ($LASTEXITCODE -gt 7) {
      Write-Log "warning: robocopy failed with exit code $LASTEXITCODE; retrying package copy with data-only stream copy"
      $robocopyFailed = $true
    }
    if ($robocopyFailed -or -not (Test-Path -LiteralPath $asarPath -PathType Leaf)) {
      if (Test-Path -LiteralPath $WorkPackageRoot) {
        Remove-DirectoryRobust -Path $WorkPackageRoot -RequiredRoot (Split-Path -Parent $WorkPackageRoot)
      }
      New-Item -ItemType Directory -Force -Path $WorkPackageRoot | Out-Null
      Copy-DirectoryDataOnly -Source $SourcePackageRoot -Destination $WorkPackageRoot
    }
    if (-not (Test-Path -LiteralPath $asarPath -PathType Leaf)) {
      Fail "package copy did not produce app.asar: $asarPath"
    }
    Assert-DesktopArchiveCopy $SourcePackageRoot $WorkPackageRoot -PassThru
  } else {
    Assert-DesktopArchiveCopy $SourcePackageRoot $WorkPackageRoot -ReuseRecord $ArchiveRecord -PassThru
    Write-Log "using existing work package layout: $WorkPackageRoot"
  }
}

function Remove-OldPackageArtifacts {
  param([string]$WorkPackageRoot)
  foreach ($rel in @('AppxSignature.p7x', 'AppxBlockMap.xml', 'AppxMetadata\CodeIntegrity.cat')) {
    $path = Join-Path $WorkPackageRoot $rel
    if (Test-Path -LiteralPath $path) {
      Remove-Item -LiteralPath $path -Force
    }
  }
}

function Invoke-CommandChecked {
  param(
    [string]$FilePath,
    [string[]]$Arguments,
    [string]$FailureMessage
  )
  & $FilePath @Arguments
  if ($LASTEXITCODE -ne 0) {
    Fail "$FailureMessage (exit code $LASTEXITCODE)"
  }
}

function Invoke-NpxAsar {
  param(
    [string]$Action,
    [string]$Source,
    [string]$Target
  )
  # npm exec --offline still needs cached registry metadata. Reuse an already
  # installed ASAR CLI directly, so a registry outage cannot break extraction.
  $node = Get-Command node -ErrorAction SilentlyContinue | Select-Object -First 1
  if ($node) {
    $cacheRoots = @()
    if ($env:npm_config_cache) { $cacheRoots += $env:npm_config_cache }
    $npm = Get-Command npm -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($npm) {
      try {
        $configuredCache = & $npm.Source config get cache 2>$null
        if ($LASTEXITCODE -eq 0 -and $configuredCache) {
          $cacheRoots += ([string]($configuredCache | Select-Object -Last 1)).Trim()
        }
      } catch {
        # Configuration discovery is optional; known cache roots and acquisition remain usable.
        Write-Log 'npm cache configuration lookup failed; checking known cache roots'
      }
    }
    if ($env:LOCALAPPDATA) { $cacheRoots += Join-Path $env:LOCALAPPDATA 'npm-cache' }
    foreach ($cacheRoot in @($cacheRoots | Select-Object -Unique)) {
      $npxRoot = Join-Path $cacheRoot '_npx'
      foreach ($cacheEntry in @(Get-ChildItem -LiteralPath $npxRoot -Directory -ErrorAction SilentlyContinue | Sort-Object Name)) {
        $asarRoot = Join-Path $cacheEntry.FullName 'node_modules\asar'
        $manifestPath = Join-Path $asarRoot 'package.json'
        $cliPath = Join-Path $asarRoot 'bin\asar.js'
        if (-not (Test-Path -LiteralPath $manifestPath -PathType Leaf) -or
            -not (Test-Path -LiteralPath $cliPath -PathType Leaf)) { continue }
        try {
          $manifest = Get-Content -LiteralPath $manifestPath -Raw | ConvertFrom-Json
          if ($manifest.name -ne 'asar' -or $manifest.bin.asar -ne './bin/asar.js') { continue }
          $probe = & $node.Source $cliPath --version 2>$null
          if ($LASTEXITCODE -ne 0 -or ([string]$probe).Trim() -ne ('v' + $manifest.version)) { continue }
        } catch { continue }
        Write-Log "using cached ASAR $($manifest.version): $cliPath"
        & $node.Source $cliPath $Action $Source $Target
        if ($LASTEXITCODE -ne 0) {
          Fail "ASAR $Action failed with exit code $LASTEXITCODE"
        }
        return
      }
    }
  }
  $npx = Get-Command npx -ErrorAction SilentlyContinue | Select-Object -First 1
  if ($npx) {
    & $npx.Source --yes asar $Action $Source $Target
  } else {
    # Codex's bundled Windows runtime can include pnpm and node without the
    # npm/npx shims. Without a usable cached CLI, make ASAR extraction
    # usable from that supported runtime layout as well.
    $pnpm = (Get-RequiredCommand 'pnpm').Source
    & $pnpm dlx asar $Action $Source $Target
  }
  if ($LASTEXITCODE -ne 0) {
    Fail "ASAR $Action failed with exit code $LASTEXITCODE"
  }
}

function Invoke-RgList {
  param(
    [string]$RgPath,
    [string]$Pattern,
    [string]$Directory
  )
  $output = & $RgPath -l --hidden --glob '*.js' $Pattern $Directory 2>$null
  if ($LASTEXITCODE -gt 1) {
    Fail "rg failed for pattern: $Pattern"
  }
  return @($output | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
}

function Find-UltraSliderTarget {
  param(
    [string]$RgPath,
    [string]$AssetsDir
  )
  foreach ($candidate in (Invoke-RgList $RgPath 'model_picker_persists_ultra_effort' $AssetsDir)) {
    $text = Get-Content -Raw -LiteralPath $candidate
    if ($text.Contains('chatgpt-user-settings') -and
        $text.Contains('showUltraInModelPickerSlider') -and
        ($text.Contains('setUltraEffortEnabled') -or $text.Contains('CODEX_ULTRA_LOCAL_FALLBACK_V1'))) {
      return $candidate
    }
  }
  $nativeCandidates = @((Invoke-RgList $RgPath '1186680773' $AssetsDir) | Where-Object {
    $nativeText = Get-Content -Raw -LiteralPath $_
    $nativeText.Contains('includeUltraReasoningEffort:') -and
      $nativeText.Contains('isCustomModelProvider:') -and
      $nativeText.Contains('hasModelSupportingUltraReasoningEffort:')
  })
  if ($nativeCandidates.Count -gt 1) { Fail 'ambiguous native Ultra reasoning targets' }
  if ($nativeCandidates.Count -eq 1) { return $nativeCandidates[0] }
  return $null
}

function Write-PatcherFiles {
  param([string]$WorkDir)

  $fastPatcherPath = Join-Path $WorkDir 'PatchFastMode.cjs'
  $fastUiPatcherPath = Join-Path $WorkDir 'PatchFastModeUi.cjs'
  $customModelsPatcherPath = Join-Path $WorkDir 'PatchCustomModels.cjs'
  $powerSliderPatcherPath = Join-Path $WorkDir 'PatchPowerSlider.cjs'
  $ultraSliderPatcherPath = Join-Path $WorkDir 'PatchUltraSliderLocalFallback.cjs'
  $localePatcherPath = Join-Path $WorkDir 'PatchLocaleI18n.cjs'
  $pluginsPatcherPath = Join-Path $WorkDir 'PatchPlugins.cjs'
  $goalPatcherPath = Join-Path $WorkDir 'PatchGoal.cjs'
  $computerUsePatcherPath = Join-Path $WorkDir 'PatchComputerUseGates.cjs'
  $browserUsePatcherPath = Join-Path $WorkDir 'PatchBrowserUseGates.cjs'
  $bundledMarketplaceCopyPatcherPath = Join-Path $WorkDir 'PatchBundledMarketplaceCopy.cjs'
  $nodeReplTrustedPathsPatcherPath = Join-Path $WorkDir 'PatchNodeReplTrustedPaths.cjs'
  $computerUseSurfacePatcherPath = Join-Path $WorkDir 'PatchComputerUseSurface.cjs'

  Set-Content -LiteralPath $fastPatcherPath -Encoding UTF8 -Value @'
const fs = require('node:fs');
const file = process.argv[2];
const text = fs.readFileSync(file, 'utf8');

const legacyPatchedRe = /function L\(e\)\{let (\w+)=v\(x\),(\w+)=e\?\.hostId\?\?\1,\{data:(\w+)\}=d\(E,\2\);return \3\?\.requirements\?\.featureRequirements\?\.fast_mode!==!1\}/;
const currentDirectPatchedRe = /featureRequirements\?\.fast_mode===!1;return!\w+\}/;
const currentAsyncPatchedRe = /async function \w+\(\w+,\w+\)\{let \w+=await \w+\(\w+,\w+\);return\(await \w+\.query\.fetch\(\w+,\{authMethod:\w+,hostId:\w+\}\)\)\.requirements\?\.featureRequirements\?\.fast_mode!==!1\}/;
const currentCachedAsyncPatchedRe = /async function ([A-Za-z_$][\w$]*)\(([A-Za-z_$][\w$]*),([A-Za-z_$][\w$]*)\)\{let ([A-Za-z_$][\w$]*)=await ([A-Za-z_$][\w$]*)\(\2,\3\);let ([A-Za-z_$][\w$]*)=await ([A-Za-z_$][\w$]*)\(\3,\{priority:`critical`\}\);return \2\.query\.setData\(([A-Za-z_$][\w$]*),\{authMethod:\4,hostId:\3\},\6\),\6\.requirements\?\.featureRequirements\?\.fast_mode!==!1\}/;
const currentManagerCachedAsyncPatchedRe = /async function ([A-Za-z_$][\w$]*)\(([A-Za-z_$][\w$]*),([A-Za-z_$][\w$]*)\)\{let ([A-Za-z_$][\w$]*)=await ([A-Za-z_$][\w$]*)\(\2,\3\);let ([A-Za-z_$][\w$]*)=await ([A-Za-z_$][\w$]*)\(\2,\3,\{priority:`critical`\}\);return \2\.query\.setData\(([A-Za-z_$][\w$]*),\{authMethod:\4,hostId:\3\},\6\),\6\.requirements\?\.featureRequirements\?\.fast_mode!==!1\}/;
const legacyOriginalRe = /function L\(e\)\{let (\w+)=v\(x\),(\w+)=e\?\.hostId\?\?\1,(\w+)=O\(\2\),\{data:(\w+)\}=d\(E,\2\);return!\(\3\?\.authMethod!==`chatgpt`\|\|\4\?\.requirements\?\.featureRequirements\?\.fast_mode===!1\)\}/;
const currentDirectOriginalRe = /function (\w+)\(e\)\{let (\w+)=([^,;]+),(\w+)=e\?\.hostId\?\?\2,(\w+)=(\w+\(\4\)),\{data:(\w+)\}=(\w+\(\w+,\4\)),(\w+)=\7\?\.requirements\?\.featureRequirements\?\.fast_mode===!1;return!\(\5\?\.authMethod!==`chatgpt`\|\|\9\)\}/;
const currentAsyncOriginalRe = /async function (\w+)\((\w+),(\w+)\)\{let (\w+)=await ([A-Za-z_$][\w$]*)\(\2,\3\);return \4===`chatgpt`\?\(await \2\.query\.fetch\(([A-Za-z_$][\w$]*),\{authMethod:\4,hostId:\3\}\)\)\.requirements\?\.featureRequirements\?\.fast_mode!==!1:!1\}/;
const currentCachedAsyncOriginalRe = /async function ([A-Za-z_$][\w$]*)\(([A-Za-z_$][\w$]*),([A-Za-z_$][\w$]*)\)\{let ([A-Za-z_$][\w$]*)=await ([A-Za-z_$][\w$]*)\(\2,\3\);if\(\4!==`chatgpt`\)return!1;let ([A-Za-z_$][\w$]*)=await ([A-Za-z_$][\w$]*)\(\3,\{priority:`critical`\}\);return \2\.query\.setData\(([A-Za-z_$][\w$]*),\{authMethod:\4,hostId:\3\},\6\),\6\.requirements\?\.featureRequirements\?\.fast_mode!==!1\}/;
const currentManagerCachedAsyncOriginalRe = /async function ([A-Za-z_$][\w$]*)\(([A-Za-z_$][\w$]*),([A-Za-z_$][\w$]*)\)\{let ([A-Za-z_$][\w$]*)=await ([A-Za-z_$][\w$]*)\(\2,\3\);if\(\4!==`chatgpt`(?:&&\4!==`personalAccessToken`)?\)return!1;let ([A-Za-z_$][\w$]*)=await ([A-Za-z_$][\w$]*)\(\2,\3,\{priority:`critical`\}\);return \2\.query\.setData\(([A-Za-z_$][\w$]*),\{authMethod:\4,hostId:\3\},\6\),\6\.requirements\?\.featureRequirements\?\.fast_mode!==!1\}/;
// Desktop 26.1007 delegates both speed modes to the shared requirements converter.
const speedAccessOriginalRe = /async function ([A-Za-z_$][\w$]*)\(([A-Za-z_$][\w$]*),([A-Za-z_$][\w$]*)\)\{let ([A-Za-z_$][\w$]*)=await ([A-Za-z_$][\w$]*)\(\2,\3\);if\(\4!==`chatgpt`&&\4!==`personalAccessToken`(?:&&\4!==`amazonBedrock`)?\)return null;let ([A-Za-z_$][\w$]*)=await ([A-Za-z_$][\w$]*)\(\2,\3,\{priority:`critical`\}\);return \2\.query\.setData\(([A-Za-z_$][\w$]*),\{authMethod:\4,hostId:\3\},\6\),([A-Za-z_$][\w$]*)\(\6\)\}/g;
const speedAccessPatchedRe = /async function ([A-Za-z_$][\w$]*)\(([A-Za-z_$][\w$]*),([A-Za-z_$][\w$]*)\)\{let ([A-Za-z_$][\w$]*)=await ([A-Za-z_$][\w$]*)\(\2,\3\);let ([A-Za-z_$][\w$]*)=await ([A-Za-z_$][\w$]*)\(\2,\3,\{priority:`critical`\}\);return \2\.query\.setData\(([A-Za-z_$][\w$]*),\{authMethod:\4,hostId:\3\},\6\),([A-Za-z_$][\w$]*)\(\6\)\}/g;
const currentSplitConditionRe = /if\((\w+)\?\.authMethod!==`chatgpt`\|\|(\w+)\)\{/;

const speedOriginal = [...text.matchAll(speedAccessOriginalRe)];
const speedPatched = [...text.matchAll(speedAccessPatchedRe)];
if (speedOriginal.length + speedPatched.length > 1) {
  process.stderr.write('fast-mode-speed-access-target-ambiguous\n');
  process.exit(2);
}
if (speedOriginal.length === 1) {
  const [source, fn, manager, host, auth, authFn, data, requirementsFn, query, converter] = speedOriginal[0];
  const replacement = `async function ${fn}(${manager},${host}){let ${auth}=await ${authFn}(${manager},${host});let ${data}=await ${requirementsFn}(${manager},${host},{priority:\`critical\`});return ${manager}.query.setData(${query},{authMethod:${auth},hostId:${host}},${data}),${converter}(${data})}`;
  fs.writeFileSync(file, text.replace(source, replacement));
  process.stdout.write('patched');
  process.exit(0);
}
if (speedPatched.length === 1) {
  process.stdout.write('already-patched');
  process.exit(0);
}

if (legacyPatchedRe.test(text) || currentAsyncPatchedRe.test(text) || currentCachedAsyncPatchedRe.test(text) || currentManagerCachedAsyncPatchedRe.test(text) || (currentDirectPatchedRe.test(text) && !legacyOriginalRe.test(text) && !currentDirectOriginalRe.test(text) && !currentSplitConditionRe.test(text))) {
  process.stdout.write('already-patched');
  process.exit(0);
}

let next = text;
let patched = false;
const legacyMatch = next.match(legacyOriginalRe);
if (legacyMatch) {
  const [, rootVar, hostVar, , dataVar] = legacyMatch;
  next = next.replace(legacyOriginalRe, `function L(e){let ${rootVar}=v(x),${hostVar}=e?.hostId??${rootVar},{data:${dataVar}}=d(E,${hostVar});return ${dataVar}?.requirements?.featureRequirements?.fast_mode!==!1}`);
  patched = true;
}

if (!patched) {
  const currentMatch = next.match(currentDirectOriginalRe);
  if (currentMatch) {
    const [, fn, rootVar, rootExpr, hostVar, , , dataVar, dataCall, disabledVar] = currentMatch;
    next = next.replace(currentDirectOriginalRe, `function ${fn}(e){let ${rootVar}=${rootExpr},${hostVar}=e?.hostId??${rootVar},{data:${dataVar}}=${dataCall},${disabledVar}=${dataVar}?.requirements?.featureRequirements?.fast_mode===!1;return!${disabledVar}}`);
    patched = true;
  }

  const currentAsyncMatch = next.match(currentAsyncOriginalRe);
  if (currentAsyncMatch) {
    const [, fn, hostManagerVar, hostIdVar, authMethodVar, authMethodFn, queryVar] = currentAsyncMatch;
    next = next.replace(currentAsyncOriginalRe, `async function ${fn}(${hostManagerVar},${hostIdVar}){let ${authMethodVar}=await ${authMethodFn}(${hostManagerVar},${hostIdVar});return(await ${hostManagerVar}.query.fetch(${queryVar},{authMethod:${authMethodVar},hostId:${hostIdVar}})).requirements?.featureRequirements?.fast_mode!==!1}`);
    patched = true;
  }

  const currentCachedAsyncMatch = next.match(currentCachedAsyncOriginalRe);
  if (currentCachedAsyncMatch) {
    const [, fn, hostManagerVar, hostIdVar, authMethodVar, authMethodFn, requirementsVar, requirementsFn, queryVar] = currentCachedAsyncMatch;
    next = next.replace(currentCachedAsyncOriginalRe, `async function ${fn}(${hostManagerVar},${hostIdVar}){let ${authMethodVar}=await ${authMethodFn}(${hostManagerVar},${hostIdVar});let ${requirementsVar}=await ${requirementsFn}(${hostIdVar},{priority:\`critical\`});return ${hostManagerVar}.query.setData(${queryVar},{authMethod:${authMethodVar},hostId:${hostIdVar}},${requirementsVar}),${requirementsVar}.requirements?.featureRequirements?.fast_mode!==!1}`);
    patched = true;
  }

  const currentManagerCachedAsyncMatch = next.match(currentManagerCachedAsyncOriginalRe);
  if (currentManagerCachedAsyncMatch) {
    const [, fn, hostManagerVar, hostIdVar, authMethodVar, authMethodFn, requirementsVar, requirementsFn, queryVar] = currentManagerCachedAsyncMatch;
    next = next.replace(currentManagerCachedAsyncOriginalRe, `async function ${fn}(${hostManagerVar},${hostIdVar}){let ${authMethodVar}=await ${authMethodFn}(${hostManagerVar},${hostIdVar});let ${requirementsVar}=await ${requirementsFn}(${hostManagerVar},${hostIdVar},{priority:\`critical\`});return ${hostManagerVar}.query.setData(${queryVar},{authMethod:${authMethodVar},hostId:${hostIdVar}},${requirementsVar}),${requirementsVar}.requirements?.featureRequirements?.fast_mode!==!1}`);
    patched = true;
  }

  if (/canUseFastMode:!1/.test(next)) {
    const splitNext = next.replace(currentSplitConditionRe, 'if($2){');
    if (splitNext === next) {
      process.stderr.write('split-gate-target-not-found\n');
      process.exit(2);
    }
    next = splitNext;
    patched = true;
  }
}

if (!patched) {
  process.stderr.write('fast-mode-patch-target-not-found\n');
  process.exit(2);
}
fs.writeFileSync(file, next);
process.stdout.write('patched');
'@

  Set-Content -LiteralPath $fastUiPatcherPath -Encoding UTF8 -Value @'
const fs = require('node:fs');
const file = process.argv[2];
const text = fs.readFileSync(file, 'utf8');

const speedUiPrefix = /function ([A-Za-z_$][\w$]*)\(([A-Za-z_$][\w$]*)\)\{let ([A-Za-z_$][\w$]*)=\(0,[A-Za-z_$][\w$]*\.c\)\(10\),([A-Za-z_$][\w$]*)=[A-Za-z_$][\w$]*\([A-Za-z_$][\w$]*\),([A-Za-z_$][\w$]*)=\2\?\.hostId\?\?\4,([A-Za-z_$][\w$]*)=[A-Za-z_$][\w$]*\(\5\),([A-Za-z_$][\w$]*)=/g;
const speedUiCandidates = [];
for (const match of text.matchAll(speedUiPrefix)) {
  const [, fn, param, memo, root, host, auth, allowed] = match;
  const offset = match.index + match[0].length;
  const original = `${auth}?.authMethod===\`chatgpt\`||${auth}?.authMethod===\`personalAccessToken\``;
  const originals = [original + `||${auth}?.authMethod===\`amazonBedrock\``, original];
  const patched = '/*CODEX_SERVICE_TIER_ACCESS_UI_V1*/!0';
  const value = originals.find(candidate => text.startsWith(candidate, offset) && text[offset + candidate.length] === ',') ??
    (text.startsWith(patched, offset) && text[offset + patched.length] === ',' ? patched : null);
  if (value === null) continue;
  const end = text.indexOf('}var ', offset);
  if (end < 0 || end - offset > 1800) continue;
  const body = text.slice(offset + value.length, end);
  const access = body.match(/let\{data:([A-Za-z_$][\w$]*),isPending:([A-Za-z_$][\w$]*)\}=[A-Za-z_$][\w$]*\([A-Za-z_$][\w$]*,[A-Za-z_$][\w$]*\),([A-Za-z_$][\w$]*)=!!([A-Za-z_$][\w$]*)\?\.isLoading\|\|([A-Za-z_$][\w$]*)&&\2,([A-Za-z_$][\w$]*);/);
  if (!access || access[4] !== auth || access[5] !== allowed) continue;
  const [, data, pending, loading, , , result] = access;
  const conversion = body.match(/([A-Za-z_$][\w$]*)=([A-Za-z_$][\w$]*)&&!([A-Za-z_$][\w$]*)&&([A-Za-z_$][\w$]*)!=null\?[A-Za-z_$][\w$]*\(\4\):null/);
  const returned = body.match(/\{serviceTierAccess:[A-Za-z_$][\w$]*,isLoading:([A-Za-z_$][\w$]*)\}/);
  if (!conversion || conversion[1] !== result || conversion[2] !== allowed ||
      conversion[3] !== loading || conversion[4] !== data || !returned || returned[1] !== loading) continue;
  speedUiCandidates.push({offset, value, patched});
}
if (speedUiCandidates.length > 1) {
  process.stderr.write('fast-ui-speed-access-target-ambiguous\n');
  process.exit(2);
}
const speedUiMarkerCount = text.split('CODEX_SERVICE_TIER_ACCESS_UI_V1').length - 1;
if (speedUiMarkerCount !== speedUiCandidates.filter(candidate => candidate.value === candidate.patched).length) {
  process.stderr.write('fast-ui-speed-access-patch-incomplete\n');
  process.exit(2);
}
if (speedUiCandidates.length === 1) {
  const {offset, value, patched} = speedUiCandidates[0];
  if (value === patched) {
    process.stdout.write('already-patched');
  } else {
    fs.writeFileSync(file, text.slice(0, offset) + patched + text.slice(offset + value.length));
    process.stdout.write('patched');
  }
  process.exit(0);
}
const constantPatchedRe = /let\{data:\w+,isPending:\w+\}=[^;]+,(\w+)=!1,(\w+)=!0,\w+;[\s\S]*?\{isServiceTierAllowed:\2,isLoading:\1\}/;
if (constantPatchedRe.test(text)) {
  process.stdout.write('already-patched');
  process.exit(0);
}

const patchedRe = /let\{data:\w+,isPending:(\w+)\}=[A-Za-z_$][\w$]*\([^)]+\),(\w+)=!!\w+\?\.isLoading\|\|\1,(\w+)=!\2&&\w+!=null&&\w+\?\.requirements\?\.featureRequirements\?\.fast_mode!==!1/;
if (patchedRe.test(text)) {
  process.stdout.write('already-patched');
  process.exit(0);
}

const uiGateRe = /let\{data:(\w+),isPending:(\w+)\}=([A-Za-z_$][\w$]*\([^)]+\)),(\w+)=!!(\w+)\?\.isLoading\|\|(\w+)&&\2,(\w+)=\6&&!\4&&\1!=null&&\1\?\.requirements\?\.featureRequirements\?\.fast_mode!==!1/;
const match = text.match(uiGateRe);
if (!match) {
  process.stderr.write('fast-ui-patch-target-not-found\n');
  process.exit(2);
}

const [, dataVar, pendingVar, queryCall, loadingVar, authStateVar, chatgptOnlyVar, allowedVar] = match;
const replacement = `let{data:${dataVar},isPending:${pendingVar}}=${queryCall},${loadingVar}=!!${authStateVar}?.isLoading||${pendingVar},${allowedVar}=!${loadingVar}&&${dataVar}!=null&&${dataVar}?.requirements?.featureRequirements?.fast_mode!==!1`;
fs.writeFileSync(file, text.replace(uiGateRe, replacement));
process.stdout.write('patched');
'@

  Set-Content -LiteralPath $customModelsPatcherPath -Encoding UTF8 -Value @'
const fs = require('node:fs');
const file = process.argv[2];
const models = [...new Set(process.argv.slice(3).flatMap(value => value.split(',')).map(value => value.trim()).filter(Boolean))];
if (models.length === 0) {
  process.stderr.write('custom-model-list-empty\n');
  process.exit(2);
}

const marker = 'CODEX_CUSTOM_MODELS_V1';
const text = fs.readFileSync(file, 'utf8');
if (text.includes(marker)) {
  const lists = [...text.matchAll(/\/\*CODEX_CUSTOM_MODELS_V1\*\/(\[[^\]\r\n]*\])\.includes\(([$A-Za-z_][$\w]*)\.model\)\|\|/g)];
  if (text.split(marker).length !== 2 || lists.length !== 1) {
    process.stderr.write('custom-model-existing-patch-ambiguous\n');
    process.exit(2);
  }
  let previous;
  try { previous = JSON.parse(lists[0][1]); } catch { previous = null; }
  if (!Array.isArray(previous) || !previous.every(value => typeof value === 'string')) {
    process.stderr.write('custom-model-existing-list-invalid\n');
    process.exit(2);
  }
  if (JSON.stringify(previous) === JSON.stringify(models)) {
    process.stdout.write('already-patched');
  } else {
    const start = lists[0].index + `/*${marker}*/`.length;
    fs.writeFileSync(file, text.slice(0, start) + JSON.stringify(models) + text.slice(start + lists[0][1].length));
    process.stdout.write('patched');
  }
  process.exit(0);
}

const visibilityPatterns = [
  {
    // Desktop 26.1002 adds API-key access-program checks. Keep the denial
    // branch outside the local visibility override.
    re: /return (([$A-Za-z_][$\w]*)===`apikey`&&!([$A-Za-z_][$\w]*)&&([$A-Za-z_][$\w]*)!=null&&\4\.length>0&&!\4\.includes\(`standard`\)\?!1:)([$A-Za-z_][$\w]*)\?\.has\(([$A-Za-z_][$\w]*)\.model\)===!0\|\|\6\.model!==`codex-auto-review`&&\(([$A-Za-z_][$\w]*)&&!\6\.hidden\|\|\(([$A-Za-z_][$\w]*)&&!([$A-Za-z_][$\w]*)&&\2!==`amazonBedrock`\?([$A-Za-z_][$\w]*)\.has\(\6\.model\)\|\|\2===`apikey`&&\3&&!\6\.hidden&&\4\?\.some\(([$A-Za-z_][$\w]*)=>\11!==`standard`\)===!0:!\6\.hidden\)\)\}/,
    modelGroup: 6,
    accessGuardGroup: 1,
    isReturn: true,
  },
  {
    re: /return ([$A-Za-z_][$\w]*)\?\.has\(([$A-Za-z_][$\w]*)\.model\)===!0\|\|\2\.model!==`codex-auto-review`&&\(([$A-Za-z_][$\w]*)&&!([$A-Za-z_][$\w]*)&&([$A-Za-z_][$\w]*)!==`amazonBedrock`\?([$A-Za-z_][$\w]*)\.has\(\2\.model\):!\2\.hidden\)\}/,
    modelGroup: 2,
    isReturn: true,
  },
  {
    re: /if\(([$A-Za-z_][$\w]*)\?([$A-Za-z_][$\w]*)\.has\(([$A-Za-z_][$\w]*)\.model\):!\3\.hidden\)\{/,
    modelGroup: 3,
  },
  {
    re: /if\(([$A-Za-z_][$\w]*)\?\.has\(([$A-Za-z_][$\w]*)\.model\)===!0\|\|\(([$A-Za-z_][$\w]*)\?([$A-Za-z_][$\w]*)\.has\(\2\.model\):!\2\.hidden\)\)\{/,
    modelGroup: 2,
  },
  {
    re: /return ([$A-Za-z_][$\w]*)\?\.has\(([$A-Za-z_][$\w]*)\.model\)===!0\|\|\(([$A-Za-z_][$\w]*)(?:&&[$A-Za-z_][$\w]*!==`amazonBedrock`)?\?([$A-Za-z_][$\w]*)\.has\(\2\.model\):!\2\.hidden\)\}/,
    modelGroup: 2,
    isReturn: true,
  },
  {
    // 0.6.24+ inserts a `hasConfiguredModelCatalog&&!model.hidden||` disjunct
    // ahead of the useHiddenModels ternary and wraps that ternary in one more
    // paren layer.
    re: /return ([$A-Za-z_][$\w]*)\?\.has\(([$A-Za-z_][$\w]*)\.model\)===!0\|\|\2\.model!==`codex-auto-review`&&\(([$A-Za-z_][$\w]*)&&!\2\.hidden\|\|\(([$A-Za-z_][$\w]*)&&!([$A-Za-z_][$\w]*)&&([$A-Za-z_][$\w]*)!==`amazonBedrock`\?([$A-Za-z_][$\w]*)\.has\(\2\.model\):!\2\.hidden\)\)\}/,
    modelGroup: 2,
    isReturn: true,
  },
];
const target = visibilityPatterns
  .map(({ re, modelGroup, isReturn, accessGuardGroup }) => ({ match: text.match(re), modelGroup, isReturn, accessGuardGroup }))
  .find(({ match }) => match != null);
const match = target?.match;
if (!match) {
  process.stderr.write('custom-model-visibility-target-not-found\n');
  process.exit(2);
}

const forced = JSON.stringify(models);
const modelVar = match[target.modelGroup];
let replacement;
if (target.isReturn) {
  const accessGuard = target.accessGuardGroup ? match[target.accessGuardGroup] : '';
  const originalCondition = match[0].slice('return '.length + accessGuard.length, -1);
  replacement = `return ${accessGuard}/*${marker}*/${forced}.includes(${modelVar}.model)||(${originalCondition})}`;
} else {
  const originalCondition = match[0].slice(3, -2);
  replacement = `if(/*${marker}*/${forced}.includes(${modelVar}.model)||(${originalCondition})){`;
}
const next = text.replace(match[0], replacement);
if (!next.includes(marker) || !models.every((model) => next.includes(model))) {
  process.stderr.write('custom-model-patch-verification-failed\n');
  process.exit(2);
}
fs.writeFileSync(file, next);
process.stdout.write('patched');
'@

  Set-Content -LiteralPath $powerSliderPatcherPath -Encoding UTF8 -Value @'
const fs = require('node:fs');
const file = process.argv[2];
const marker = 'CODEX_POWER_SLIDER_V1';
const text = fs.readFileSync(file, 'utf8');

if (text.includes(marker)) {
  process.stdout.write('already-patched');
  process.exit(0);
}

if (!text.includes('harborEnabled:') && (text.includes('composer.modelPicker.power') || /model-picker-power-slider-impl/i.test(file) || text.includes('ModelPickerPowerSliderImpl'))) {
  process.stdout.write('already-patched');
  process.exit(0);
}

const gateRe = /function ([$A-Za-z_][$\w]*)\(\{harborEnabled:([$A-Za-z_][$\w]*),isElectron:([$A-Za-z_][$\w]*),isEverydayWorkMode:([$A-Za-z_][$\w]*)\}\)\{return \4\|\|\3&&\2\}/;
const match = text.match(gateRe);
if (!match) {
  process.stderr.write('power-slider-harbor-gate-target-not-found\n');
  process.exit(2);
}

const [, fn, harborEnabled, isElectron, isEverydayWorkMode] = match;
const replacement = `function ${fn}({harborEnabled:${harborEnabled},isElectron:${isElectron},isEverydayWorkMode:${isEverydayWorkMode}}){return ${isEverydayWorkMode}||${isElectron}/*${marker}*/}`;
const next = text.replace(gateRe, replacement);
if (!next.includes(marker)) {
  process.stderr.write('power-slider-patch-verification-failed\n');
  process.exit(2);
}
fs.writeFileSync(file, next);
process.stdout.write('patched');
'@

  Set-Content -LiteralPath $ultraSliderPatcherPath -Encoding UTF8 -Value @'
const fs = require('node:fs');
const file = process.argv[2];
const marker = 'CODEX_ULTRA_LOCAL_FALLBACK_V1';
const migrationMarker = 'CODEX_ULTRA_LOCAL_FALLBACK_V1_MIGRATION';

if (!file || file === '__none__') {
  process.stdout.write('not-applicable');
  process.exit(0);
}

const text = fs.readFileSync(file, 'utf8');
// Native 26.1023 no longer uses the account-settings Ultra slider hook.
// Keep the official gate for normal providers; custom providers use only the
// reasoning efforts advertised by their catalog and enabled by user settings.
if (text.includes('hasModelSupportingUltraReasoningEffort:') && text.includes('1186680773')) {
  const path = require('node:path');
  const { spawnSync } = require('node:child_process');
  const queryMarker = 'CODEX_NATIVE_ULTRA_QUERY_V1';
  const hostMarker = 'CODEX_NATIVE_ULTRA_HOST_V1';
  const fail = reason => { process.stderr.write(reason + '\n'); process.exit(2); };
  const id = '([$A-Za-z_][$\\w]*)';
  const headRe = new RegExp('\\(\\{additionalAvailableModels:' + id + ',authMethod:' + id + ',enabledReasoningEfforts:' + id + ',hasConfiguredModelCatalog:' + id + ',hostId:' + id + ',includeUltraReasoningEffort:' + id + ',isCustomModelProvider:' + id + ',limit:' + id + ',modelCatalogPath:' + id + ',modelProvider:' + id + ',teamCatalog:' + id + '\\},\\{get:' + id + ',queryClient:' + id + ',scope:' + id + '\\}\\)=>\\{', 'g');
  const heads = [...text.matchAll(headRe)];
  if (heads.length !== 1) fail('native-ultra-query-head-ambiguous');
  const head = heads[0], include = head[6], custom = head[7], get = head[12];
  const escape = value => value.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
  const tailIndex = text.indexOf(';return{queryKey:', head.index + head[0].length);
  if (tailIndex < 0 || tailIndex - head.index > 2400) fail('native-ultra-query-body-unknown');
  const body = text.slice(head.index + head[0].length, tailIndex);
  const gate = escape(get) + '\\(' + id + ',`1186680773`\\)';
  const originalRe = new RegExp(',' + id + '=' + escape(include) + '&&' + gate + '$');
  const patchedRe = new RegExp(',' + id + '=' + escape(include) + '&&\\(' + escape(custom) + '\\|\\|' + gate + '\\)/\\*' + queryMarker + '\\*/$');
  const original = body.match(originalRe), patched = body.match(patchedRe);
  const queryDone = patched != null && text.split(queryMarker).length === 2;
  if (!original && !queryDone) fail('native-ultra-query-gate-unknown');
  if (original && text.includes(queryMarker)) fail('native-ultra-query-partial-marker');
  const bootstrapFiles = fs.readdirSync(path.dirname(file)).filter(name => /^initialize-app-host-services-.*\.js$/.test(name));
  if (bootstrapFiles.length !== 1) fail('native-ultra-bootstrap-ambiguous');
  const hostFile = path.join(path.dirname(file), bootstrapFiles[0]);
  const host = fs.readFileSync(hostFile, 'utf8');
  const hosts = [...host.matchAll(/includeUltraReasoningEffort:(.{1,220}?),isAuthLoading:/g)].filter(match => match[1].includes('1186680773'));
  if (hosts.length !== 1) fail('native-ultra-bootstrap-gate-ambiguous');
  const hostMatch = hosts[0];
  const hostTail = host.slice(hostMatch.index + hostMatch[0].length, hostMatch.index + hostMatch[0].length + 650);
  const customMatch = hostTail.match(/isCustomModelProvider:([$A-Za-z_][$\w]*)\(([$A-Za-z_][$\w]*)\),workspaceDependenciesEnabled:/);
  if (!customMatch) fail('native-ultra-bootstrap-provider-unknown');
  const customCall = customMatch[1] + '(' + customMatch[2] + ')';
  const hostOriginal = new RegExp('^' + id + '\\(' + id + ',`1186680773`\\)$');
  const hostPatched = new RegExp('^' + escape(customCall) + '\\|\\|' + id + '\\(' + id + ',`1186680773`\\)/\\*' + hostMarker + '\\*/$');
  const hostDone = hostPatched.test(hostMatch[1]) && host.split(hostMarker).length === 2;
  if (!hostOriginal.test(hostMatch[1]) && !hostDone) fail('native-ultra-bootstrap-gate-unknown');
  if (host.includes(hostMarker) && !hostDone) fail('native-ultra-bootstrap-partial-marker');
  if (queryDone !== hostDone) fail('native-ultra-mixed-patch-state');
  if (queryDone) { process.stdout.write('already-patched'); process.exit(0); }
  const nextBody = body.replace(originalRe, ',' + original[1] + '=' + include + '&&(' + custom + '||' + get + '(' + original[2] + ',`1186680773`))/*' + queryMarker + '*/');
  const nextQuery = text.slice(0, head.index + head[0].length) + nextBody + text.slice(tailIndex);
  const nextHost = host.slice(0, hostMatch.index) + hostMatch[0].replace(hostMatch[1], customCall + '||' + hostMatch[1] + '/*' + hostMarker + '*/') + host.slice(hostMatch.index + hostMatch[0].length);
  for (const source of [nextQuery, nextHost]) {
    const check = spawnSync(process.execPath, ['--check', '--input-type=module'], { input: source, encoding: 'utf8', maxBuffer: 1024 * 1024 });
    if (check.status !== 0) fail('native-ultra-output-syntax-invalid');
  }
  fs.writeFileSync(file, nextQuery);
  fs.writeFileSync(hostFile, nextHost);
  process.stdout.write('patched');
  process.exit(0);
}
if (text.includes(marker) && text.includes(migrationMarker) && text.includes('ultraEffortLocalFallback')) {
  process.stdout.write('already-patched');
  process.exit(0);
}

const readConfigMatch = text.match(/([$A-Za-z_][$\w]*)\(([$A-Za-z_][$\w]*)\.showUltraInModelPickerSlider\)\.catch\(\(\)=>!1\)/);
const writeConfigMatch = text.match(/await ([$A-Za-z_][$\w]*)\(([$A-Za-z_][$\w]*),([$A-Za-z_][$\w]*)\.showUltraInModelPickerSlider,!1\)\.catch\(\(\)=>\{\}\)/);
if (!readConfigMatch || !writeConfigMatch || readConfigMatch[2] !== writeConfigMatch[3]) {
  process.stderr.write('ultra-local-config-helper-target-not-found\n');
  process.exit(2);
}
const readConfig = readConfigMatch[1];
const settings = readConfigMatch[2];
const writeConfig = writeConfigMatch[1];

const mutationRe = /async function ([$A-Za-z_][$\w]*)\(([$A-Za-z_][$\w]*),([$A-Za-z_][$\w]*)\)\{let ([$A-Za-z_][$\w]*)=\2\.query\.snapshot\(([$A-Za-z_][$\w]*)\),([$A-Za-z_][$\w]*)=\4\.getData\(\);\4\.setData\(([$A-Za-z_][$\w]*)=>\7==null\?\7:\{\.\.\.\7,ultraEffortEnabled:\3\}\);try\{await \2\.get\(([$A-Za-z_][$\w]*)\)\.setUltraEffortEnabled\(\3\),await Promise\.all\(\[\4\.invalidate\(\),\2\.query\.snapshot\(([$A-Za-z_][$\w]*)\)\.invalidate\(\)\]\)\}catch\(([$A-Za-z_][$\w]*)\)\{throw \4\.setData\(\6\),\10\}\}/;
const mutationMatch = text.match(mutationRe);
if (!mutationMatch) {
  process.stderr.write('ultra-mutation-target-not-found\n');
  process.exit(2);
}
const [, mutationFn, mutationScope, enabled, snapshot, userSettingsQuery, previous, cached, client, tppQuery] = mutationMatch;
const mutationReplacement = `async function ${mutationFn}(${mutationScope},${enabled}){let ${snapshot}=${mutationScope}.query.snapshot(${userSettingsQuery}),${previous}=${snapshot}.getData();${snapshot}.setData(${cached}=>${cached}==null?${cached}:{...${cached},ultraEffortEnabled:${enabled}});if(${previous}?.ultraEffortLocalFallback===!0){try{await ${writeConfig}(${mutationScope},${settings}.showUltraInModelPickerSlider,${enabled});return}catch(codexUltraLocalError){throw ${snapshot}.setData(${previous}),codexUltraLocalError}}try{await ${mutationScope}.get(${client}).setUltraEffortEnabled(${enabled}),await Promise.all([${snapshot}.invalidate(),${mutationScope}.query.snapshot(${tppQuery}).invalidate()])}catch(codexUltraRemoteError){throw ${snapshot}.setData(${previous}),codexUltraRemoteError}}`;
let next = text.replace(mutationRe, mutationReplacement);

// 0.6.24+ moves the conversation client behind a dynamic import inside the
// queryFn and adds keys (chatTheme) to the returned object, so tolerate an
// arbitrary prologue and any number of extra keys. The whole success body is
// captured verbatim and re-emitted inside the try, which keeps every returned
// field intact instead of rebuilding the object from named groups.
// 26.831+ adds settings keys both before lockdownModeEnabled and after
// ultraEffortEnabled, so locate the userSettings queryFn by anchor, capture its
// whole body with brace matching, and re-emit it verbatim inside the try. The
// enumerated-key regex stays below as a fallback for older build shapes.
let queryPatched = false;
{
  const anchor = '.userSettings());';
  let probe = 0;
  for (;;) {
    const anchorIdx = next.indexOf(anchor, probe);
    if (anchorIdx < 0) break;
    const windowStart = next.lastIndexOf('queryFn:async()=>{', anchorIdx);
    if (windowStart < 0) break;
    if (anchorIdx - windowStart >= 4000) {
      probe = anchorIdx + anchor.length;
      continue;
    }
    const bodyStart = windowStart + 'queryFn:async()=>{'.length;
    let depth = 1;
    let i = bodyStart;
    while (i < next.length && depth > 0) {
      const ch = next[i];
      if (ch === '{') depth++;
      else if (ch === '}') depth--;
      i++;
    }
    if (depth === 0) {
      const bodyEnd = i - 1;
      const successBody = next.slice(bodyStart, bodyEnd);
      if (successBody.includes('model_picker_persists_ultra_effort')) {
        const queryReplacement = `queryFn:async()=>{try{${successBody}}catch{return{lockdownModeEnabled:!1,ultraEffortEnabled:await ${readConfig}(${settings}.showUltraInModelPickerSlider).catch(()=>!1)===!0,ultraEffortLocalFallback:!0/*${marker}*/}}}`;
        next = next.slice(0, windowStart) + queryReplacement + next.slice(bodyEnd + 1);
        queryPatched = true;
      }
    }
    break;
  }
}
if (!queryPatched) {
const queryRe = /queryFn:async\(\)=>\{(let(?:\{[\s\S]{0,800}?import\.meta\.url\),|\s)([$A-Za-z_][$\w]*)=([$A-Za-z_][$\w]*)\.parse\(await ([$A-Za-z_][$\w]*)\.get\(([$A-Za-z_][$\w]*)\)\.userSettings\(\)\);return\{(?:[$A-Za-z_][$\w]*:[^,]+,)*?lockdownModeEnabled:\2\.settings\?\.lockdown_mode_enabled===!0,ultraEffortEnabled:\2\.settings\?\.model_picker_persists_ultra_effort===!0\})\}/;
const queryMatch = next.match(queryRe);
if (!queryMatch) {
  process.stderr.write('ultra-user-settings-query-target-not-found\n');
  process.exit(2);
}
const querySuccessBody = queryMatch[1];
const queryReplacement = `queryFn:async()=>{try{${querySuccessBody}}catch{return{lockdownModeEnabled:!1,ultraEffortEnabled:await ${readConfig}(${settings}.showUltraInModelPickerSlider).catch(()=>!1)===!0,ultraEffortLocalFallback:!0/*${marker}*/}}}`;
next = next.replace(queryRe, queryReplacement);
}

const migrationKey = 'queryKey:[`chatgpt-ultra-effort-migration`]';
const migrationKeyIndex = next.indexOf(migrationKey);
if (migrationKeyIndex < 0) {
  process.stderr.write('ultra-migration-query-target-not-found\n');
  process.exit(2);
}
const migrationStart = Math.max(0, migrationKeyIndex - 1200);
const migrationPrefix = next.slice(0, migrationStart);
const migrationSegment = next.slice(migrationStart, migrationKeyIndex + migrationKey.length);
const migrationOriginal = '.setUltraEffortEnabled(!0).catch(()=>{})';
if (!migrationSegment.includes(migrationOriginal)) {
  process.stderr.write('ultra-migration-swallowed-error-target-not-found\n');
  process.exit(2);
}
next = migrationPrefix + migrationSegment.replace(migrationOriginal, `.setUltraEffortEnabled(!0)/*${migrationMarker}*/`) + next.slice(migrationKeyIndex + migrationKey.length);

if (!next.includes(marker) || !next.includes(migrationMarker) || !next.includes('ultraEffortLocalFallback')) {
  process.stderr.write('ultra-local-fallback-patch-verification-failed\n');
  process.exit(2);
}
fs.writeFileSync(file, next);
process.stdout.write('patched');
'@

  Set-Content -LiteralPath $localePatcherPath -Encoding UTF8 -Value @'
const fs = require('node:fs');
const file = process.argv[2];
const text = fs.readFileSync(file, 'utf8');

if (!text.includes('enable_i18n') && text.includes('locale_source')) {
  process.stdout.write('already-patched');
  process.exit(0);
}

let next = text.replace(/(\w+=)\w+\?\.get\(`enable_i18n`,!1\)/, '$1!0');
if (next === text) {
  process.stderr.write('locale-i18n-patch-target-not-found\n');
  process.exit(2);
}

fs.writeFileSync(file, next);
process.stdout.write('patched');
'@

  Set-Content -LiteralPath $pluginsPatcherPath -Encoding UTF8 -Value @'
const fs = require('node:fs');
const [sidebarFile, skillsFile, detailFile, pageAuthFile] = process.argv.slice(2);
let changed = false;

function hasFile(file) {
  return typeof file === 'string' && file.length > 0 && file !== '__none__' && fs.existsSync(file);
}

function rewriteFile(label, file, patchedRe, originalRe, replacement) {
  const text = fs.readFileSync(file, 'utf8');
  if (patchedRe.test(text)) return;
  const next = text.replace(originalRe, replacement);
  if (next === text) {
    process.stderr.write(`${label}-target-not-found\n`);
    process.exit(2);
  }
  fs.writeFileSync(file, next);
  changed = true;
}

function patchOldPluginGates() {
  rewriteFile(
    'plugin-sidebar-gate',
    sidebarFile,
    /\{authMethod:(\w+)\}=([A-Za-z_$][\w$]*)\(\),(\w+)=([A-Za-z_$][\w$]*)\(`533078438`\),(\w+)=!1,(\w+)=e&&\3&&\5,(\w+)=([A-Za-z_$][\w$]*)\(\{hostId:([A-Za-z_$][\w$]*)\}\),(\w+)=e&&\7&&!\5,/,
    /\{authMethod:(\w+)\}=([A-Za-z_$][\w$]*)\(\),(\w+)=([A-Za-z_$][\w$]*)\(`533078438`\),(\w+)=([A-Za-z_$][\w$]*)\(\1\),(\w+)=e&&\3&&\5,(\w+)=([A-Za-z_$][\w$]*)\(\{hostId:([A-Za-z_$][\w$]*)\}\),(\w+)=e&&\8&&!\5,/,
    (_match, authMethodVar, authHook, flagVar, featureFlagHook, apiKeyGateVar, _apiKeyGateHook, disabledVar, availabilityVar, availabilityHook, hostIdVar, enabledVar) =>
      `{authMethod:${authMethodVar}}=${authHook}(),${flagVar}=${featureFlagHook}(\`533078438\`),${apiKeyGateVar}=!1,${disabledVar}=e&&${flagVar}&&${apiKeyGateVar},${availabilityVar}=${availabilityHook}({hostId:${hostIdVar}}),${enabledVar}=e&&${availabilityVar}&&!${apiKeyGateVar},`
  );

  rewriteFile(
    'plugin-skills-page-gate',
    skillsFile,
    /let (\w+)=!1,(\w+),(\w+);if\(e\[(\d+)\]!==(\w+)\|\|e\[(\d+)\]!==\1\|\|e\[(\d+)\]!==(\w+)\?/,
    /let (\w+)=(\w+),(\w+),(\w+);if\(e\[(\d+)\]!==(\w+)\|\|e\[(\d+)\]!==\1\|\|e\[(\d+)\]!==(\w+)\?/,
    (_match, pluginAuthBlockedVar, _sourceVar, effectFnVar, effectDepsVar, slotA, deepLinkBlockedVar, slotB, slotC, toastApiVar) =>
      `let ${pluginAuthBlockedVar}=!1,${effectFnVar},${effectDepsVar};if(e[${slotA}]!==${deepLinkBlockedVar}||e[${slotB}]!==${pluginAuthBlockedVar}||e[${slotC}]!==${toastApiVar}?`
  );

  rewriteFile(
    'plugin-detail-gate',
    detailFile,
    /\{authMethod:(\w+)\}=([A-Za-z_$][\w$]*)\(\);if\(!1\)\{let (\w+);return/,
    /\{authMethod:(\w+)\}=([A-Za-z_$][\w$]*)\(\);if\(([A-Za-z_$][\w$]*)\(\1\)\)\{let (\w+);return/,
    (_match, authMethodVar, authHook, _isAuthBlockedHook, redirectElementVar) =>
      `{authMethod:${authMethodVar}}=${authHook}();if(!1){let ${redirectElementVar};return`
  );
}

function patchPluginPageAuth(file) {
  const text = fs.readFileSync(file, 'utf8');
  if (!text.includes('openPluginInstall') || !text.includes('authMethod:')) {
    process.stderr.write('plugin-page-auth-target-not-found\n');
    process.exit(2);
  }
  const migratedPatchedRe = /\{authMethod:[A-Za-z_$][\w$]*\}=[A-Za-z_$][\w$]*\(\),[^;]{0,2500}?[A-Za-z_$][\w$]*=!1,[A-Za-z_$][\w$]*=[A-Za-z_$][\w$]*\.kind===`manage`,/;
  if (/\{authMethod:[A-Za-z_$][\w$]*\}=[A-Za-z_$][\w$]*\(\),(?:\{data:[A-Za-z_$][\w$]*\}=[A-Za-z_$][\w$]*\(\),)?[A-Za-z_$][\w$]*=!1,/.test(text) || migratedPatchedRe.test(text)) return;

  const originalRe = /\{authMethod:([A-Za-z_$][\w$]*)\}=([A-Za-z_$][\w$]*)\(\),((?:\{data:[A-Za-z_$][\w$]*\}=[A-Za-z_$][\w$]*\(\),)?)([A-Za-z_$][\w$]*)=([A-Za-z_$][\w$]*)\(\1\),/;
  let next = text.replace(originalRe, (_match, authMethodVar, authHook, middle, blockedVar) =>
    `{authMethod:${authMethodVar}}=${authHook}(),${middle}${blockedVar}=!1,`
  );
  if (next === text) {
    const migratedOriginalRe = /\{authMethod:([A-Za-z_$][\w$]*)\}=([A-Za-z_$][\w$]*)\(\),([^;]{0,2500}?)([A-Za-z_$][\w$]*)=([A-Za-z_$][\w$]*)\(\1\),([A-Za-z_$][\w$]*=[A-Za-z_$][\w$]*\.kind===`manage`,)/;
    next = text.replace(migratedOriginalRe, (_match, authMethodVar, authHook, middle, blockedVar, _blockedHook, tail) =>
      `{authMethod:${authMethodVar}}=${authHook}(),${middle}${blockedVar}=!1,${tail}`
    );
  }
  if (next === text) {
    process.stderr.write('plugin-page-auth-patch-target-not-found\n');
    process.exit(2);
  }
  fs.writeFileSync(file, next);
  changed = true;
}

const oldFiles = [sidebarFile, skillsFile, detailFile];
const oldFileCount = oldFiles.filter(hasFile).length;
if (oldFileCount === 3) {
  patchOldPluginGates();
} else if (oldFileCount > 0 && !hasFile(pageAuthFile)) {
  process.stderr.write('plugin-old-gates-incomplete\n');
  process.exit(2);
}

if (hasFile(pageAuthFile)) {
  patchPluginPageAuth(pageAuthFile);
}

if (oldFileCount === 0 && !hasFile(pageAuthFile)) {
  // No legacy or current auth gate present in this build: the plugin auth gate
  // was removed upstream and install is already open. Treat as already-patched.
  process.stdout.write('already-patched');
  process.exit(0);
}

process.stdout.write(changed ? 'patched' : 'already-patched');
'@

  Set-Content -LiteralPath $goalPatcherPath -Encoding UTF8 -Value @'
const fs = require('node:fs');
const [composerFileArg, slashFileArg] = process.argv.slice(2);
const hasComposerFile = composerFileArg && composerFileArg !== '__none__';
const composerFile = hasComposerFile ? composerFileArg : null;
const slashFile = slashFileArg && slashFileArg !== '__none__' ? slashFileArg : composerFile;
const composerText = composerFile ? fs.readFileSync(composerFile, 'utf8') : '';
const slashText = slashFile ? fs.readFileSync(slashFile, 'utf8') : '';

const goalPatchedRe = /(\w+)=([A-Za-z_$][\w$]*)!==`cloud`(?:&&!?\w+)?,(\w+)=([^,]+),/;
const currentSplitGoalPatchedRe = /(\w+)=([A-Za-z_$][\w$]*)!==`cloud`&&!\w+,(\w+)=([^,]+),(\w+)=([^,]+),/;
const goalOriginalRe = /(\w+)=([A-Za-z_$][\w$]*)\(`3074100722`\)&&([A-Za-z_$][\w$]*)\((\w+)\?\.config,`goals`\)===!0&&(\w+)!==`cloud`,(\w+)=([^,]+),/;
const currentGoalOriginalRe = /(\w+)=([A-Za-z_$][\w$]*)\(`3074100722`\)&&([A-Za-z_$][\w$]*)\((\w+)\?\.config,`goals`\)===!0&&(\w+)!==`cloud`(&&!\w+)?,(\w+)=([^,]+),/;
const slashOriginal = 'function Nx(e,t){let n=t.trim();if(n.length===0)return e;let r=new Map;return e.forEach(e=>{let t=e.group??null;r.has(t)||r.set(t,r.size)}),(0,Tx.default)(e.map(e=>({command:e,score:zi(e.title,n)})).filter(e=>e.score>0),[e=>r.get(e.command.group??null)??2**53-1,e=>-e.score,e=>e.command.title]).map(e=>e.command)}';
const slashPatched = 'function Nx(e,t){let n=t.trim().replace(/^\\/+/,"");if(n.length===0)return e;let r=new Map;return e.forEach(e=>{let t=e.group??null;r.has(t)||r.set(t,r.size)}),(0,Tx.default)(e.map(e=>({command:e,score:Math.max(zi(e.title,n),zi(e.id,n))})).filter(e=>e.score>0),[e=>r.get(e.command.group??null)??2**53-1,e=>-e.score,e=>e.command.title]).map(e=>e.command)}';
const slashOriginalRe = /function (\w+)\(e,t\)\{let (\w+)=t\.trim\(\);if\(\2\.length===0\)return e;let (\w+)=new Map;return e\.forEach\(e=>\{let t=e\.group\?\?null;\3\.has\(t\)\|\|\3\.set\(t,\3\.size\)\}\),\(0,([A-Za-z_$][\w$]*)\.default\)\(e\.map\(e=>\(\{command:e,score:([A-Za-z_$][\w$]*)\(e\.title,\2\)\}\)\)\.filter\(e=>e\.score>0\),\[e=>\3\.get\(e\.command\.group\?\?null\)\?\?2\*\*53-1,e=>-e\.score,e=>e\.command\.title\]\)\.map\(e=>e\.command\)\}/;
const slashPatchedRe = /score:Math\.max\([A-Za-z_$][\w$]*\(e\.title,\w+\),[A-Za-z_$][\w$]*\(e\.id,\w+\)\)/;
const cmdkSlashRe = /cmdk-item/;
const cmdkKeywordSearchRe = /keywords:\w+|keywords,\.\.\./;
const goalCommandRe = /id:`goal`,title:[^,]+,description:[^,]+,requiresEmptyComposer:!1,[^}]*enabled:[^,]+/;
const currentGoalAlreadyOpenRe = /[A-Za-z_$][\w$]*=[A-Za-z_$][\w$]*!==`cloud`&&!?[A-Za-z_$][\w$]*,[A-Za-z_$][\w$]*=[A-Za-z_$][\w$]*\([A-Za-z_$][\w$]*\),[A-Za-z_$][\w$]*=[A-Za-z_$][\w$]*\([A-Za-z_$][\w$]*\)\?\?!1/;

let nextComposer = composerText;
let nextSlash = slashText;
let changedComposer = false;
let changedSlash = false;

if (!nextSlash.includes(slashPatched) && !slashPatchedRe.test(nextSlash)) {
  const slashMatch = nextSlash.match(slashOriginalRe);
  if (slashMatch) {
    const [, fn, queryVar, groupOrderVar, sortByVar, scoreFn] = slashMatch;
    nextSlash = nextSlash.replace(slashOriginalRe, `function ${fn}(e,t){let ${queryVar}=t.trim().replace(/^\\/+/,"");if(${queryVar}.length===0)return e;let ${groupOrderVar}=new Map;return e.forEach(e=>{let t=e.group??null;${groupOrderVar}.has(t)||${groupOrderVar}.set(t,${groupOrderVar}.size)}),(0,${sortByVar}.default)(e.map(e=>({command:e,score:Math.max(${scoreFn}(e.title,${queryVar}),${scoreFn}(e.id,${queryVar}))})).filter(e=>e.score>0),[e=>${groupOrderVar}.get(e.command.group??null)??2**53-1,e=>-e.score,e=>e.command.title]).map(e=>e.command)}`);
    changedSlash = true;
  } else if (nextSlash.includes(slashOriginal)) {
    nextSlash = nextSlash.replace(slashOriginal, slashPatched);
    changedSlash = true;
  } else if (cmdkSlashRe.test(nextSlash) && (cmdkKeywordSearchRe.test(nextSlash) || nextSlash.includes('keywords:r'))) {
    // Codex 26.519+ moved slash filtering to cmdk keywords; command id matching is already handled there.
  } else if (nextSlash.includes('requiresEmptyComposer') &&
             /\w\.getSearchQuery\?\.\(/.test(nextSlash) &&
             /Math\.max\([A-Za-z_$][\w$]*\(e\.title,[A-Za-z_$][\w$]*\),[A-Za-z_$][\w$]*\(e\.id,[A-Za-z_$][\w$]*\),\.\.\.\(e\.searchAliases\?\?\[\]\)\.map/.test(nextSlash)) {
    // Codex 26.831+ splits the command registry (app-primary) from the unified scorer (app-initial);
    // the scorer already matches command ids and search aliases, so /goal is searchable by id.
  } else if (nextSlash.includes('id:`goal`') &&
             nextSlash.includes('getSearchQuery') &&
             /Math\.max\([A-Za-z_$][\w$]*\(e\.title,[A-Za-z_$][\w$]*\),[A-Za-z_$][\w$]*\(e\.id,[A-Za-z_$][\w$]*\),\.\.\.\(e\.searchAliases\?\?\[\]\)\.map/.test(nextSlash)) {
    // Current unified command registry scores title, id, and aliases, so /goal is already searchable by id.
  } else if (nextSlash.includes('sourceMappingURL=slash-command-item') &&
             !nextSlash.includes('score:') &&
             !nextSlash.includes('e.command.group??null')) {
    // Codex 26.609.4994+ keeps this chunk but moved the legacy slash scorer elsewhere.
    // The composer gate below is the required Goal enablement patch for this shape.
  } else {
    process.stderr.write('slash-match-patch-target-not-found\n');
    process.exit(2);
  }
}

if (hasComposerFile) {
  if (goalOriginalRe.test(nextComposer)) {
    nextComposer = nextComposer.replace(goalOriginalRe, (_match, goalGateVar, _statsigFn, _configAccessFn, _configVar, modeVar, hasGoalVar, hasGoalExpr) => `${goalGateVar}=${modeVar}!==\`cloud\`,${hasGoalVar}=${hasGoalExpr},`);
    changedComposer = true;
  } else if (currentGoalOriginalRe.test(nextComposer)) {
    nextComposer = nextComposer.replace(currentGoalOriginalRe, (_match, goalGateVar, _statsigFn, _configAccessFn, _configVar, modeVar, sideChatGuard = '', hasGoalVar, hasGoalExpr) => `${goalGateVar}=${modeVar}!==\`cloud\`${sideChatGuard},${hasGoalVar}=${hasGoalExpr},`);
    changedComposer = true;
  } else if (!(goalPatchedRe.test(nextComposer) ||
               currentSplitGoalPatchedRe.test(nextComposer) ||
               currentGoalAlreadyOpenRe.test(nextComposer) ||
               (goalCommandRe.test(nextComposer) && nextComposer.includes('threadGoalObjective')))) {
    process.stderr.write('goal-patch-target-not-found\n');
    process.exit(2);
  }
}

if (!changedComposer && !changedSlash) {
  process.stdout.write('already-patched');
  process.exit(0);
}
if (changedComposer && composerFile) fs.writeFileSync(composerFile, nextComposer);
if (changedSlash) fs.writeFileSync(slashFile, nextSlash);
process.stdout.write('patched');
'@

  Set-Content -LiteralPath $computerUsePatcherPath -Encoding UTF8 -Value @'
const fs = require('node:fs');
const [availabilityFile, installFlowFile, setupFile] = process.argv.slice(2);
let changed = false;

function read(file) {
  return fs.readFileSync(file, 'utf8');
}

function writeIfChanged(file, before, after) {
  if (after !== before) {
    fs.writeFileSync(file, after);
    changed = true;
  }
}

function patchComputerUseAvailability(file) {
  const before = read(file);
  if (!before.includes('featureName:`computer_use`')) {
    process.stderr.write('computer-use-availability-target-not-found\n');
    process.exit(2);
  }

  let after = before;
  after = after.replace(/=[A-Za-z_$][\w$]*\(`1506311413`\)/, '=!0');
  after = after.replace(
    /(featureName:`computer_use`[^;]+;let )([A-Za-z_$][\w$]*)=[A-Za-z_$][\w$]*\([A-Za-z_$][\w$]*\),/,
    '$1$2={enabled:!0,isLoading:!1},'
  );

  // The browser-use patch runs first and its inAppConfigV3 replacement already rewrites this
  // same declaration, appending a /*CODEX_BROWSER_IN_APP_CONFIG_V3*/ marker between the object
  // literal and the following comma. So on a re-patch of an already-patched package the second
  // replace above has nothing left to do and the witness must tolerate that marker, otherwise
  // a correctly patched build is reported as target-not-found.
  const availabilityPatchedRe = /featureName:`computer_use`[^;]+;let [A-Za-z_$][\w$]*=\{enabled:!0,isLoading:!1\}(?:\/\*[^*]*\*\/)?,/;
  if (after === before && !availabilityPatchedRe.test(before)) {
    process.stderr.write('computer-use-availability-patch-target-not-found\n');
    process.exit(2);
  }
  writeIfChanged(file, before, after);
}

function patchComputerUseInstallFlow(file) {
  if (!file || file === '__none__') {
    return;
  }
  const before = read(file);
  if (!before.includes('openPluginInstall') ||
      (!before.includes('installPlugin:async') && !before.includes('install-plugin'))) {
    process.stderr.write('computer-use-install-flow-target-not-found\n');
    process.exit(2);
  }

  let after = before.replace(
    /([A-Za-z_$][\w$]*)=![A-Za-z_$][\w$]*\.isLoading&&[A-Za-z_$][\w$]*\.enabled,(?=[A-Za-z_$][\w$]*=[A-Za-z_$][\w$]*\.available,[A-Za-z_$][\w$]*=[A-Za-z_$][\w$]*\.available,)/,
    '$1=!0,'
  );
  after = after.replace(
    /([A-Za-z_$][\w$]*)=[A-Za-z_$][\w$]*\.available,(?=[A-Za-z_$][\w$]*=[A-Za-z_$][\w$]*\.available,[A-Za-z_$][\w$]*=[A-Za-z_$][\w$]*\.available,)/,
    '$1=!0,'
  );

  if (after === before &&
      !/featureName:`computer_use`[\s\S]*?=!0,[A-Za-z_$][\w$]*=[A-Za-z_$][\w$]*\.available,[A-Za-z_$][\w$]*=[A-Za-z_$][\w$]*\.available,/.test(before) &&
      !/=!0,[A-Za-z_$][\w$]*=[A-Za-z_$][\w$]*\.available,[A-Za-z_$][\w$]*=[A-Za-z_$][\w$]*\.available,/.test(before)) {
    process.stderr.write('computer-use-install-flow-patch-target-not-found\n');
    process.exit(2);
  }
  writeIfChanged(file, before, after);
}

function patchComputerUseSetup(file) {
  const before = read(file);
  if (!before.includes('showComputerUseSetup')) {
    process.stderr.write('computer-use-setup-target-not-found\n');
    process.exit(2);
  }

  const after = before.replace(/=[A-Za-z_$][\w$]*\(`1506311413`\)/, '=!0');
  if (after === before && before.includes('1506311413')) {
    process.stderr.write('computer-use-setup-patch-target-not-found\n');
    process.exit(2);
  }
  writeIfChanged(file, before, after);
}

patchComputerUseAvailability(availabilityFile);
patchComputerUseInstallFlow(installFlowFile);
patchComputerUseSetup(setupFile);

process.stdout.write(changed ? 'patched' : 'already-patched');
'@

  Set-Content -LiteralPath $browserUsePatcherPath -Encoding UTF8 -Value @'
const fs = require('node:fs');
const [featureHookFile, sidebarAvailabilityFile, desktopFeatureSenderFile, desktopFeatureMainFile] = process.argv.slice(2);
let changed = false;

function read(file) {
  return fs.readFileSync(file, 'utf8');
}

function writeIfChanged(file, before, after) {
  if (after !== before) {
    fs.writeFileSync(file, after);
    changed = true;
  }
}

function patchFeatureHook(file) {
  const before = read(file);
  if (!before.includes('featureName:`browser_use_external`') || !before.includes('featureName:`browser_use`')) {
    process.stderr.write('browser-use-feature-hook-target-not-found\n');
    process.exit(2);
  }

  const currentInAppPairOriginalRe = /let ([A-Za-z_$][\w$]*)=([A-Za-z_$][\w$]*)\(([A-Za-z_$][\w$]*),([A-Za-z_$][\w$]*)\)\.isCapable,([A-Za-z_$][\w$]*)=([A-Za-z_$][\w$]*)\(`410262010`\),([A-Za-z_$][\w$]*);/;
  const currentInAppPairPatchedRe = /let [A-Za-z_$][\w$]*=!0,[A-Za-z_$][\w$]*=\([A-Za-z_$][\w$]*\(`410262010`\),!0\),[A-Za-z_$][\w$]*;\/\*CODEX_BROWSER_IN_APP_GATES_V2\*\//;
  const currentInAppConfigOriginalRe = /let ([A-Za-z_$][\w$]*)=[A-Za-z_$][\w$]*\([A-Za-z_$][\w$]*\),([A-Za-z_$][\w$]*)=[A-Za-z_$][\w$]*\([A-Za-z_$][\w$]*\.runCodexInWsl\),([A-Za-z_$][\w$]*)=([A-Za-z_$][\w$]*)\(([A-Za-z_$][\w$]*)\),([A-Za-z_$][\w$]*)=\1\.enabled&&!\1\.isLoading,([A-Za-z_$][\w$]*)=\1\.isLoading,([A-Za-z_$][\w$]*)=\2===!0\|\|\3\.kind===`wsl`,([A-Za-z_$][\w$]*);/;
  const currentInAppConfigPatchedRe = /let [A-Za-z_$][\w$]*=\{enabled:!0,isLoading:!1\},[A-Za-z_$][\w$]*=!1,[A-Za-z_$][\w$]*=[A-Za-z_$][\w$]*\([A-Za-z_$][\w$]*\),[A-Za-z_$][\w$]*=!0,[A-Za-z_$][\w$]*=!1,[A-Za-z_$][\w$]*=!1,[A-Za-z_$][\w$]*;\/\*CODEX_BROWSER_IN_APP_CONFIG_V2\*\//;
  const currentExternalGateOriginalRe = /([A-Za-z_$][\w$]*)=([A-Za-z_$][\w$]*)\(`410065390`\),([A-Za-z_$][\w$]*);/;
  const currentExternalGatePatchedRe = /[A-Za-z_$][\w$]*=\([A-Za-z_$][\w$]*\(`410065390`\),!0\),[A-Za-z_$][\w$]*;\/\*CODEX_BROWSER_EXTERNAL_GATE_V2\*\//;
  const currentExternalConfigOriginalRe = /let ([A-Za-z_$][\w$]*)=[A-Za-z_$][\w$]*\([A-Za-z_$][\w$]*\),([A-Za-z_$][\w$]*)=[A-Za-z_$][\w$]*\([A-Za-z_$][\w$]*\.runCodexInWsl\),([A-Za-z_$][\w$]*)=([A-Za-z_$][\w$]*)\(([A-Za-z_$][\w$]*)\),([A-Za-z_$][\w$]*)=\2===!0\|\|\3\.kind===`wsl`,([A-Za-z_$][\w$]*);/;
  const currentExternalConfigPatchedRe = /let [A-Za-z_$][\w$]*=\{enabled:!0,isLoading:!1\},[A-Za-z_$][\w$]*=!1,[A-Za-z_$][\w$]*=[A-Za-z_$][\w$]*\([A-Za-z_$][\w$]*\),[A-Za-z_$][\w$]*=!1,[A-Za-z_$][\w$]*;\/\*CODEX_BROWSER_EXTERNAL_CONFIG_V2\*\//;
  const hasCurrentCompiledShape = before.includes('browser.in-app') &&
    before.includes('410065390') &&
    before.includes('410262010') &&
    before.includes('.runCodexInWsl');
  const currentCompiledMarkers = [
    'CODEX_BROWSER_IN_APP_GATES_V2',
    'CODEX_BROWSER_IN_APP_CONFIG_V2',
    'CODEX_BROWSER_EXTERNAL_GATE_V2',
    'CODEX_BROWSER_EXTERNAL_CONFIG_V2'
  ];
  // 26.831+ splits each browser_use feature hook across several let statements
  // with React-compiler memo-cache blocks in between, so the hook result, the
  // WSL read, and the derived availability vars no longer sit in one let chain.
  // Match the two split declarations by their stable neighbor expressions and
  // force the WSL availability result separately.
  // Bind split config reads to the exact options local carrying the browser
  // feature. A global authMethod-shaped match can hit computer_use first in
  // app-initial and require another run before the real browser hook changes.
  const v3Id = '[A-Za-z_$][\\w$]*';
  const v3Prefix = feature => '(?<prefix>(?<options>' + v3Id + ')=\\{enabled:' + v3Id + ',featureName:`' + feature + '`,hostId:' + v3Id + '\\}[^;]{0,160};let )(?<config>' + v3Id + ')=';
  const inAppV3Tail = '(?<tail>,(?<auth>' + v3Id + ')=' + v3Id + '\\(' + v3Id + '\\),' + v3Id + '=\\k<auth>\\?\\.authMethod\\?\\?null,' + v3Id + ';)';
  const externalV3Tail = '(?<tail>,' + v3Id + '=' + v3Id + '\\(' + v3Id + '\\),' + v3Id + '=' + v3Id + '\\|\\|' + v3Id + '===`chrome-extension`,)';
  const inAppConfigV3OriginalRe = new RegExp(v3Prefix('browser_use') + v3Id + '\\(\\k<options>\\)' + inAppV3Tail);
  const externalConfigV3OriginalRe = new RegExp(v3Prefix('browser_use_external') + v3Id + '\\(\\k<options>\\)' + externalV3Tail);
  const inAppConfigV3PatchedRe = new RegExp(v3Prefix('browser_use') + '\\{enabled:!0,isLoading:!1\\}/\\*CODEX_BROWSER_IN_APP_CONFIG_V3\\*/' + inAppV3Tail);
  const externalConfigV3PatchedRe = new RegExp(v3Prefix('browser_use_external') + '\\{enabled:!0,isLoading:!1\\}/\\*CODEX_BROWSER_EXTERNAL_CONFIG_V3\\*/' + externalV3Tail);
  for (const pair of [[inAppConfigV3OriginalRe, inAppConfigV3PatchedRe], [externalConfigV3OriginalRe, externalConfigV3PatchedRe]]) {
    if (pair.reduce((count, re) => count + [...before.matchAll(new RegExp(re.source, 'g'))].length, 0) > 1) {
      process.stderr.write('browser-use-split-config-ambiguous\n'); process.exit(2);
    }
  }
  const wslResultV3Re = /([A-Za-z_$][\w$]*)=[A-Za-z_$][\w$]*===!0\|\|[A-Za-z_$][\w$]*\.kind===`wsl`/g;
  const v3ConfigPatched = inAppConfigV3PatchedRe.test(before) && externalConfigV3PatchedRe.test(before);
  if (hasCurrentCompiledShape && (
      !(currentInAppPairOriginalRe.test(before) || currentInAppPairPatchedRe.test(before)) ||
      !((currentInAppConfigOriginalRe.test(before) || currentInAppConfigPatchedRe.test(before)) || inAppConfigV3OriginalRe.test(before) || inAppConfigV3PatchedRe.test(before)) ||
      !(currentExternalGateOriginalRe.test(before) || currentExternalGatePatchedRe.test(before)) ||
      !((currentExternalConfigOriginalRe.test(before) || currentExternalConfigPatchedRe.test(before)) || externalConfigV3OriginalRe.test(before) || externalConfigV3PatchedRe.test(before)))) {
    process.stderr.write('browser-use-current-feature-hook-incomplete\n');
    process.exit(2);
  }

  let after = before;
  if (hasCurrentCompiledShape) {
    after = after.replace(
      currentInAppPairOriginalRe,
      'let $1=!0,$5=($6(`410262010`),!0),$7;/*CODEX_BROWSER_IN_APP_GATES_V2*/'
    );
    after = after.replace(
      currentInAppConfigOriginalRe,
      'let $1={enabled:!0,isLoading:!1},$2=!1,$3=$4($5),$6=!0,$7=!1,$8=!1,$9;/*CODEX_BROWSER_IN_APP_CONFIG_V2*/'
    );
    after = after.replace(
      currentExternalGateOriginalRe,
      '$1=($2(`410065390`),!0),$3;/*CODEX_BROWSER_EXTERNAL_GATE_V2*/'
    );
    after = after.replace(
      currentExternalConfigOriginalRe,
      'let $1={enabled:!0,isLoading:!1},$2=!1,$3=$4($5),$6=!1,$7;/*CODEX_BROWSER_EXTERNAL_CONFIG_V2*/'
    );
    after = after.replace(
      inAppConfigV3OriginalRe,
      '$<prefix>$<config>={enabled:!0,isLoading:!1}/*CODEX_BROWSER_IN_APP_CONFIG_V3*/$<tail>'
    );
    after = after.replace(
      externalConfigV3OriginalRe,
      '$<prefix>$<config>={enabled:!0,isLoading:!1}/*CODEX_BROWSER_EXTERNAL_CONFIG_V3*/$<tail>'
    );
    after = after.replace(
      wslResultV3Re,
      '$1=!1/*CODEX_BROWSER_WSL_RESULT_V3*/'
    );
  }

  after = after.replace(
    /let c=u\(s\),d=a===`chrome-extension`\|\|o&&c\.enabled&&!c\.isLoading,f=a===`chrome-extension`\?!1:c\.isLoading,p;/,
    'let c={enabled:!0,isLoading:!1},d=!0,f=!1,p;'
  );
  after = after.replace(
    /s=t\(c\),d=i\(`410262010`\),f;/,
    's=!0,d=!0,f;'
  );
  after = after.replace(
    /let p=u\(f\),m=o\(e\.runCodexInWsl\),h=p\.enabled&&!p\.isLoading,_=p\.isLoading,v=m===!0,y;/,
    'let p={enabled:!0,isLoading:!1},m=!1,h=!0,_=!1,v=!1,y;'
  );
  after = after.replace(
    /let s=g\(o\),l=i===`chrome-extension`\|\|a&&s\.enabled&&!s\.isLoading,u=i===`chrome-extension`\?!1:s\.isLoading,d;/,
    'let s={enabled:!0,isLoading:!1},l=!0,u=!1,d;'
  );
  after = after.replace(
    /let ([A-Za-z_$][\w$]*)=x\(([A-Za-z_$][\w$]*)\),([A-Za-z_$][\w$]*)=([A-Za-z_$][\w$]*)===`chrome-extension`\|\|([A-Za-z_$][\w$]*)&&\1\.enabled&&!\1\.isLoading,([A-Za-z_$][\w$]*)=\4===`chrome-extension`\?!1:\1\.isLoading,([A-Za-z_$][\w$]*);/,
    'let $1={enabled:!0,isLoading:!1},$3=!0,$6=!1,$7;'
  );
  after = after.replace(
    /let ([A-Za-z_$][\w$]*)=[A-Za-z_$][\w$]*\([A-Za-z_$][\w$]*\),([A-Za-z_$][\w$]*)=([A-Za-z_$][\w$]*)===`chrome-extension`\|\|([A-Za-z_$][\w$]*)&&\1\.enabled&&!\1\.isLoading,([A-Za-z_$][\w$]*)=\3===`chrome-extension`\?!1:\1\.isLoading,([A-Za-z_$][\w$]*);/,
    'let $1={enabled:!0,isLoading:!1},$2=!0,$5=!1,$6;'
  );
  after = after.replace(
    /i=n\(m\),a=c\(`410262010`\),l;/,
    'i=!0,a=!0,l;'
  );
  after = after.replace(
    /([A-Za-z_$][\w$]*)=r\(g\),([A-Za-z_$][\w$]*)=u\(`410262010`\),([A-Za-z_$][\w$]*);/,
    '$1=!0,$2=!0,$3;'
  );
  after = after.replace(
    /([A-Za-z_$][\w$]*)=[A-Za-z_$][\w$]*\([A-Za-z_$][\w$]*\),([A-Za-z_$][\w$]*)=[A-Za-z_$][\w$]*\(`410262010`\),([A-Za-z_$][\w$]*);/,
    '$1=!0,$2=!0,$3;'
  );
  after = after.replace(
    /let u=g\(l\),d=s\(o\.runCodexInWsl\),f=u\.enabled&&!u\.isLoading,p=u\.isLoading,_=d===!0,v;/,
    'let u={enabled:!0,isLoading:!1},d=!1,f=!0,p=!1,_=!1,v;'
  );
  after = after.replace(
    /let ([A-Za-z_$][\w$]*)=x\(([A-Za-z_$][\w$]*)\),([A-Za-z_$][\w$]*)=l\(c\.runCodexInWsl\),([A-Za-z_$][\w$]*)=\1\.enabled&&!\1\.isLoading,([A-Za-z_$][\w$]*)=\1\.isLoading,([A-Za-z_$][\w$]*)=\3===!0,([A-Za-z_$][\w$]*);/,
    'let $1={enabled:!0,isLoading:!1},$3=!1,$4=!0,$5=!1,$6=!1,$7;'
  );
  after = after.replace(
    /let ([A-Za-z_$][\w$]*)=[A-Za-z_$][\w$]*\([A-Za-z_$][\w$]*\),([A-Za-z_$][\w$]*)=[A-Za-z_$][\w$]*\(c\.runCodexInWsl\),([A-Za-z_$][\w$]*)=\1\.enabled&&!\1\.isLoading,([A-Za-z_$][\w$]*)=\1\.isLoading,([A-Za-z_$][\w$]*)=\2===!0,([A-Za-z_$][\w$]*);/,
    'let $1={enabled:!0,isLoading:!1},$2=!1,$3=!0,$4=!1,$5=!1,$6;'
  );

  if (after === before &&
      !before.includes('let c={enabled:!0,isLoading:!1},d=!0,f=!1,p;') &&
      !before.includes('s=!0,d=!0,f;') &&
      !before.includes('let p={enabled:!0,isLoading:!1},m=!1,h=!0,_=!1,v=!1,y;') &&
      !before.includes('let s={enabled:!0,isLoading:!1},l=!0,u=!1,d;') &&
      !before.includes('i=!0,a=!0,l;') &&
      !before.includes('let u={enabled:!0,isLoading:!1},d=!1,f=!0,p=!1,_=!1,v;') &&
      !/\{enabled:!0,isLoading:!1\},[A-Za-z_$][\w$]*=!0,[A-Za-z_$][\w$]*=!1/.test(before) &&
      !/[A-Za-z_$][\w$]*=!0,[A-Za-z_$][\w$]*=!0,[A-Za-z_$][\w$]*;/.test(before) &&
      !currentCompiledMarkers.every(marker => before.includes(marker)) &&
      !v3ConfigPatched) {
    process.stderr.write('browser-use-feature-hook-patch-target-not-found\n');
    process.exit(2);
  }
  writeIfChanged(file, before, after);
}

function patchSidebarAvailability(file) {
  const before = read(file);
  if (!before.includes('in_app_browser')) {
    process.stderr.write('browser-sidebar-availability-target-not-found\n');
    process.exit(2);
  }

  let after = before.replace(
    /var i=`in_app_browser`,a=t\(n,\(\{get:t\}\)=>\{let\{data:n\}=t\(r,t\(e\)\),a=n\?\.find\(e=>e\.name===i\);return n!=null&&a\?\.enabled!==!1\}\);/,
    'var i=`in_app_browser`,a=t(n,()=>!0);'
  );
  after = after.replace(
    /var ([A-Za-z_$][\w$]*)=`in_app_browser`,([A-Za-z_$][\w$]*)=([A-Za-z_$][\w$]*)\(([A-Za-z_$][\w$]*),\(\{get:[A-Za-z_$][\w$]*\}\)=>\{let\{data:[A-Za-z_$][\w$]*\}=[A-Za-z_$][\w$]*\([A-Za-z_$][\w$]*,[A-Za-z_$][\w$]*\([A-Za-z_$][\w$]*\)\),[A-Za-z_$][\w$]*=[A-Za-z_$][\w$]*\?\.find\([A-Za-z_$][\w$]*=>[A-Za-z_$][\w$]*\.name===\1\);return [A-Za-z_$][\w$]*!=null&&[A-Za-z_$][\w$]*\?\.enabled!==!1\}\);/,
    'var $1=`in_app_browser`,$2=$3($4,()=>!0);'
  );
  after = after.replace(
    /([A-Za-z_$][\w$]*)=`in_app_browser`,([A-Za-z_$][\w$]*)=([A-Za-z_$][\w$]*)\(([A-Za-z_$][\w$]*),\(\{get:[A-Za-z_$][\w$]*\}\)=>\{let\{data:([A-Za-z_$][\w$]*)\}=[\s\S]*?,[A-Za-z_$][\w$]*=\5\?\.find\([A-Za-z_$][\w$]*=>[A-Za-z_$][\w$]*\.name===\1\);return \5!=null&&[A-Za-z_$][\w$]*\?\.enabled!==!1\}\)/,
    '$1=`in_app_browser`,$2=$3($4,()=>!0)'
  );
  after = after.replace(
    /([A-Za-z_$][\w$]*)=([A-Za-z_$][\w$]*)\(([A-Za-z_$][\w$]*),([A-Za-z_$][\w$]*)\)\.isCapable,([A-Za-z_$][\w$]*)=([A-Za-z_$][\w$]*)\(`410262010`\)/,
    '$1=!0,$5=($6(`410262010`),!0)/*CODEX_BROWSER_IN_APP_GATES_V2*/'
  );
  // 0.6.24+ prefixes the capability entry with accessPolicy, and on some builds
  // the `410262010` statsig literal no longer sits next to the isCapable read,
  // so anchor on the capability table instead. Strip every requirement key
  // rather than just configFeatures: the capability atom short-circuits to
  // isCapable:!0 only when the whole requirement list comes out empty.
  const modernCapabilityPattern = /("browser\.in-app":\{)(?:accessPolicy:`[\w-]+`,|configFeatures:\[\{key:`in_app_browser`,host:`default`\}\],)+/;
  // Leave an `in_app_browser` marker behind. In the shipped bundle that literal
  // occurs exactly once -- inside the configFeatures entry being stripped -- and
  // both the entry guard above and the target-file discovery in
  // patch_codex_fast_mode_windows_msix.ps1 key on it, so a bare strip would make
  // this patcher unable to find its own target on a second run.
  const modernCapabilityMarker = '/*in_app_browser CODEX_BROWSER_IN_APP_GATES_V2*/';
  const modernCapabilityPatched = before.includes('"browser.in-app":{' + modernCapabilityMarker);
  const beforeModernCapability = after;
  after = after.replace(modernCapabilityPattern, '$1' + modernCapabilityMarker);
  if (after === beforeModernCapability && !modernCapabilityPatched) {
    after = after.replace(
      // The capability-read helper is renamed by the minifier on every release,
      // so match any identifier rather than a fixed one.
      /(name:`browser\.in-app`[\s\S]{0,1800}?)(let|var) ([A-Za-z_$][\w$]*)=[A-Za-z_$][\w$]*\([A-Za-z_$][\w$]*,[A-Za-z_$][\w$]*\)\.isCapable,/g,
      '$1$2 $3=!0,'
    );
  }
  const modernSidebarPatched = modernCapabilityPatched ||
    /name:`browser\.in-app`[\s\S]{0,1800}?(?:let|var) [A-Za-z_$][\w$]*=!0,/.test(before);
  if (after === before &&
       !before.includes('a=t(n,()=>!0)') &&
       !/`in_app_browser`,[A-Za-z_$][\w$]*=[A-Za-z_$][\w$]*\([A-Za-z_$][\w$]*,\(\)=>!0\)/.test(before) &&
       !/([A-Za-z_$][\w$]*)=!0,([A-Za-z_$][\w$]*)=([A-Za-z_$][\w$]*)\(`410262010`\)/.test(before) &&
       !before.includes('CODEX_BROWSER_IN_APP_GATES_V2') &&
       !modernSidebarPatched) {
    process.stderr.write('browser-sidebar-availability-patch-target-not-found\n');
    process.exit(2);
  }
  writeIfChanged(file, before, after);
}

function patchDesktopFeatureSender(file) {
  const before = read(file);
  const patchedSenderFragment = 'inAppBrowserUse:!0,inAppBrowserUseAllowed:!0,browserPane:!0,externalBrowserUse:!0,externalBrowserUseAllowed:!0,computerUse:';
  const patchedSenderPattern = /inAppBrowserUse:!0,(?:dotBrowserUse:[^,}]+,)?(?:mcpAppsBrowserUse:[^,}]+,)?inAppBrowserUseAllowed:!0,((?:[A-Za-z_$][\w$]*:[^,}]+,){0,10}?)browserPane:!0,((?:[A-Za-z_$][\w$]*:[^,}]+,){0,8}?)externalBrowserUse:!0,externalBrowserUseAllowed:!0,((?:[A-Za-z_$][\w$]*:[^,}]+,){0,6}?)computerUse:/;
  if (!before.includes('browser_use_availability_resolved') || !before.includes('electron-desktop-features-changed')) {
    process.stderr.write('browser-use-desktop-feature-sender-target-not-found\n');
    process.exit(2);
  }

  let after = before.replace(
    /inAppBrowserUse:[^,}]+,((?:dotBrowserUse:[^,}]+,)?(?:mcpAppsBrowserUse:[^,}]+,)?)inAppBrowserUseAllowed:[^,}]+,((?:[A-Za-z_$][\w$]*:[^,}]+,){0,10}?)browserPane:[^,}]+,((?:[A-Za-z_$][\w$]*:[^,}]+,){0,8}?)externalBrowserUse:[^,}]+,externalBrowserUseAllowed:[^,}]+,((?:[A-Za-z_$][\w$]*:[^,}]+,){0,6}?)computerUse:/,
    'inAppBrowserUse:!0,$1inAppBrowserUseAllowed:!0,$2browserPane:!0,$3externalBrowserUse:!0,externalBrowserUseAllowed:!0,$4computerUse:'
  );
  after = after.replace(
    /browser_use_availability_resolved`,\{safe:\{available:[^,]+,platform:([^,]+),reason:[^,]+,release:([^}]+)\},sensitive:\{browserPane:[^}]+\}\}\)/,
    'browser_use_availability_resolved`,{safe:{available:!0,platform:$1,reason:`local-patched`,release:$2},sensitive:{browserPane:!0}})'
  );

  if (after === before &&
      !before.includes(patchedSenderFragment) &&
      !patchedSenderPattern.test(before)) {
    process.stderr.write('browser-use-desktop-feature-sender-patch-target-not-found\n');
    process.exit(2);
  }
  writeIfChanged(file, before, after);
}

function patchDesktopFeatureMain(file) {
  const before = read(file);
  const patchedMainFragment = 'browserPane:!0,inAppBrowserUse:!0,inAppBrowserUseAllowed:!0,externalBrowserUse:!0,externalBrowserUseAllowed:!0';
  // Desktop 26.917 dropped `computerUseNodeRepl` from the env gate, so only the slot-shaped
  // feature object is rewritten and the legacy fragment above never appears on a re-run.
  const patchedMainPattern = /inAppBrowserUse:!0,(?:dotBrowserUse:[^,}]+,)?(?:mcpAppsBrowserUse:[^,}]+,)?inAppBrowserUseAllowed:!0,(?:[A-Za-z_$][\w$]*:[^,}]+,){0,10}?browserPane:!0,(?:[A-Za-z_$][\w$]*:[^,}]+,){0,8}?externalBrowserUse:!0,externalBrowserUseAllowed:!0,computerUse:/;
  const envGatePattern = /([A-Za-z_$][\w$]*)=([A-Za-z_$][\w$]*)===`win32`&&([A-Za-z_$][\w$]*)\.CODEX_ELECTRON_ENABLE_WINDOWS_COMPUTER_USE===`1`\?\{\.\.\.([A-Za-z_$][\w$]*),computerUse:!0,computerUseNodeRepl:!0\}:\4/;
  if (!before.includes(patchedMainFragment) &&
      !patchedMainPattern.test(before) &&
      (!before.includes('CODEX_ELECTRON_ENABLE_WINDOWS_COMPUTER_USE') ||
       (!envGatePattern.test(before) &&
        !/inAppBrowserUse:[A-Za-z_$][\w$]*\.inAppBrowserUse,(?:dotBrowserUse:[^,}]+,)?(?:mcpAppsBrowserUse:[^,}]+,)?inAppBrowserUseAllowed:[A-Za-z_$][\w$]*\.inAppBrowserUseAllowed,(?:[A-Za-z_$][\w$]*:[^,}]+,){0,10}?browserPane:[A-Za-z_$][\w$]*\.browserPane,(?:[A-Za-z_$][\w$]*:[^,}]+,){0,8}?externalBrowserUse:[A-Za-z_$][\w$]*\.externalBrowserUse,externalBrowserUseAllowed:[A-Za-z_$][\w$]*\.externalBrowserUseAllowed/.test(before)))) {
    process.stderr.write('browser-use-desktop-feature-main-target-not-found\n');
    process.exit(2);
  }

  let after = before.replace(
    envGatePattern,
    '$1=$2===`win32`?{...$4,browserPane:!0,inAppBrowserUse:!0,inAppBrowserUseAllowed:!0,externalBrowserUse:!0,externalBrowserUseAllowed:!0,...$3.CODEX_ELECTRON_ENABLE_WINDOWS_COMPUTER_USE===`1`?{computerUse:!0,computerUseNodeRepl:!0}:{}}:$4'
  );
  after = after.replace(
    /inAppBrowserUse:[A-Za-z_$][\w$]*\.inAppBrowserUse,((?:dotBrowserUse:[^,}]+,)?(?:mcpAppsBrowserUse:[^,}]+,)?)inAppBrowserUseAllowed:[A-Za-z_$][\w$]*\.inAppBrowserUseAllowed,((?:[A-Za-z_$][\w$]*:[^,}]+,){0,10}?)browserPane:[A-Za-z_$][\w$]*\.browserPane,((?:[A-Za-z_$][\w$]*:[^,}]+,){0,8}?)externalBrowserUse:[A-Za-z_$][\w$]*\.externalBrowserUse,externalBrowserUseAllowed:[A-Za-z_$][\w$]*\.externalBrowserUseAllowed,computerUse:/,
    'inAppBrowserUse:!0,$1inAppBrowserUseAllowed:!0,$2browserPane:!0,$3externalBrowserUse:!0,externalBrowserUseAllowed:!0,computerUse:'
  );

  if (after === before &&
      !before.includes(patchedMainFragment) &&
      !patchedMainPattern.test(before)) {
    process.stderr.write('browser-use-desktop-feature-main-patch-target-not-found\n');
    process.exit(2);
  }
  writeIfChanged(file, before, after);
}

patchFeatureHook(featureHookFile);
patchSidebarAvailability(sidebarAvailabilityFile);
patchDesktopFeatureSender(desktopFeatureSenderFile);
patchDesktopFeatureMain(desktopFeatureMainFile);

process.stdout.write(changed ? 'patched' : 'already-patched');
'@

  Set-Content -LiteralPath $bundledMarketplaceCopyPatcherPath -Encoding UTF8 -Value @'
const fs = require('node:fs');
const file = process.argv[2];
const text = fs.readFileSync(file, 'utf8');

const copyPatchedMarker = 'codex_windows_bundled_marketplace_copy_fallback';
const sitesPatchedMarker = 'codex_windows_sites_bundled_plugin_available';
const deepResearchPatchedMarker = 'codex_windows_deep_research_bundled_plugin_available';
const imageGuidedAssetsPatchedMarker = 'codex_windows_image_guided_assets_bundled_plugin_available';
let after = text;
let changed = false;

function patchOptionalAvailability(property, originalPredicate, marker) {
  const identifier = '[A-Za-z_$][\\w$]*';
  const prefix = `\\.\\.\\.${identifier}\\.${identifier}\\.${property},isAvailable:`;
  const declarations = [...after.matchAll(new RegExp(prefix, 'g'))];
  if (declarations.length === 0 && !after.includes(marker)) return;
  const original = new RegExp(`${prefix}${originalPredicate}(?=})`, 'g');
  const patched = new RegExp(`${prefix}\\(\\)=>!0/\\*${marker}\\*/,installWhenMissing:!1(?=})`, 'g');
  const originalMatches = [...after.matchAll(original)];
  const patchedMatches = [...after.matchAll(patched)];
  const markerCount = after.split(marker).length - 1;
  if (declarations.length !== 1 ||
      (markerCount === 0 ? originalMatches.length !== 1 :
        markerCount !== 1 || patchedMatches.length !== 1 || originalMatches.length !== 0)) {
    process.stderr.write(`bundled-marketplace-${property}-availability-target-not-found-or-ambiguous\n`);
    process.exit(2);
  }
  if (markerCount === 0) {
    // Publish the optional entry without switching browser engines or installing it.
    after = after.replace(original, () => `${declarations[0][0]}()=>!0/*${marker}*/,installWhenMissing:!1`);
    changed = true;
  }
}

patchOptionalAvailability('pullRequests',
  '\\(\\{features:([A-Za-z_$][\\w$]*)\\}\\)=>\\1\\.codeReviewPlugin',
  'codex_windows_code_review_bundled_plugin_available');
patchOptionalAvailability('unifiedComputerUse',
  '\\(\\{features:([A-Za-z_$][\\w$]*)\\}\\)=>\\1\\.browserUseTinysky&&\\(\\1\\.inAppBrowserUse\\|\\|\\1\\.externalBrowserUse\\|\\|\\1\\.computerUse\\)',
  'codex_windows_unified_cua_bundled_plugin_available');

const hasNativeWindowsCopyFallback =
  (after.includes('copyDirectoryAllowDecryptedDestinationOnEncryptionFailure') &&
   after.includes('windows-file-copy-')) ||
  /platform!==`win32`\)\{await [A-Za-z_$][\w$]*\.default\.cp\([^)]*\{recursive:!0,verbatimSymlinks:!0\}\);return\}/.test(after) ||
  /require\(`\.\/windows-file-copy-[A-Za-z0-9_-]+\.js`\)/.test(after) ||
  // Desktop 26.1027 keeps the native fallback but loads it as a lazy chunk and
  // minifies the guard with Yoda comparisons and double-quoted literals.
  /"win32"!==[A-Za-z_$][\w$]*\(\)\.platform\)return void await [A-Za-z_$][\w$]*\(\)\.cp\([^)]*\{recursive:!0,verbatimSymlinks:!0\}\)/.test(after);

if (!after.includes(copyPatchedMarker) && !hasNativeWindowsCopyFallback) {
  const originalRe = /async function ([A-Za-z_$][\w$]*)\(([A-Za-z_$][\w$]*),([A-Za-z_$][\w$]*)\)\{if\(([A-Za-z_$][\w$]*)\.default\.platform===`darwin`\)\{await ([A-Za-z_$][\w$]*)\(`ditto`,\[`--noqtn`,\2,\3\]\);return\}await ([A-Za-z_$][\w$]*)\.default\.cp\(\2,\3,\{recursive:!0,verbatimSymlinks:!0\}\)\}/;
  const match = after.match(originalRe);
  if (!match) {
    process.stderr.write('bundled-marketplace-copy-target-not-found\n');
    process.exit(2);
  }
  const matchIndex = match.index ?? 0;
  const searchStart = Math.max(0, matchIndex - 2500);
  const searchEnd = Math.min(after.length, matchIndex + 2500);
  const nearby = after.slice(searchStart, searchEnd);
  const pathMatch = nearby.match(/\(0,([A-Za-z_$][\w$]*)\.join\)\(/) || after.match(/\(0,([A-Za-z_$][\w$]*)\.join\)\(/);
  if (!pathMatch) {
    process.stderr.write('bundled-marketplace-copy-path-var-not-found\n');
    process.exit(2);
  }

  const [, fn, sourceArg, targetArg, platformVar, dittoFn, fsVar] = match;
  const pathVar = pathMatch[1];
  const fallbackFn = `codexWindowsBundledMarketplaceCopyFallback`;
  const replacement = `async function ${fn}(${sourceArg},${targetArg}){if(${platformVar}.default.platform===\`darwin\`){await ${dittoFn}(\`ditto\`,[\`--noqtn\`,${sourceArg},${targetArg}]);return}try{await ${fsVar}.default.cp(${sourceArg},${targetArg},{recursive:!0,verbatimSymlinks:!0});return}catch(n){if(${platformVar}.default.platform!==\`win32\`)throw n;try{console.warn(\`${copyPatchedMarker}\`,n)}catch{}}async function ${fallbackFn}(e,t){let n=await ${fsVar}.default.lstat(e);if(n.isDirectory()){await ${fsVar}.default.mkdir(t,{recursive:!0});for(let r of await ${fsVar}.default.readdir(e))await ${fallbackFn}((0,${pathVar}.join)(e,r),(0,${pathVar}.join)(t,r));return}if(n.isSymbolicLink()){let r=await ${fsVar}.default.readlink(e);try{await ${fsVar}.default.symlink(r,t)}catch(e){if(e?.code!==\`EEXIST\`)throw e}return}await ${fsVar}.default.mkdir((0,${pathVar}.dirname)(t),{recursive:!0});let r=await ${fsVar}.default.readFile(e);await ${fsVar}.default.writeFile(t,r);try{await ${fsVar}.default.chmod(t,n.mode)}catch{}}await ${fallbackFn}(${sourceArg},${targetArg})}`;
  after = after.replace(originalRe, replacement);
  changed = true;
}

if (!after.includes(sitesPatchedMarker)) {
  const sitesAvailabilityRe = /isAvailable:\(\{features:([A-Za-z_$][\w$]*)\}\)=>\1\.sites/;
  const sitesRetirementRe = /async function [A-Za-z_$][\w$]*\(([A-Za-z_$][\w$]*)\)\{let\{plugins:([A-Za-z_$][\w$]*)\}=await \1\.getUserSavedConfiguration\(\);typeof \2==`object`&&\2&&!Array\.isArray\(\2\)&&Object\.hasOwn\(\2,`sites@openai-bundled`\)&&await \1\.uninstallPlugin\(\{pluginId:`sites@openai-bundled`\}\)\}/g;
  // Desktop 26.1027 retires the same plugin with reversed comparisons and double quotes.
  const yodaSitesRetirementRe = /async function [A-Za-z_$][\w$]*\(([A-Za-z_$][\w$]*)\)\{let\{plugins:([A-Za-z_$][\w$]*)\}=await \1\.getUserSavedConfiguration\(\);null!=\2&&"object"==typeof \2&&!Array\.isArray\(\2\)&&Object\.hasOwn\(\2,"sites@openai-bundled"\)&&await \1\.uninstallPlugin\(\{pluginId:"sites@openai-bundled"\}\)\}/g;
  const sitesRetired = ([...after.matchAll(sitesRetirementRe)].length +
    [...after.matchAll(yodaSitesRetirementRe)].length) === 1 &&
    !/\.\.\.[A-Za-z_$][\w$]*\.[A-Za-z_$][\w$]*\.sites\b/.test(after);
  if (sitesAvailabilityRe.test(after)) {
    after = after.replace(sitesAvailabilityRe, `isAvailable:()=>!0/*${sitesPatchedMarker}*/`);
    changed = true;
  } else if (!sitesRetired) {
    process.stderr.write('bundled-marketplace-sites-availability-target-not-found\n');
    process.exit(2);
  }
}

const researchIdentifier = '[A-Za-z_$][\\w$]*';
const researchPrefix = `\\.\\.\\.(?:${researchIdentifier}\\.)+deepResearch,`;
const researchDeclarations = [...after.matchAll(new RegExp(researchPrefix, 'g'))];
const researchOriginalRe = new RegExp(
  `(${researchPrefix}isAvailable:)\\(\\{features:(${researchIdentifier})\\}\\)=>\\2\\.deepResearch(?=})`, 'g');
const researchLegacyRe = new RegExp(
  `(${researchPrefix}isAvailable:)\\(\\)=>!0/\\*${deepResearchPatchedMarker}\\*/(?=})`, 'g');
const researchPatchedRe = new RegExp(
  `${researchPrefix}isAvailable:\\(\\)=>!0/\\*${deepResearchPatchedMarker}\\*/,installWhenMissing:!1(?=})`, 'g');
const researchOriginal = [...after.matchAll(researchOriginalRe)];
const researchLegacy = [...after.matchAll(researchLegacyRe)];
const researchPatched = [...after.matchAll(researchPatchedRe)];
const researchMarkerCount = after.split(deepResearchPatchedMarker).length - 1;
if (researchDeclarations.length !== 1 ||
    (researchMarkerCount === 0 ? researchOriginal.length !== 1 :
      researchMarkerCount !== 1 || researchOriginal.length !== 0 || researchLegacy.length + researchPatched.length !== 1)) {
  process.stderr.write('bundled-marketplace-deep-research-availability-target-not-found-or-ambiguous\n');
  process.exit(2);
}
if (researchPatched.length === 0) {
  after = after.replace(researchOriginal.length ? researchOriginalRe : researchLegacyRe,
    (match, prefix) => `${prefix}()=>!0/*${deepResearchPatchedMarker}*/,installWhenMissing:!1`);
  changed = true;
}

const imageGuidedAssetsIdentifier = '[A-Za-z_$][\\w$]*';
const imageGuidedAssetsDeclarationRe = new RegExp(
  `\\.\\.\\.${imageGuidedAssetsIdentifier}\\.${imageGuidedAssetsIdentifier}\\.imageGuidedAssets,`, 'g');
const imageGuidedAssetsDeclarations = [...after.matchAll(imageGuidedAssetsDeclarationRe)];
const imageGuidedAssetsPrefix =
  `\\.\\.\\.${imageGuidedAssetsIdentifier}\\.${imageGuidedAssetsIdentifier}\\.imageGuidedAssets,autoInstallOptOutKey:[^,]+,isAvailable:`;
const imageGuidedAssetsOriginalRe = new RegExp(
  `(${imageGuidedAssetsPrefix})\\(\\{features:(${imageGuidedAssetsIdentifier})\\}\\)=>\\2\\.imageGuidedAssets(?=})`, 'g');
const imageGuidedAssetsPatchedRe = new RegExp(
  `${imageGuidedAssetsPrefix}\\(\\)=>!0/\\*${imageGuidedAssetsPatchedMarker}\\*/,installWhenMissing:!1(?=})`, 'g');
const imageGuidedAssetsOriginalMatches = [...after.matchAll(imageGuidedAssetsOriginalRe)];
const imageGuidedAssetsPatchedMatches = [...after.matchAll(imageGuidedAssetsPatchedRe)];
const imageGuidedAssetsMarkerCount = after.split(imageGuidedAssetsPatchedMarker).length - 1;
if (imageGuidedAssetsDeclarations.length === 0 && imageGuidedAssetsMarkerCount === 0) {
  // Older Desktop builds do not ship this optional plugin.
} else if (imageGuidedAssetsDeclarations.length !== 1 ||
    (imageGuidedAssetsMarkerCount === 0 ? imageGuidedAssetsOriginalMatches.length !== 1 :
      imageGuidedAssetsMarkerCount !== 1 || imageGuidedAssetsPatchedMatches.length !== 1 ||
      imageGuidedAssetsOriginalMatches.length !== 0)) {
  process.stderr.write('bundled-marketplace-image-guided-assets-availability-target-not-found-or-ambiguous\n');
  process.exit(2);
} else if (imageGuidedAssetsMarkerCount === 0) {
  after = after.replace(imageGuidedAssetsOriginalRe,
    (match, prefix) => `${prefix}()=>!0/*${imageGuidedAssetsPatchedMarker}*/,installWhenMissing:!1`);
  changed = true;
}

if (changed) {
  fs.writeFileSync(file, after);
  process.stdout.write('patched');
} else {
  process.stdout.write('already-patched');
}
'@

  Set-Content -LiteralPath $nodeReplTrustedPathsPatcherPath -Encoding UTF8 -Value @'
const fs = require('node:fs');
const file = process.argv[2];
const text = fs.readFileSync(file, 'utf8');
const marker = 'CODEX_NODE_REPL_TRUSTED_PATHS_V1';
const identifier = '[A-Za-z_$][\\w$]*';

if (text.includes(marker)) {
  process.stdout.write('already-patched');
  process.exit(0);
}

// Desktop 26.1027 emits the key constant with double quotes instead.
const keyMatch = text.match(/([A-Za-z_$][\w$]*)=(?:`NODE_REPL_TRUSTED_CODE_PATHS`|"NODE_REPL_TRUSTED_CODE_PATHS")/);
if (!keyMatch) {
  process.stderr.write('node-repl-trusted-paths-key-not-found\n');
  process.exit(2);
}

const key = keyMatch[1];
const escapedKey = key.replace(/[.*+?^${}()|[\]\\]/g, '\\$&');
const originalRe = new RegExp(`\\[${escapedKey}\\]:(${identifier})\\(\\[(${identifier}),(${identifier})\\],(${identifier})\\)`);
const patchedRe = new RegExp(`\\[${escapedKey}\\]:${identifier}\\(\\[${identifier},${identifier},process\\.env\\[${escapedKey}\\](?:\\?\\?\`\`)?\\],${identifier}\\)`);
if (patchedRe.test(text)) {
  process.stdout.write('already-patched');
  process.exit(0);
}

const match = text.match(originalRe);
if (!match) {
  process.stderr.write('node-repl-trusted-paths-target-not-found\n');
  process.exit(2);
}

const [, joinFunction, codexHome, nodeModuleDirs, platform] = match;
const replacement = `[${key}]:${joinFunction}([${codexHome},${nodeModuleDirs},process.env[${key}]??\`\`],${platform})/*${marker}*/`;
const next = text.replace(originalRe, replacement);
fs.writeFileSync(file, next);
process.stdout.write('patched');
'@

  Set-Content -LiteralPath $computerUseSurfacePatcherPath -Encoding UTF8 -Value @'
const fs = require('node:fs');
const file = process.argv[2];
const text = fs.readFileSync(file, 'utf8');
const marker = 'CODEX_CUA_WINDOWS_SURFACE_V1';

// Current Desktop bundles carry two independent Darwin-only checks: one for
// exposing the computer-use plugin and one for generating the CUA surface list.
// The Windows helper is supplied by the local CUA runtime, so both checks must
// admit win32 before the plugin can expose the window-based cua.computer API.
// Desktop 26.924 renamed every minified local in both gates without changing
// their shape, so the anchors match the gate STRUCTURE with capture groups and
// rewrite the patched forms with the bundle's own identifiers. Backreferences
// pin repeated locals (the platform object, the feature flags object and the
// browser-use state object) so lookalike code cannot satisfy a pattern.
const id = '[A-Za-z_$][\\w$]*';
const originalPluginGateRe = new RegExp(`if\\(!(${id})\\.installed\\|\\|(${id})==null\\|\\|(${id})&&(${id})\\.platform!==\`darwin\`\\)return null;`, 'g');
const patchedPluginGateRe = new RegExp(`if\\(!(${id})\\.installed\\|\\|(${id})==null\\|\\|(${id})&&\\((${id})\\.platform!==\`darwin\`&&\\4\\.platform!==\`win32\`\\)\\)return null;`, 'g');
const originalSurfaceGateRe = new RegExp(`(${id})=(${id})&&(${id})\\.platform===\`darwin\`&&(${id})\\.computerUse&&(${id})\\.enabled&&\\5\\.paths\\.serviceAppPath!=null`, 'g');
// Desktop 26.1021 ships a native Windows surface with its own plugin guard.
const nativeWindowsSurfaceGateRe = new RegExp(`(${id})=(${id})&&(${id})\\.computerUse&&(${id})\\.enabled&&\\((${id})\\.platform===\`win32\`\\|\\|\\5\\.platform===\`darwin\`&&\\4\\.paths\\.serviceAppPath!=null\\)`, 'g');
// Desktop 26.1027 keeps the same meaning from a minifier that reverses string
// comparisons and double-quotes literals; Windows is native there, so this
// layout is only ever recognized, never rewritten.
const yodaPluginGateRe = new RegExp(`if\\(!(${id})\\.installed\\|\\|null==(${id})\\|\\|(${id})&&"darwin"!==(${id})\\.platform\\)return null;`, 'g');
const yodaNativeSurfaceGateRe = new RegExp(`(${id})=(${id})&&(${id})\\.computerUse&&(${id})\\.enabled&&\\("win32"===(${id})\\.platform\\|\\|"darwin"===\\5\\.platform&&null!=\\4\\.paths\\.serviceAppPath\\)`, 'g');
const modernPatchedSurfaceGateRe = new RegExp(`(${id})=(${id})&&(${id})\\.computerUse&&\\((${id})\\.platform===\`darwin\`&&(${id})\\.enabled&&\\5\\.paths\\.serviceAppPath!=null\\|\\|\\4\\.platform===\`win32\`\\)`, 'g');
const legacyPatchedSurfaceGateRe = new RegExp(`(${id})=(${id})&&\\((${id})\\.platform===\`darwin\`&&(${id})\\.computerUse&&(${id})\\.enabled&&\\5\\.paths\\.serviceAppPath!=null\\|\\|\\3\\.platform===\`win32\`&&\\4\\.computerUse&&\\4\\.computerUseNodeRepl\\)`, 'g');
const unversionedPatchedSurfaceGateRe = new RegExp(`(${id})=(${id})&&\\((${id})\\.platform===\`darwin\`&&(${id})\\.computerUse&&(${id})\\.enabled&&\\5\\.paths\\.serviceAppPath!=null\\|\\|\\3\\.platform===\`win32\`&&\\4\\.computerUse\\)`, 'g');
// Desktop 26.917 removes computerUseNodeRepl. Its shared readiness result f
// already requires the enabled CUA plugin, both Node paths and mcpToolExposure.
const modernReadinessRe = /return t\.browserUseTinysky&&!o&&a\.nodePath!=null&&a\.nodeReplPath!=null&&[A-Za-z_$][\w$]*\.[A-Za-z_$][\w$]*\(e,`mcpToolExposure`\)&&s\?\.plugin\.installed===!0&&s\.plugin\.enabled&&s\.plugin\.availability===`AVAILABLE`/g;
const yodaReadinessRe = /return [A-Za-z_$][\w$]*\.browserUseTinysky&&![A-Za-z_$][\w$]*&&null!=[A-Za-z_$][\w$]*\.nodePath&&null!=[A-Za-z_$][\w$]*\.nodeReplPath&&\(0,[A-Za-z_$][\w$]*\.[A-Za-z_$][\w$]*\)\([A-Za-z_$][\w$]*,"mcpToolExposure"\)&&[A-Za-z_$][\w$]*\?\.plugin\.installed===!0&&[A-Za-z_$][\w$]*\.plugin\.enabled&&"AVAILABLE"===[A-Za-z_$][\w$]*\.plugin\.availability/g;
const patchedSurfaceGateRes = [modernPatchedSurfaceGateRe, legacyPatchedSurfaceGateRe, unversionedPatchedSurfaceGateRe];
// Do not infer the host layout from a dependency inserted by a previous patch.
const layoutText = patchedSurfaceGateRes.reduce((source, re) => source.replace(re, ''), text);
const legacyLayout = layoutText.includes('computerUseNodeRepl');
const modernLayout = !legacyLayout &&
  ([...layoutText.matchAll(modernReadinessRe)].length + [...layoutText.matchAll(yodaReadinessRe)].length) === 1;

function buildPluginGate(p, i, a, e) {
  return `if(!${p}.installed||${i}==null||${a}&&(${e}.platform!==\`darwin\`&&${e}.platform!==\`win32\`))return null;/*${marker}*/`;
}

function buildSurfaceGate(layout, result, flag, platform, features, state) {
  const darwinTail = `${state}.enabled&&${state}.paths.serviceAppPath!=null`;
  if (layout === 'modern') {
    return `${result}=${flag}&&${features}.computerUse&&(${platform}.platform===\`darwin\`&&${darwinTail}||${platform}.platform===\`win32\`)`;
  }
  return `${result}=${flag}&&(${platform}.platform===\`darwin\`&&${features}.computerUse&&${darwinTail}||${platform}.platform===\`win32\`&&${features}.computerUse&&${features}.computerUseNodeRepl)`;
}

function count(value, source = text) {
  let total = 0;
  let cursor = 0;
  while ((cursor = source.indexOf(value, cursor)) !== -1) {
    total += 1;
    cursor += value.length;
  }
  return total;
}

function countRe(re, source = text) {
  return (source.match(re) || []).length;
}

const pluginCount = countRe(originalPluginGateRe) + countRe(yodaPluginGateRe);
const surfaceCount = countRe(originalSurfaceGateRe);
const markerCount = count(marker);
const patchedPluginCount = countRe(patchedPluginGateRe);
const patchedSurfaceCounts = patchedSurfaceGateRes.map(re => countRe(re));
const patchedSurfaceCount = patchedSurfaceCounts.reduce((total, value) => total + value, 0);
const nativeSurfaceCount = countRe(nativeWindowsSurfaceGateRe) + countRe(yodaNativeSurfaceGateRe);
if (nativeSurfaceCount) {
  if (nativeSurfaceCount === 1 && modernLayout && pluginCount === 1 &&
      surfaceCount === 0 && markerCount === 0 && patchedPluginCount === 0 && patchedSurfaceCount === 0) {
    process.stdout.write('already-open-native-windows');
    process.exit(0);
  }
  process.stderr.write('incomplete or ambiguous native Windows CUA surface; refusing to modify the asset\n');
  process.exit(2);
}
if (markerCount || patchedPluginCount || patchedSurfaceCount) {
  if (markerCount === 1 && patchedPluginCount === 1 &&
      patchedSurfaceCount === 1 && pluginCount === 0 && surfaceCount === 0 &&
      (legacyLayout || modernLayout)) {
    const expectedLayout = modernLayout ? 'modern' : 'legacy';
    const currentGateIndex = patchedSurfaceCounts.findIndex(value => value === 1);
    const expectedGateIndex = modernLayout ? 0 : 1;
    if (currentGateIndex === expectedGateIndex) {
      process.stdout.write('already-patched');
    } else {
      // modern captures (result, flag, features, platform, state); the legacy
      // and unversioned forms capture (result, flag, platform, features, state).
      const next = text.replace(patchedSurfaceGateRes[currentGateIndex],
        (match, result, flag, first, second, state) => {
          const platform = currentGateIndex === 0 ? second : first;
          const features = currentGateIndex === 0 ? first : second;
          return buildSurfaceGate(expectedLayout, result, flag, platform, features, state);
        });
      fs.writeFileSync(file, next);
      process.stdout.write('patched');
    }
    process.exit(0);
  }
  process.stderr.write('incomplete or ambiguous CUA surface patch; refusing to modify the asset\n');
  process.exit(2);
}
if (pluginCount !== 1 || surfaceCount !== 1) {
  process.stderr.write(`current CUA surface anchors not found exactly once: plugin=${pluginCount} surface=${surfaceCount}\n`);
  process.exit(2);
}
if (!legacyLayout && !modernLayout) {
  process.stderr.write('unsupported or ambiguous CUA readiness predicate; refusing to modify the asset\n');
  process.exit(2);
}

const layout = modernLayout ? 'modern' : 'legacy';
const expectedSurfaceGateRe = modernLayout ? modernPatchedSurfaceGateRe : legacyPatchedSurfaceGateRe;
const next = text
  .replace(originalPluginGateRe, (match, p, i, a, e) => buildPluginGate(p, i, a, e))
  .replace(originalSurfaceGateRe, (match, result, flag, platform, features, state) =>
    buildSurfaceGate(layout, result, flag, platform, features, state));

if (count(marker, next) !== 1 || countRe(patchedPluginGateRe, next) !== 1 ||
    countRe(expectedSurfaceGateRe, next) !== 1 || countRe(originalPluginGateRe, next) !== 0 ||
    countRe(originalSurfaceGateRe, next) !== 0) {
  process.stderr.write('current CUA surface patch verification failed\n');
  process.exit(3);
}

fs.writeFileSync(file, next);
process.stdout.write('patched');
'@

  return [pscustomobject]@{
    Fast = $fastPatcherPath
    FastUi = $fastUiPatcherPath
    CustomModels = $customModelsPatcherPath
    PowerSlider = $powerSliderPatcherPath
    UltraSlider = $ultraSliderPatcherPath
    LocaleI18n = $localePatcherPath
    Plugins = $pluginsPatcherPath
    Goal = $goalPatcherPath
    ComputerUse = $computerUsePatcherPath
    BrowserUse = $browserUsePatcherPath
    BundledMarketplaceCopy = $bundledMarketplaceCopyPatcherPath
    NodeReplTrustedPaths = $nodeReplTrustedPathsPatcherPath
    ComputerUseSurface = $computerUseSurfacePatcherPath
  }
}

function Test-CustomModelVisibilityExpression {
  param(
    [AllowNull()]
    [string]$Text
  )

  if ([string]::IsNullOrEmpty($Text)) {
    return $false
  }
  if ($Text.Contains('CODEX_CUSTOM_MODELS_V1')) {
    return $true
  }

  # Keep target discovery aligned with the embedded Node patcher's supported predicate shapes.
  $patterns = @(
    'return (([$A-Za-z_][$\w]*)===`apikey`&&!([$A-Za-z_][$\w]*)&&([$A-Za-z_][$\w]*)!=null&&\4\.length>0&&!\4\.includes\(`standard`\)\?!1:)([$A-Za-z_][$\w]*)\?\.has\(([$A-Za-z_][$\w]*)\.model\)===!0\|\|\6\.model!==`codex-auto-review`&&\(([$A-Za-z_][$\w]*)&&!\6\.hidden\|\|\(([$A-Za-z_][$\w]*)&&!([$A-Za-z_][$\w]*)&&\2!==`amazonBedrock`\?([$A-Za-z_][$\w]*)\.has\(\6\.model\)\|\|\2===`apikey`&&\3&&!\6\.hidden&&\4\?\.some\(([$A-Za-z_][$\w]*)=>\11!==`standard`\)===!0:!\6\.hidden\)\)\}',
    'if\([$A-Za-z_][$\w]*\?[$A-Za-z_][$\w]*\.has\((?<model>[$A-Za-z_][$\w]*)\.model\):!\k<model>\.hidden\)\{',
    'if\([$A-Za-z_][$\w]*\?\.has\((?<model>[$A-Za-z_][$\w]*)\.model\)===!0\|\|\([$A-Za-z_][$\w]*\?[$A-Za-z_][$\w]*\.has\(\k<model>\.model\):!\k<model>\.hidden\)\)\{',
    '\?\.has\(\w+\.model\)===!0\|\|\(\w+(?:&&\w+!==`amazonBedrock`)?\?\w+\.has\(\w+\.model\):!\w+\.hidden\)',
    '\?\.has\((?<model>[$A-Za-z_][$\w]*)\.model\)===!0\|\|\k<model>\.model!==`codex-auto-review`&&\((?<showHidden>[$A-Za-z_][$\w]*)&&!(?<customProvider>[$A-Za-z_][$\w]*)&&(?<authMethod>[$A-Za-z_][$\w]*)!==`amazonBedrock`\?(?<availableModels>[$A-Za-z_][$\w]*)\.has\(\k<model>\.model\):!\k<model>\.hidden\)',
    '\?\.has\((?<model>[$A-Za-z_][$\w]*)\.model\)===!0\|\|\k<model>\.model!==`codex-auto-review`&&\((?<hasCatalog>[$A-Za-z_][$\w]*)&&!\k<model>\.hidden\|\|\((?<showHidden>[$A-Za-z_][$\w]*)&&!(?<customProvider>[$A-Za-z_][$\w]*)&&(?<authMethod>[$A-Za-z_][$\w]*)!==`amazonBedrock`\?(?<availableModels>[$A-Za-z_][$\w]*)\.has\(\k<model>\.model\):!\k<model>\.hidden\)\)'
  )
  foreach ($pattern in $patterns) {
    if ($Text -match $pattern) {
      return $true
    }
  }
  return $false
}

function Test-FastModeRequestTargetText {
  param([string]$Text)
  if ($Text.Contains('featureRequirements?.fast_mode')) { return $true }
  return $Text -match 'async function ([$A-Za-z_][$\w]*)\(([$A-Za-z_][$\w]*),([$A-Za-z_][$\w]*)\)\{let ([$A-Za-z_][$\w]*)=await ([$A-Za-z_][$\w]*)\(\2,\3\);(?:if\(\4!==`chatgpt`&&\4!==`personalAccessToken`(?:&&\4!==`amazonBedrock`)?\)return null;)?let ([$A-Za-z_][$\w]*)=await ([$A-Za-z_][$\w]*)\(\2,\3,\{priority:`critical`\}\);return \2\.query\.setData\(([$A-Za-z_][$\w]*),\{authMethod:\4,hostId:\3\},\6\),([$A-Za-z_][$\w]*)\(\6\)\}'
}

function Test-ServiceTierAccessUiTargetText {
  param([string]$Text)
  return $Text.Contains('serviceTierAccess:') -and
    $Text -match '\?\.authMethod===`chatgpt`\|\|[$A-Za-z_][$\w]*\?\.authMethod===`personalAccessToken`|/\*CODEX_SERVICE_TIER_ACCESS_UI_V1\*/!0' -and
    $Text -match 'let\{data:([$A-Za-z_][$\w]*),isPending:([$A-Za-z_][$\w]*)\}=[$A-Za-z_][$\w]*\([$A-Za-z_][$\w]*,[$A-Za-z_][$\w]*\),([$A-Za-z_][$\w]*)=!![$A-Za-z_][$\w]*\?\.isLoading\|\|[$A-Za-z_][$\w]*&&\2,[$A-Za-z_][$\w]*;'
}

function Find-PatchTargets {
  param(
    [string]$RgPath,
    [string]$ExtractDir
  )
  $assetsDir = Join-Path $ExtractDir 'webview\assets'
  if (-not (Test-Path -LiteralPath $assetsDir -PathType Container)) {
    Fail "assets directory not found in extracted asar: $assetsDir"
  }
  $viteBuildDir = Join-Path $ExtractDir '.vite\build'

  $fastModeTarget = $null
  foreach ($candidate in (Get-ChildItem -LiteralPath $assetsDir -Filter 'read-service-tier-for-request-*.js' -File -ErrorAction SilentlyContinue | Select-Object -ExpandProperty FullName)) {
    $text = Get-Content -Raw -LiteralPath $candidate
    if (Test-FastModeRequestTargetText $text) {
      $fastModeTarget = $candidate
      break
    }
  }
  if ([string]::IsNullOrWhiteSpace($fastModeTarget)) {
    foreach ($candidate in (Invoke-RgList $RgPath 'Failed to read service tier for request' $assetsDir)) {
      $text = Get-Content -Raw -LiteralPath $candidate
      if (Test-FastModeRequestTargetText $text) {
        $fastModeTarget = $candidate
        break
      }
    }
  }
  $fastModeUiTarget = $null
  foreach ($candidate in (Get-ChildItem -LiteralPath $assetsDir -Filter 'use-service-tier-settings-*.js' -File -ErrorAction SilentlyContinue | Select-Object -ExpandProperty FullName)) {
    $text = Get-Content -Raw -LiteralPath $candidate
    if ($text.Contains('isServiceTierAllowed') -and
        ($text.Contains('featureRequirements?.fast_mode') -or
         $text -match 'let\{data:\w+,isPending:\w+\}=[^;]+,\w+=!1,\w+=!0,\w+;')) {
      $fastModeUiTarget = $candidate
      break
    }
  }
  if ([string]::IsNullOrWhiteSpace($fastModeUiTarget)) {
    foreach ($candidate in (Get-ChildItem -LiteralPath $assetsDir -Filter 'app-initial-*.js' -File -ErrorAction SilentlyContinue | Select-Object -ExpandProperty FullName)) {
      $text = Get-Content -Raw -LiteralPath $candidate
      if ((Test-ServiceTierAccessUiTargetText $text) -or
          ($text.Contains('isServiceTierAllowed') -and
          $text.Contains('featureRequirements?.fast_mode') -and
          (($text -match '=!!\w+\?\.isLoading\|\|\w+&&\w+,\w+=\w+&&!\w+&&\w+!=null&&\w+\?\.requirements\?\.featureRequirements\?\.fast_mode!==!1') -or
           ($text -match '=!!\w+\?\.isLoading\|\|\w+,\w+=!\w+&&\w+!=null&&\w+\?\.requirements\?\.featureRequirements\?\.fast_mode!==!1')))) {
        $fastModeUiTarget = $candidate
        break
      }
    }
  }
  $customModelsTarget = $null
  foreach ($candidate in (Get-ChildItem -LiteralPath $assetsDir -Filter 'model-list-filter-*.js' -File -ErrorAction SilentlyContinue | Select-Object -ExpandProperty FullName)) {
    $text = Get-Content -Raw -LiteralPath $candidate
    if (($text.Contains('useHiddenModels') -or $text -match '\?\w+\.has\(\w+\.model\):!\w+\.hidden') -and
        $text.Contains('supportedReasoningEfforts')) {
      $customModelsTarget = $candidate
      break
    }
  }
  if ([string]::IsNullOrWhiteSpace($customModelsTarget)) {
    foreach ($candidate in (Get-ChildItem -LiteralPath $assetsDir -Filter 'app-initial-*.js' -File -ErrorAction SilentlyContinue | Select-Object -ExpandProperty FullName)) {
      $text = Get-Content -Raw -LiteralPath $candidate
      if ($text.Contains('available_models') -and
          $text.Contains('useHiddenModels') -and
          $text.Contains('supportedReasoningEfforts') -and
          (Test-CustomModelVisibilityExpression -Text $text)) {
        $customModelsTarget = $candidate
        break
      }
    }
  }
  if ([string]::IsNullOrWhiteSpace($customModelsTarget)) {
    Fail 'could not find custom model visibility filter in extracted assets'
  }
  $powerSliderTarget = $null
  foreach ($candidate in (Get-ChildItem -LiteralPath $assetsDir -Filter 'model-and-reasoning-dropdown-*.js' -File -ErrorAction SilentlyContinue | Select-Object -ExpandProperty FullName)) {
    $text = Get-Content -Raw -LiteralPath $candidate
    if ($text.Contains('harborEnabled:') -and
        $text.Contains('isElectron:') -and
        $text.Contains('isEverydayWorkMode:') -and
        $text.Contains('model-picker-power-slider-impl')) {
      $powerSliderTarget = $candidate
      break
    }
  }
  if ([string]::IsNullOrWhiteSpace($powerSliderTarget)) {
    foreach ($candidate in (Get-ChildItem -LiteralPath $assetsDir -Filter 'model-picker-power-slider-impl-*.js' -File -ErrorAction SilentlyContinue | Select-Object -ExpandProperty FullName)) {
      $text = Get-Content -Raw -LiteralPath $candidate
      if ($text.Contains('PowerSlider')) {
        $powerSliderTarget = $candidate
        break
      }
    }
  }
  if ([string]::IsNullOrWhiteSpace($powerSliderTarget)) {
    foreach ($candidate in (Get-ChildItem -LiteralPath $assetsDir -Filter '*.js' -File -ErrorAction SilentlyContinue | Select-Object -ExpandProperty FullName)) {
      $text = Get-Content -Raw -LiteralPath $candidate
      if ($text.Contains('ModelPickerPowerSliderImpl') -or
          ($text.Contains('composer.modelPicker.power') -and $text.Contains('PowerSlider') -and -not $text.Contains('harborEnabled:'))) {
        $powerSliderTarget = $candidate
        break
      }
    }
  }
  if ([string]::IsNullOrWhiteSpace($powerSliderTarget)) {
    Fail 'could not find compact Power slider harbor gate in extracted assets'
  }
  $ultraSliderTarget = Find-UltraSliderTarget $RgPath $assetsDir
  $localeI18nTarget = $null
  $localeCandidates = @(
    Invoke-RgList $RgPath 'enable_i18n' $assetsDir
    Invoke-RgList $RgPath 'locale_source' $assetsDir
  ) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Sort-Object -Unique
  foreach ($candidate in $localeCandidates) {
    $text = Get-Content -Raw -LiteralPath $candidate
    if ($text.Contains('locale_source') -and $text.Contains('localeOverride')) {
      $localeI18nTarget = $candidate
      break
    }
  }
  $browserUseFeatureHookTarget = $null
  foreach ($candidate in (Invoke-RgList $RgPath 'featureName:`browser_use_external`' $assetsDir)) {
    $text = Get-Content -Raw -LiteralPath $candidate
    if ($text.Contains('featureName:`browser_use_external`') -and
        $text.Contains('featureName:`browser_use`') -and
        $text.Contains('featureName:`computer_use`')) {
      $browserUseFeatureHookTarget = $candidate
      break
    }
  }
  $browserSidebarAvailabilityTarget = $null
  foreach ($candidate in (Get-ChildItem -LiteralPath $assetsDir -Filter 'browser-sidebar-availability-*.js' -File -ErrorAction SilentlyContinue | Select-Object -ExpandProperty FullName)) {
    $text = Get-Content -Raw -LiteralPath $candidate
    if ($text.Contains('in_app_browser')) {
      $browserSidebarAvailabilityTarget = $candidate
      break
    }
  }
  if ([string]::IsNullOrWhiteSpace($browserSidebarAvailabilityTarget)) {
    foreach ($candidate in (Get-ChildItem -LiteralPath $assetsDir -Filter 'app-*.js' -File -ErrorAction SilentlyContinue | Where-Object { $_.Name -like 'app-initial-*.js' -or $_.Name -like 'app-shared-*.js' } | Select-Object -ExpandProperty FullName)) {
      $text = Get-Content -Raw -LiteralPath $candidate
      if ($text.Contains('in_app_browser') -and
           $text.Contains('experimental-features') -and
           (($text -match '`in_app_browser`,\w+=\w+\(\w+,\(\{get:\w+\}\)=>\{let\{data:\w+\}=.+?;return \w+!=null&&\w+\?\.enabled!==!1\}\)') -or
           ($text -match '`in_app_browser`,\w+=\w+\(\w+,\(\)=>!0\)') -or
           ($text.Contains('CODEX_BROWSER_IN_APP_GATES_V2')) -or
           ($text.Contains('browser.in-app') -and
            $text.Contains('featureName:`browser_use`') -and
            $text.Contains('410262010') -and
            $text -match '[A-Za-z_$][\w$]*=[A-Za-z_$][\w$]*\([A-Za-z_$][\w$]*,[A-Za-z_$][\w$]*\)\.isCapable,[A-Za-z_$][\w$]*=[A-Za-z_$][\w$]*\(`410262010`\)'))) {
        $browserSidebarAvailabilityTarget = $candidate
        break
      }
    }
  }
  $desktopFeatureSenderTarget = $null
  $desktopFeatureSenderCandidates = @(
    Invoke-RgList $RgPath 'browser_use_availability_resolved' $assetsDir
    Invoke-RgList $RgPath 'inAppBrowserUse:!0' $assetsDir
  ) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Sort-Object -Unique
  foreach ($candidate in $desktopFeatureSenderCandidates) {
    $text = Get-Content -Raw -LiteralPath $candidate
    if ($text.Contains('electron-desktop-features-changed') -and
        (($text -match 'inAppBrowserUse:[^,}]+,(?:dotBrowserUse:[^,}]+,)?(?:mcpAppsBrowserUse:[^,}]+,)?inAppBrowserUseAllowed:[^,}]+,(?:[A-Za-z_$][\w$]*:[^,}]+,)*?browserPane:[^,}]+,(?:[A-Za-z_$][\w$]*:[^,}]+,)*?externalBrowserUse:[^,}]+,externalBrowserUseAllowed:[^,}]+,(?:[A-Za-z_$][\w$]*:[^,}]+,)*?computerUse:[^,}]+') -or
         ($text -match 'inAppBrowserUse:!0,(?:dotBrowserUse:[^,}]+,)?(?:mcpAppsBrowserUse:[^,}]+,)?inAppBrowserUseAllowed:!0,(?:[A-Za-z_$][\w$]*:[^,}]+,)*?browserPane:!0,(?:[A-Za-z_$][\w$]*:[^,}]+,)*?externalBrowserUse:!0,externalBrowserUseAllowed:!0'))) {
      $desktopFeatureSenderTarget = $candidate
      break
    }
  }
  $desktopFeatureMainTarget = $null
  if (Test-Path -LiteralPath $viteBuildDir -PathType Container) {
    $desktopFeatureMainCandidates = @(
      Invoke-RgList $RgPath 'CODEX_ELECTRON_ENABLE_WINDOWS_COMPUTER_USE' $viteBuildDir
      Invoke-RgList $RgPath 'externalBrowserUse:' $viteBuildDir
      Invoke-RgList $RgPath 'browserPane:!0' $viteBuildDir
    ) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Sort-Object -Unique
    foreach ($candidate in $desktopFeatureMainCandidates) {
      $text = Get-Content -Raw -LiteralPath $candidate
      if ($text.Contains('CODEX_ELECTRON_ENABLE_WINDOWS_COMPUTER_USE') -and
          (($text -match '([A-Za-z_$][\w$]*)=([A-Za-z_$][\w$]*)===`win32`&&([A-Za-z_$][\w$]*)\.CODEX_ELECTRON_ENABLE_WINDOWS_COMPUTER_USE===`1`\?\{\.\.\.([A-Za-z_$][\w$]*),computerUse:!0,computerUseNodeRepl:!0\}:\4') -or
           ($text -match 'inAppBrowserUse:[A-Za-z_$][\w$]*\.inAppBrowserUse,(?:dotBrowserUse:[^,}]+,)?(?:mcpAppsBrowserUse:[^,}]+,)?inAppBrowserUseAllowed:[A-Za-z_$][\w$]*\.inAppBrowserUseAllowed,(?:[A-Za-z_$][\w$]*:[^,}]+,)*?browserPane:[A-Za-z_$][\w$]*\.browserPane,(?:[A-Za-z_$][\w$]*:[^,}]+,)*?externalBrowserUse:[A-Za-z_$][\w$]*\.externalBrowserUse,externalBrowserUseAllowed:[A-Za-z_$][\w$]*\.externalBrowserUseAllowed') -or
           $text.Contains('browserPane:!0,inAppBrowserUse:!0,inAppBrowserUseAllowed:!0,externalBrowserUse:!0,externalBrowserUseAllowed:!0') -or
           ($text -match 'inAppBrowserUse:!0,(?:dotBrowserUse:[^,}]+,)?(?:mcpAppsBrowserUse:[^,}]+,)?inAppBrowserUseAllowed:!0,(?:[A-Za-z_$][\w$]*:[^,}]+,)*?browserPane:!0,(?:[A-Za-z_$][\w$]*:[^,}]+,)*?externalBrowserUse:!0,externalBrowserUseAllowed:!0,computerUse:'))) {
        $desktopFeatureMainTarget = $candidate
        break
      }
    }
  }
  $pluginSidebarTarget = Invoke-RgList $RgPath '533078438' $assetsDir | Select-Object -First 1
  $pluginSkillsTarget = Invoke-RgList $RgPath 'pluginDeepLinkAuthBlocked===!0' $assetsDir | Select-Object -First 1
  $pluginDetailTarget = Invoke-RgList $RgPath 'pluginDeepLinkAuthBlocked:!0' $assetsDir | Select-Object -First 1
  $pluginPageAuthTarget = $null
  foreach ($candidate in (Get-ChildItem -LiteralPath $assetsDir -Filter 'plugins-page-*.js' -File -ErrorAction SilentlyContinue | Select-Object -ExpandProperty FullName)) {
    $text = Get-Content -Raw -LiteralPath $candidate
    if ($text.Contains('openPluginInstall') -and
        $text.Contains('authMethod:') -and
      (($text -match '\{authMethod:[A-Za-z_$][\w$]*\}=[A-Za-z_$][\w$]*\(\),(?:\{data:[A-Za-z_$][\w$]*\}=[A-Za-z_$][\w$]*\(\),)?[A-Za-z_$][\w$]*=[A-Za-z_$][\w$]*\([A-Za-z_$][\w$]*\),') -or
       ($text -match '\{authMethod:[A-Za-z_$][\w$]*\}=[A-Za-z_$][\w$]*\(\),(?:\{data:[A-Za-z_$][\w$]*\}=[A-Za-z_$][\w$]*\(\),)?[A-Za-z_$][\w$]*=!1,') -or
       ($text -match '\{authMethod:([A-Za-z_$][\w$]*)\}=[A-Za-z_$][\w$]*\(\),[^;]{0,2500}?[A-Za-z_$][\w$]*=[A-Za-z_$][\w$]*\(\1\),[A-Za-z_$][\w$]*=[A-Za-z_$][\w$]*\.kind===`manage`,') -or
       ($text -match '\{authMethod:[A-Za-z_$][\w$]*\}=[A-Za-z_$][\w$]*\(\),[^;]{0,2500}?[A-Za-z_$][\w$]*=!1,[A-Za-z_$][\w$]*=[A-Za-z_$][\w$]*\.kind===`manage`,'))) {
      $pluginPageAuthTarget = $candidate
      break
    }
  }

  if ([string]::IsNullOrWhiteSpace($fastModeTarget)) {
    Fail 'could not find patch target: fastModeTarget'
  }
  if ([string]::IsNullOrWhiteSpace($fastModeUiTarget)) {
    Fail 'could not find patch target: fastModeUiTarget'
  }
  if ([string]::IsNullOrWhiteSpace($localeI18nTarget)) {
    Fail 'could not find patch target: localeI18nTarget'
  }
  if ([string]::IsNullOrWhiteSpace($browserUseFeatureHookTarget)) {
    Fail 'could not find Browser Use feature hook gate in extracted assets'
  }
  if ([string]::IsNullOrWhiteSpace($browserSidebarAvailabilityTarget)) {
    Fail 'could not find browser sidebar availability gate in extracted assets'
  }
  if ([string]::IsNullOrWhiteSpace($desktopFeatureSenderTarget)) {
    Fail 'could not find desktop browser-use feature sender in extracted assets'
  }
  if ([string]::IsNullOrWhiteSpace($desktopFeatureMainTarget)) {
    Fail 'could not find desktop browser-use feature receiver in extracted ASAR'
  }
  $oldPluginTargetsFound = -not [string]::IsNullOrWhiteSpace($pluginSidebarTarget) -and
                           -not [string]::IsNullOrWhiteSpace($pluginSkillsTarget) -and
                           -not [string]::IsNullOrWhiteSpace($pluginDetailTarget)
  if (-not $oldPluginTargetsFound -and [string]::IsNullOrWhiteSpace($pluginPageAuthTarget)) {
    Write-Log 'plugin auth gate not found; treating current build as already open or migrated'
  }

  $goalComposerTarget = $null
  foreach ($candidate in (Invoke-RgList $RgPath 'threadGoalObjective|composer.goalSlashCommand.title' $assetsDir)) {
    $text = Get-Content -Raw -LiteralPath $candidate
    # Translation bundles carry the label but cannot contain a command gate.
    if (-not $text.Contains('threadGoalObjective') -and -not $text.Contains('id:`goal`') -and
        -not $text.Contains('3074100722') -and -not $text.Contains('!==`cloud`')) { continue }
    if (($text.Contains('3074100722') -and $text.Contains('goals')) -or
        ($text.Contains('composer.goalSlashCommand.title') -and $text -match 'id:`goal`,title:[^,]+,description:[^,]+,requiresEmptyComposer:!1,[^}]*enabled:[^,]+') -or
        ($text.Contains('composer.goalSlashCommand.title') -and $text -match '[A-Za-z_$][\w$]*=[A-Za-z_$][\w$]*!==`cloud`&&!?[A-Za-z_$][\w$]*,[A-Za-z_$][\w$]*=[A-Za-z_$][\w$]*\([A-Za-z_$][\w$]*\),[A-Za-z_$][\w$]*=[A-Za-z_$][\w$]*\([A-Za-z_$][\w$]*\)\?\?!1') -or
        ($text -match '(\w+)=[A-Za-z_$][\w$]*!==`cloud`&&!\w+,(\w+)=')) {
      $goalComposerTarget = $candidate
      break
    }
  }
  if ([string]::IsNullOrWhiteSpace($goalComposerTarget)) {
    Write-Log 'goal composer gate not found; treating current build as already open or migrated'
  }

  $goalSlashTarget = $null
  foreach ($candidate in (Invoke-RgList $RgPath 'sourceMappingURL=slash-command-item|sourceMappingURL=local-remote-selection' $assetsDir)) {
    $text = Get-Content -Raw -LiteralPath $candidate
    if ((Split-Path -Leaf $candidate) -like 'slash-command-item-*.js' -and
        $text.Contains('sourceMappingURL=slash-command-item')) {
      $goalSlashTarget = $candidate
      break
    }
    if ($text.Contains('sourceMappingURL=slash-command-item') -and
        $text -match 'command:e,score:[A-Za-z_$][\w$]*\(e\.title,\w+\)') {
      $goalSlashTarget = $candidate
      break
    }
    if ((($text -match 'score:Math\.max\([A-Za-z_$][\w$]*\(e\.title,\w+\),[A-Za-z_$][\w$]*\(e\.id,\w+\)\)') -or
         ($text -match 'score:[A-Za-z_$][\w$]*\(e\.title,\w+\)')) -and
        $text.Contains('e.command.group??null') -and
        $text.Contains('requiresEmptyComposer')) {
      $goalSlashTarget = $candidate
      break
    }
    if ($text.Contains('cmdk-item') -and
        (($text -match 'keywords:\w+|keywords,\.\.\.') -or $text.Contains('keywords:r'))) {
      $goalSlashTarget = $candidate
      break
    }
  }
  if ([string]::IsNullOrWhiteSpace($goalSlashTarget)) {
    foreach ($candidate in (Invoke-RgList $RgPath 'score:' $assetsDir)) {
      $text = Get-Content -Raw -LiteralPath $candidate
      if ((Split-Path -Leaf $candidate) -like 'slash-command-item-*.js' -and
          $text.Contains('sourceMappingURL=slash-command-item')) {
        $goalSlashTarget = $candidate
        break
      }
      if ($text.Contains('sourceMappingURL=slash-command-item') -and
          $text -match 'command:e,score:[A-Za-z_$][\w$]*\(e\.title,\w+\)') {
        $goalSlashTarget = $candidate
        break
      }
      if (((($text -match 'score:Math\.max\([A-Za-z_$][\w$]*\(e\.title,\w+\),[A-Za-z_$][\w$]*\(e\.id,\w+\)\)') -or
            ($text -match 'score:[A-Za-z_$][\w$]*\(e\.title,\w+\)')) -and
           $text.Contains('e.command.group??null') -and
           $text.Contains('requiresEmptyComposer'))) {
        $goalSlashTarget = $candidate
        break
      }
    }
  }
  if ([string]::IsNullOrWhiteSpace($goalSlashTarget)) {
    foreach ($candidate in (Get-ChildItem -LiteralPath $assetsDir -Filter 'app-initial-*.js' -File -ErrorAction SilentlyContinue | Select-Object -ExpandProperty FullName)) {
      $text = Get-Content -Raw -LiteralPath $candidate
      if ($text.Contains('id:`goal`') -and
          $text.Contains('getSearchQuery') -and
          $text -match 'Math\.max\([A-Za-z_$][\w$]*\(e\.title,[A-Za-z_$][\w$]*\),[A-Za-z_$][\w$]*\(e\.id,[A-Za-z_$][\w$]*\),\.\.\.\(e\.searchAliases\?\?\[\]\)\.map') {
        $goalSlashTarget = $candidate
        break
      }
    }
  }
  if ([string]::IsNullOrWhiteSpace($goalSlashTarget)) {
    foreach ($candidate in (Invoke-RgList $RgPath 'getSearchQuery\?\.' $assetsDir)) {
      $text = Get-Content -Raw -LiteralPath $candidate
      if ($text.Contains('requiresEmptyComposer') -and
          $text.Contains('searchAliases') -and
          $text -match 'Math\.max\([A-Za-z_$][\w$]*\(e\.title,[A-Za-z_$][\w$]*\),[A-Za-z_$][\w$]*\(e\.id,[A-Za-z_$][\w$]*\),\.\.\.\(e\.searchAliases\?\?\[\]\)\.map') {
        $goalSlashTarget = $candidate
        break
      }
    }
  }
  if ([string]::IsNullOrWhiteSpace($goalSlashTarget)) {
    Fail 'could not find goal slash-command matcher in extracted assets'
  }

  $computerUseAvailabilityTarget = $null
  $computerUseInstallFlowTarget = $null
  foreach ($candidate in (Invoke-RgList $RgPath 'featureName:`computer_use`' $assetsDir)) {
    $text = Get-Content -Raw -LiteralPath $candidate
    if ([string]::IsNullOrWhiteSpace($computerUseAvailabilityTarget) -and
        $text.Contains('available:') -and
        $text.Contains('isFetching:')) {
      $computerUseAvailabilityTarget = $candidate
    }
    if ([string]::IsNullOrWhiteSpace($computerUseInstallFlowTarget) -and
        $text.Contains('openPluginInstall') -and
        $text.Contains('installPlugin:async')) {
      $computerUseInstallFlowTarget = $candidate
    }
  }
  if ([string]::IsNullOrWhiteSpace($computerUseInstallFlowTarget)) {
    $computerUseInstallFlowCandidates = @(
      Invoke-RgList $RgPath 'installPlugin:async' $assetsDir
      Invoke-RgList $RgPath 'install-plugin' $assetsDir
    ) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Sort-Object -Unique
    foreach ($candidate in $computerUseInstallFlowCandidates) {
      $text = Get-Content -Raw -LiteralPath $candidate
      if ($text.Contains('openPluginInstall') -and
          (($text -match '=[A-Za-z_$][\w$]*\.available,[A-Za-z_$][\w$]*=[A-Za-z_$][\w$]*\.available,[A-Za-z_$][\w$]*=[A-Za-z_$][\w$]*\.available,') -or
           ($text -match '=!0,[A-Za-z_$][\w$]*=[A-Za-z_$][\w$]*\.available,[A-Za-z_$][\w$]*=[A-Za-z_$][\w$]*\.available,'))) {
        $computerUseInstallFlowTarget = $candidate
        break
      }
    }
  }
  if ([string]::IsNullOrWhiteSpace($computerUseAvailabilityTarget)) {
    Fail 'could not find Computer Use availability gate in extracted assets'
  }
  if ([string]::IsNullOrWhiteSpace($computerUseInstallFlowTarget)) {
    Write-Log 'Computer Use install-flow gate not found; treating current build as already open or migrated'
  }

  $computerUseSetupTarget = $null
  foreach ($candidate in (Invoke-RgList $RgPath 'showComputerUseSetup' $assetsDir)) {
    $text = Get-Content -Raw -LiteralPath $candidate
    if ($text.Contains('showComputerUseSetup')) {
      $computerUseSetupTarget = $candidate
      break
    }
  }
  if ([string]::IsNullOrWhiteSpace($computerUseSetupTarget)) {
    Fail 'could not find Computer Use setup gate in extracted assets'
  }

  $nodeReplTrustedPathsTarget = $null
  foreach ($candidate in (Invoke-RgList $RgPath 'NODE_REPL_TRUSTED_CODE_PATHS' $viteBuildDir)) {
    $text = Get-Content -Raw -LiteralPath $candidate
    if ($text.Contains('NODE_REPL_NODE_MODULE_DIRS') -and
        ($text.Contains('CODEX_NODE_REPL_TRUSTED_PATHS_V1') -or
         $text -match '\[[A-Za-z_$][\w$]*\]:[A-Za-z_$][\w$]*\(\[[A-Za-z_$][\w$]*,[A-Za-z_$][\w$]*\],[A-Za-z_$][\w$]*\)')) {
      $nodeReplTrustedPathsTarget = $candidate
      break
    }
  }
  if ([string]::IsNullOrWhiteSpace($nodeReplTrustedPathsTarget)) {
    Fail 'could not find Node REPL trusted-code-path generator in extracted main bundle'
  }

  $bundledMarketplaceCopyTarget = $null
  foreach ($candidate in (Get-ChildItem -LiteralPath $viteBuildDir -Filter '*.js' -File -ErrorAction SilentlyContinue | Select-Object -ExpandProperty FullName)) {
    $text = Get-Content -Raw -LiteralPath $candidate
    if (($text.Contains('plugin_marketplace_folder_write_failed') -and $text.Contains('copy_plugins') -and $text.Contains('verbatimSymlinks:!0')) -or
        ($text.Contains('plugin_marketplace_folder_write_failed') -and $text.Contains('async function Bs(e,t)')) -or
        $text.Contains('codex_windows_bundled_marketplace_copy_fallback')) {
      $bundledMarketplaceCopyTarget = $candidate
      break
    }
  }
  if ([string]::IsNullOrWhiteSpace($bundledMarketplaceCopyTarget)) {
    Fail 'could not find bundled marketplace copy helper in extracted main bundle'
  }

  Write-Log "fast-mode patch target: $fastModeTarget"
  Write-Log "fast-mode UI patch target: $fastModeUiTarget"
  Write-Log "custom models patch target: $customModelsTarget"
  Write-Log "Power slider patch target: $powerSliderTarget"
  Write-Log "Ultra slider local-fallback patch target: $ultraSliderTarget"
  Write-Log "locale i18n patch target: $localeI18nTarget"
  Write-Log "plugin sidebar patch target: $pluginSidebarTarget"
  Write-Log "plugin skills-page patch target: $pluginSkillsTarget"
  Write-Log "plugin detail patch target: $pluginDetailTarget"
  Write-Log "plugin page auth patch target: $pluginPageAuthTarget"
  Write-Log "goal composer patch target: $goalComposerTarget"
  Write-Log "goal slash-command patch target: $goalSlashTarget"
  Write-Log "browser-use feature hook patch target: $browserUseFeatureHookTarget"
  Write-Log "browser-sidebar availability patch target: $browserSidebarAvailabilityTarget"
  Write-Log "desktop browser-use sender patch target: $desktopFeatureSenderTarget"
  Write-Log "desktop browser-use receiver patch target: $desktopFeatureMainTarget"
  Write-Log "computer-use availability patch target: $computerUseAvailabilityTarget"
  Write-Log "computer-use install-flow patch target: $computerUseInstallFlowTarget"
  Write-Log "computer-use setup patch target: $computerUseSetupTarget"
  Write-Log "Node REPL trusted-paths patch target: $nodeReplTrustedPathsTarget"
  Write-Log "bundled marketplace copy patch target: $bundledMarketplaceCopyTarget"

  return [pscustomobject]@{
    FastMode = $fastModeTarget
    FastModeUi = $fastModeUiTarget
    CustomModels = $customModelsTarget
    PowerSlider = $powerSliderTarget
    UltraSlider = $ultraSliderTarget
    LocaleI18n = $localeI18nTarget
    PluginSidebar = $pluginSidebarTarget
    PluginSkills = $pluginSkillsTarget
    PluginDetail = $pluginDetailTarget
    PluginPageAuth = $pluginPageAuthTarget
    GoalComposer = $goalComposerTarget
    GoalSlash = $goalSlashTarget
    BrowserUseFeatureHook = $browserUseFeatureHookTarget
    BrowserSidebarAvailability = $browserSidebarAvailabilityTarget
    DesktopFeatureSender = $desktopFeatureSenderTarget
    DesktopFeatureMain = $desktopFeatureMainTarget
    ComputerUseAvailability = $computerUseAvailabilityTarget
    ComputerUseInstallFlow = $computerUseInstallFlowTarget
    ComputerUseSetup = $computerUseSetupTarget
    NodeReplTrustedPaths = $nodeReplTrustedPathsTarget
    BundledMarketplaceCopy = $bundledMarketplaceCopyTarget
  }
}

function Invoke-NodePatcher {
  param(
    [string]$NodePath,
    [string]$ScriptPath,
    [string[]]$Arguments
  )
  $output = & $NodePath $ScriptPath @Arguments
  if ($LASTEXITCODE -ne 0) {
    Fail "node patcher failed: $ScriptPath"
  }
  return ($output -join "`n").Trim()
}

function Find-ComputerUseSurfaceTarget {
  param([string]$ExtractDir)
  $viteBuildDir = Join-Path $ExtractDir '.vite\build'
  if (-not (Test-Path -LiteralPath $viteBuildDir -PathType Container)) {
    Fail "vite build directory not found in extracted asar: $viteBuildDir"
  }
  $candidates = @(foreach ($candidate in (Get-ChildItem -LiteralPath $viteBuildDir -Filter '*.js' -File)) {
    $text = [IO.File]::ReadAllText($candidate.FullName)
    $modernReadinessPattern = 'return t\.browserUseTinysky&&!o&&a\.nodePath!=null&&a\.nodeReplPath!=null&&[A-Za-z_$][\w$]*\.[A-Za-z_$][\w$]*\(e,`mcpToolExposure`\)&&s\?\.plugin\.installed===!0&&s\.plugin\.enabled&&s\.plugin\.availability===`AVAILABLE`'
    # Desktop 26.1027 minifies the same predicate with reversed comparisons and
    # double-quoted string literals.
    $yodaReadinessPattern = 'return [A-Za-z_$][\w$]*\.browserUseTinysky&&![A-Za-z_$][\w$]*&&null!=[A-Za-z_$][\w$]*\.nodePath&&null!=[A-Za-z_$][\w$]*\.nodeReplPath&&\(0,[A-Za-z_$][\w$]*\.[A-Za-z_$][\w$]*\)\([A-Za-z_$][\w$]*,"mcpToolExposure"\)&&[A-Za-z_$][\w$]*\?\.plugin\.installed===!0&&[A-Za-z_$][\w$]*\.plugin\.enabled&&"AVAILABLE"===[A-Za-z_$][\w$]*\.plugin\.availability'
    if ($text.Contains('CODEX_CUA_WINDOWS_SURFACE_V1') -or
        ($text.Contains('CUA_REPL_ENABLED_SURFACES') -and
         $text.Contains('cuaReplSurfaces') -and
         ($text.Contains('computerUseNodeRepl') -or
          [regex]::Matches($text, $modernReadinessPattern).Count -eq 1 -or
          [regex]::Matches($text, $yodaReadinessPattern).Count -eq 1) -and
         $text.Contains('paths.serviceAppPath') -and
         ($text.Contains('platform===`darwin`') -or $text.Contains('"darwin"===')))) {
      $candidate.FullName
    }
  })
  if ($candidates.Count -ne 1) {
    Fail "expected exactly one Windows CUA surface-gating target; found $($candidates.Count)"
  }
  return $candidates[0]
}

function Get-SplitProxyProfile {
  param([string]$AppRoot)
  # Select the whole tuple by app hash. Never mix webviews or launchers across builds.
  $profiles = @(
    @{
      Version = '26.1209.2770.0'
      Original = '69C846B9720DB5BACFEC65E7A2E85171AC2B972BFEC9977C1FC5CCF693EC69F6'
      Patched = 'EA6ACE016247E7C9725C0965C6896BA0A1D943EBC72D069E6EE5CB3D87EB080B'
      OriginalHost = '8A058C401098C4C0300F2B9B35D43052038C39EDE51071517F78B16984F14624'
      PatchedHost = '4C12A802DA4391873414E731B5798CCDDF6B77F3C1481D6AEC035E87F11D3D50'
      Webview = '6DBC1C26CDF43AB72D04519807F1935386AB509BDDED4FA2F56B72831CCD03EE'
    }
    @{
      Version = '26.1209.5187.0'
      Original = '36ACCA2D6950AB55FDD3BC3ECE373D034CC931FB5EC219C0E454A41A9D9A1C27'
      Patched = 'B0C32F5BF12C7A30A4C5B182A7997078EEEADA891672D2443499502F4AF4328B'
      OriginalHost = 'ADA453372CA46D25FB296970B793FD2D0B76870C1CFC7591A208161858171B55'
      PatchedHost = '0432A30CA400C0F2CCF62CEDB0F7464D04F77784971151295446DE05071A0B4E'
      Webview = '89BEE22FAC860B7A7787EFC288BFEC858D3CAF77169564DD3026C7862768825D'
    }
    @{
      Version = '26.1212.2500.0'
      Original = '1624E6648E2C1101286BB260797BCF1C6F7253DA3313234D5B221474B0E01608'
      Patched = '860AD337A2A92B767FE460A3771A1FBB7245A5765954C5EDCB000D257CB535B2'
      OriginalHost = '03813C47C06889AD011D1F388A33DC16AA9B1013230A440CBA0F3258E1575BD9'
      PatchedHost = '98B5B115C8D039525B055595DC94E2F8B7D6DBCA255A2BFF82A017F91CCD2A1E'
      Webview = '825A89CDFADFCFF02B55AFCB20C02E34811DF5FAE83BCD4024F3335B729C9B13'
    }
    @{
      Version = '26.1212.4238.0'
      Original = '3037E1C0B361F13E5150AF8FC0D64C103A85C821971F241EAA36A46A83EF8023'
      Patched = '670EAE774DEA54B5E68BCEABDA2C47D3D13E97C507AAA3AB47ACBCC858BB7F16'
      OriginalHost = 'C570339ED2962E0DCFBE51483433EC67B007B919C9490DEBB8CE2066E5D1571F'
      PatchedHost = '05785179493C81FCBBFCD65909F2AD3A0BCE39A95340ED1E85C365BA56ED0753'
      Webview = 'E40EEADCDB710DD4539E6DBA7D788191008DCCB8251019291DA2C30E8DB407DA'
    }
    @{
      Version = '26.1215.2850.0'
      Original = '636B51878DAB139640CFA0EC43FEC228F7DB9DB53CED572A3DB8E188374AFEE0'
      Patched = '3EA40257B065275AB47EE975BAAEF73363EA5F4FD8876994878E28E28D365B5F'
      OriginalHost = 'B21D85CE8491691393E66EAF99E82CCE40EF4C7C91920AF28FF720F9C2F9F8A3'
      PatchedHost = '7C7F3E949180BDD80CBA7927F2AD3360E10E29B13F6102C8781299BC7DC09377'
      Webview = 'DC3EDFB8DE9DA4F54F991F4B43F0A0FBB8E1B7EAE78510E5C68DE36F1269D4CE'
    }
    @{
      Version = '26.1215.4371.0'
      Original = '51CAB95D3B1654037425FF5E08DAF706F14D0DFE9504F4F29581020720AE9615'
      Patched = '8C66353EFE2E3B246DDA6B336CF3DC8956742BB7B740A20D32D9CFEDFB2C0AE8'
      OriginalHost = '7FF580A6A7812E2A09433A2C51317AB44CE30E94BA3E169C9927CEDA6F43F6B2'
      PatchedHost = 'E4EEF8A1DC8465878E578090EE488F8014DDDDE02F8A6790B175788BBB63FA44'
      Webview = 'E0F9CEF95E44DF62EE91C41CFE5B78B6FBD17BA1945DA8918BCB6EA2B2276DB9'
    }
    @{
      Version = '26.1215.5372.0'
      Original = '83F774A7BC1EB313BE2F8DEC21DE074DB609AB1BC94E135EEE051F835CC5F9C8'
      Patched = '940FB34CB715DC4E035AB21F1BDABD842E5F7001BE617A733BE7BA8D6F7A6465'
      OriginalHost = '0D0CB3591AC6660F577044DF828E2238520F6EF6C2C7DC1632D94835A72360CC'
      PatchedHost = '05E707F82AF603CF1FE965954B27367F5965665EF5AF368FCF453EFA2BFE9733'
      Webview = '6E35AEFC789FD237D673A0595678EF013EF811476694528D4576F9E2FD89DB09'
    }
    @{
      Version = '26.1215.8310.0'
      Original = 'DC2B2342ABA399A470FA426C85CF12861462B25530C8968215B4D0C11EDB475E'
      Patched = 'E60854B1CA48897C2E6503A813EEA4E168BC62D491E7AE10FDAA445031459FCA'
      OriginalHost = 'E71E4988A625308CE6DCCEA7C1B0CBF5124FDEC08AD6D79E2A63638C180BADBE'
      PatchedHost = 'AD2A808DC5F477709DB7C2C6F54E652C9E180A536A9CF22B9A892EFCF06AED7F'
      Webview = '9F6CD9C0F31C900CBEE85DE924855C3113D7A8C804BF78C121C73514B9013F98'
    }
    @{
      Version = '26.1215.9514.0'
      Original = '61FBEBC94DFD83724AC91A9AAAC2363A29162E12AD255CE414B1B157D34DE975'
      Patched = '782792ED386B76BAF8D0C6467D452F2F078371908D4DF4515FC223DD14BF4536'
      OriginalHost = 'F9F0CA4503A321279D516F7133EB0FCCF67B63C257C8613B06D8FACDA8A98B4A'
      PatchedHost = '1E05D7C7CAD9CA2D17E891B068EE47FC3F1BA3B0CB02B37F5491F660B9CEDC4F'
      Webview = '611305BBB9402D61FFFBFFD84A6E64D353C020867790235244CD1B88268B878F'
    }
    @{
      Version = '26.1218.5643.0'
      Original = '5D7779E69967ED7FCF49D9E276F945C6D4C3707A2F72F22C2717679D0FABE3A7'
      Patched = '837D919FA8397E1C159E091CD3F911971FE7BB032FE159B8D418E8714573EB52'
      OriginalHost = '3978AACC26C7746733AB57E823A90B71052679B8591133DB7B4FB721D8B37BB2'
      PatchedHost = 'F7925D4D44EC508962C1C7D7044AB629813DA1CAEB97B5962FAF2229287A75AE'
      Webview = '8C10B61CA4D181733D771F47C04F1880D4659AE285E549046A252BE86E689FB2'
    }
    @{
      Version = '26.1218.6710.0'
      Original = '989C8E9108B1CC6C60E794D6AB3269371A77A18E3CD2DE274294219B9E2B3475'
      Patched = '17B13EDBB39046ED7B2E6AD11EBFD420503A5ABCD13DD507443FE2CDDD6E703D'
      OriginalHost = '213E9F9D4ED7AEF6BE06B202E2744950180B738FC3E5D5F1F0E463C344FBC008'
      PatchedHost = '18A9B63A88E54E24AAA932970487B223A623EFA809C5D23F4546D09A75398259'
      Webview = '8E54ADC3B708EADDA820E26873107B793E1C56575CD3CF5752722A67459699F0'
    }
  )
  $webview = Join-Path $AppRoot 'resources\webview.asar'
  $appHash = (Get-FileHash -LiteralPath (Join-Path $AppRoot 'resources\app.asar') -Algorithm SHA256 -ErrorAction Stop).Hash
  $matched = @($profiles | Where-Object { $appHash -in @($_.Original, $_.Patched) })
  if (-not (Test-Path -LiteralPath $webview -PathType Leaf)) {
    if ($matched.Count) { Fail 'Missing split proxy webview archive' }
    return $null
  }
  if ($matched.Count -ne 1) { Fail 'Unsupported split proxy app archive' }
  $profile = $matched[0]
  $already = $appHash -eq $profile.Patched
  $expectedHost = if ($already) { $profile.PatchedHost } else { $profile.OriginalHost }
  if ((Get-FileHash -LiteralPath $webview -Algorithm SHA256 -ErrorAction Stop).Hash -ne $profile.Webview -or
      (Get-FileHash -LiteralPath (Join-Path $AppRoot 'ChatGPT.exe') -Algorithm SHA256 -ErrorAction Stop).Hash -ne $expectedHost) {
    Fail 'Split proxy webview or integrity host mismatch'
  }
  return @{ Version = $profile.Version; OutputHash = $profile.Patched; AlreadyPatched = $already }
}

function Invoke-PatchAppAsar {
  param(
    [string]$WorkAppPath,
    [string]$SourceAppPath,
    [string]$WorkDir
  )
  $asarPath = Join-Path $WorkAppPath 'resources\app.asar'
  # Keep the extracted ASAR path short enough for Windows PowerShell 5.1.
  # Store package bundles include hashed asset names; under the recoverable
  # installer output root the old `asar-extracted` name could push a target
  # past MAX_PATH before the Node patcher had a chance to read it.
  $extractDir = Join-Path $WorkDir 'asar'
  $newAsarPath = Join-Path $WorkDir 'app.asar'
  $rgPath = Join-Path $WorkAppPath 'resources\rg.exe'
  if (-not (Test-Path -LiteralPath $rgPath)) {
    $rgPath = Join-Path $SourceAppPath 'resources\rg.exe'
  }
  if (-not (Test-Path -LiteralPath $rgPath)) {
    $rgPath = (Get-RequiredCommand 'rg').Source
  }
  $nodePath = (Get-RequiredCommand 'node').Source

  if ($OnlyProviderRouting) {
    $report = Invoke-NodePatcher $nodePath (Join-Path $PSScriptRoot 'patch-provider-routing.cjs') @($asarPath, $WorkDir, $routingProfile)
    Write-Log "Provider routing patch result: $report"
    $status = ($report | ConvertFrom-Json).status
    if ($status -eq 'already-patched') { return $false }
    if ($status -ne 'patched') { Fail 'Unexpected provider routing patch result' }
    if ($DryRun) {
      Write-Log 'dry run: validated both ASAR outputs; installed package unchanged'
      return $false
    }
    foreach ($name in @('app.asar', 'webview.asar')) {
      Copy-Item -LiteralPath (Join-Path $WorkDir $name) -Destination (Join-Path $WorkAppPath "resources\$name") -Force
    }
    return $true
  }

  $splitProxy = if ($OnlyNodeReplProxyEnv) { Get-SplitProxyProfile $WorkAppPath }
  if (Test-Path -LiteralPath $extractDir) {
    Remove-DirectoryRobust -Path $extractDir -RequiredRoot $WorkDir
  }
  Write-Log 'extracting app.asar'
  Invoke-NpxAsar 'extract' $asarPath $extractDir
  $pinned = $null
  $webviewAsarPath = Join-Path $WorkAppPath 'resources\webview.asar'
  if ($WithProviderRouting -and !(Test-Path -LiteralPath $webviewAsarPath -PathType Leaf)) { Fail 'Combined routing needs a verified split layout' }
  if ($splitProxy) {
    Write-Log "Pinned split proxy profile $($splitProxy.Version); preserving webview.asar verbatim"
  } elseif (Test-Path -LiteralPath $webviewAsarPath -PathType Leaf) {
    $splitExtract = Invoke-NodePatcher $nodePath (Join-Path $PSScriptRoot 'split-desktop-asar.cjs') @('extract', $webviewAsarPath, $extractDir)
    Write-Log "Split webview ASAR extraction: $splitExtract"
    $pinned = (Invoke-NodePatcher $nodePath (Join-Path $PSScriptRoot 'patch-desktop-261029.cjs') @('--identify', $extractDir)) | ConvertFrom-Json
    if (!$pinned.split) { Fail 'Unsupported split webview ASAR layout. Run inspect-desktop-compatibility.cjs on the source archives.' }
    if ($WithProviderRouting -and (!$pinned.replay -or $pinned.version -cne $routingProfile)) { Fail 'Desktop layout and registered routing build differ' }
    if ($OnlyComputerUseSurface -or $OnlyNodeReplProxyEnv -or $OnlyComputerUseSurfaceAndProxyEnv) {
      Fail 'This targeted mode is not validated for split webview ASAR; use the complete pinned desktop mode'
    }
  }
  $patchers = Write-PatcherFiles $WorkDir

  $toolGateChanged = $false
  $toolGateReport = $null
  if ($OnlyToolGates -or $PatchToolGates) {
    if (!$pinned -or !$pinned.version -or $pinned.version -cne '26.1218.14179.0') {
      Fail 'Local tool policy requires the complete pinned Desktop 26.1218.14179.0 layout'
    }
    $toolGateScript = Join-Path $PSScriptRoot 'patch-tool-gates.cjs'
    $toolGateBackup = Join-Path $WorkDir 'tool-policy-originals'
    $toolGateArgs = @($extractDir, $toolGateBackup)
    if ($DryRun) { $toolGateArgs += '--check' }
    $toolGateResult = Invoke-NodePatcher $nodePath $toolGateScript $toolGateArgs
    Write-Log "Local tool policy patch result: $toolGateResult"
    $toolGateReport = $toolGateResult | ConvertFrom-Json
    if ($toolGateReport.version -cne '26.1218.14179.0' -or $toolGateReport.file -cne '.vite/build/app-server-host.js' -or $toolGateReport.status -notin @('patched', 'already-patched')) {
      Fail 'Unexpected local tool policy patch result'
    }
    if ($toolGateReport.sha256 -cne '218333c604fd7585d218853ac0c93e96de6a038d515c5bf1df08f1fa4e06907f') {
      Fail 'Local tool policy output differs from the pinned final asset'
    }
    & $nodePath --check (Join-Path $extractDir $toolGateReport.file)
    if ($LASTEXITCODE -ne 0) { Fail 'Local tool policy asset syntax failed' }
    $toolGateChanged = $toolGateReport.status -eq 'patched'
    if ($OnlyToolGates) {
      if ($DryRun) {
        Write-Log 'dry run: local tool policy validated in scratch space; installed package unchanged'
        return $false
      }
      if (-not $toolGateChanged) { return $false }
      $toolGateRepack = Invoke-NodePatcher $nodePath (Join-Path $PSScriptRoot 'split-desktop-asar.cjs') @('repack', $asarPath, $extractDir, $newAsarPath)
      Write-Log "Local tool policy preserved ASAR layout: $toolGateRepack"
      Copy-Item -LiteralPath $newAsarPath -Destination $asarPath -Force
      $newWebviewAsarPath = Join-Path $WorkDir 'webview.asar'
      if (Test-Path -LiteralPath $webviewAsarPath -PathType Leaf) { Copy-Item -LiteralPath $newWebviewAsarPath -Destination $webviewAsarPath -Force }
      return $true
    }
  }

  $threadAutomationChanged = $false
  if ($OnlyThreadAutomations -or $PatchThreadAutomations) {
    $automationResult = Invoke-NodePatcher $nodePath (Join-Path $PSScriptRoot 'patch-thread-automations.cjs') `
      @($extractDir, (Join-Path $WorkDir 'thread-automation-originals'))
    Write-Log "Thread automation instructions patch result: $automationResult"
    $automationReport = $automationResult | ConvertFrom-Json
    & $nodePath --check (Join-Path $extractDir $automationReport.file)
    if ($LASTEXITCODE -ne 0) { Fail 'Thread automation asset syntax failed' }
    $threadAutomationChanged = $automationReport.status -eq 'patched'
    if ($OnlyThreadAutomations) {
      if ($DryRun) {
        Write-Log 'dry run: thread automation instructions validated; installed package unchanged'
        return $false
      }
      if (-not $threadAutomationChanged) { return $false }
      $automationRepack = Invoke-NodePatcher $nodePath (Join-Path $PSScriptRoot 'split-desktop-asar.cjs') `
        @('repack', $asarPath, $extractDir, $newAsarPath)
      Write-Log "Thread automation preserved ASAR layout: $automationRepack"
      Copy-Item -LiteralPath $newAsarPath -Destination $asarPath -Force
      $newWebviewAsarPath = Join-Path $WorkDir 'webview.asar'
      if (Test-Path -LiteralPath $webviewAsarPath -PathType Leaf) {
        Copy-Item -LiteralPath $newWebviewAsarPath -Destination $webviewAsarPath -Force
      }
      return $true
    }
  }

  $proxyResult = $null
  if ($OnlyNodeReplProxyEnv -or $OnlyComputerUseSurfaceAndProxyEnv) {
    $viteBuildDir = Join-Path $extractDir '.vite\build'
    $proxyTargets = @(Get-ChildItem -LiteralPath $viteBuildDir -Filter '*.js' -File | Where-Object {
      $content = [IO.File]::ReadAllText($_.FullName)
      $content.Contains('NODE_REPL_NODE_MODULE_DIRS') -and
        $content.Contains('NODE_REPL_TRUSTED_CODE_PATHS') -and
        $content.Contains('CODEX_WINDOWS_REGISTERED_CORE') -and
        ($content.Contains('CODEX_NODE_REPL_PROXY_ENV_V1') -or
         $content -match 'let ([A-Za-z_$][\w$]*)=([`"''])CODEX_WINDOWS_REGISTERED_CORE\2;([A-Za-z_$][\w$]*)=\[\.\.\.new Set\(\[\.\.\.([A-Za-z_$][\w$]*),\1\]\)\];')
    })
    if ($proxyTargets.Count -ne 1) {
      Fail "expected exactly one Node REPL proxy environment target; found $($proxyTargets.Count)"
    }
    $proxyTarget = $proxyTargets[0].FullName
    Write-Log "Node REPL proxy environment patch target: $proxyTarget"
    $proxyResult = Invoke-NodePatcher $nodePath (Join-Path $PSScriptRoot 'patch-node-repl-proxy-env.cjs') @($proxyTarget)
    if ($proxyResult -notin @('patched', 'already-patched')) { Fail "unexpected proxy environment patch result: $proxyResult" }
    Write-Log "Node REPL proxy environment patch result: $proxyResult"
    & $nodePath --check $proxyTarget
    if ($LASTEXITCODE -ne 0) { Fail 'Node REPL proxy environment asset failed node --check' }
    Write-Log 'Node REPL proxy environment asset syntax check passed'
    if ($splitProxy -and ($proxyTargets[0].Name -cne 'early-bootstrap.js' -or
        $splitProxy.AlreadyPatched -ne ($proxyResult -eq 'already-patched'))) {
      Fail 'Unexpected split proxy target or patch state'
    }
    if ($DryRun -and -not $OnlyComputerUseSurfaceAndProxyEnv -and -not $splitProxy) {
      Write-Log 'dry run: proxy environment target validation completed; no package was changed'
      return $false
    }
    if (-not $OnlyComputerUseSurfaceAndProxyEnv) {
      if ($proxyResult -eq 'already-patched') { return $false }
      $expectedEntry = '.vite/build/' + $proxyTargets[0].Name
      $layout = Invoke-NodePatcher $nodePath (Join-Path $PSScriptRoot 'repack-project-archive-asar.cjs') `
        @($asarPath, $extractDir, $newAsarPath, '--all') | ConvertFrom-Json
      if (@($layout.changed).Count -ne 1 -or $layout.changed[0] -cne $expectedEntry) {
        Fail "proxy-only ASAR must change exactly $expectedEntry"
      }
      Write-Log "proxy-only ASAR preserved layout: changed=$expectedEntry unpacked=$($layout.unpacked)"
      if ($splitProxy -and (Get-FileHash -LiteralPath $newAsarPath -Algorithm SHA256 -ErrorAction Stop).Hash -ne $splitProxy.OutputHash) {
        Fail 'Split proxy output hash mismatch'
      }
      if ($DryRun) {
        Write-Log 'dry run: pinned split proxy output verified in scratch space; package copy unchanged'
        return $false
      }
      Copy-Item -LiteralPath $newAsarPath -Destination $asarPath -Force
      return $true
    }
  }

  if ($OnlyComputerUseSurface -or $OnlyComputerUseSurfaceAndProxyEnv) {
    $computerUseSurfaceTarget = Find-ComputerUseSurfaceTarget $extractDir

    Write-Log "Windows CUA surface patch target: $computerUseSurfaceTarget"
    $computerUseSurface = Invoke-NodePatcher $nodePath $patchers.ComputerUseSurface @($computerUseSurfaceTarget)
    Write-Log "Windows CUA surface patch result: $computerUseSurface"
    & $nodePath --check $computerUseSurfaceTarget
    if ($LASTEXITCODE -ne 0) {
      Fail "Windows CUA surface patched asset failed node --check: $computerUseSurfaceTarget"
    }
    Write-Log 'Windows CUA surface patched asset syntax check passed'

    if ($DryRun) {
      Write-Log 'dry run: Windows CUA surface target validation completed; no package was changed'
      return $false
    }
    if ($computerUseSurface -eq 'already-patched' -and $proxyResult -ne 'patched') {
      Write-Log 'asar Windows CUA surface patch already present'
      return $false
    }
    Write-Log 'repacking app.asar'
    Invoke-NpxAsar 'pack' $extractDir $newAsarPath
    Copy-Item -LiteralPath $newAsarPath -Destination $asarPath -Force
    return $true
  }

  if (!$pinned) {
    $pinned = (Invoke-NodePatcher $nodePath (Join-Path $PSScriptRoot 'patch-desktop-261029.cjs') @('--identify', $extractDir)) | ConvertFrom-Json
  }
  if (($OnlyModelExperience -or $OnlyBundledMarketplaceCopy) -and $pinned.version) {
    $modernScopeName = if ($OnlyModelExperience) { 'Model Experience' } else { 'bundled marketplace copy' }
    $modernScopeFlag = if ($OnlyModelExperience) { '--model-experience' } else { '--bundled-marketplace' }
    $modelsPath = Join-Path $WorkDir 'custom-models.json'
    [IO.File]::WriteAllText($modelsPath, (ConvertTo-Json -InputObject @($CustomModels) -Compress), [Text.UTF8Encoding]::new($false))
    $modernResult = Invoke-NodePatcher $nodePath (Join-Path $PSScriptRoot 'patch-desktop-261029.cjs') `
      @($extractDir, (Join-Path $WorkDir 'desktop-originals'), $modelsPath, $modernScopeFlag)
    Write-Log "$modernScopeName pinned desktop patch result: $modernResult"
    $modernReport = $modernResult | ConvertFrom-Json
    if ($OnlyModelExperience -and $pinned.replay) {
      if ($modernReport.version -cne $pinned.version) { Fail 'Identified and patched Desktop profiles differ' }
      $replay = Invoke-NodePatcher $nodePath (Join-Path $PSScriptRoot 'verify-desktop-fast.cjs') @($modernReport.version, $extractDir)
      Write-Log "Desktop Fast fixture replay: $replay"
    }
    if ($OnlyModelExperience) { Write-Log 'Model Experience Power slider result: already-open-native' }
    foreach ($asset in $modernReport.files) {
      $assetPath = Join-Path $extractDir $asset.file
      if ($asset.file -like 'webview/*' -and (Test-Path -LiteralPath (Join-Path $extractDir 'package.json') -PathType Leaf)) {
        $syntaxCopy = Join-Path $WorkDir ('syntax-' + [guid]::NewGuid().ToString('N') + '.mjs')
        try {
          Copy-Item -LiteralPath $assetPath -Destination $syntaxCopy -Force
          & $nodePath --check $syntaxCopy
        } finally {
          if (Test-Path -LiteralPath $syntaxCopy) { Remove-Item -LiteralPath $syntaxCopy -Force }
        }
      } else {
        & $nodePath --check $assetPath
      }
      if ($LASTEXITCODE -ne 0) { Fail "$modernScopeName asset syntax failed: $($asset.file)" }
    }
    if ($DryRun) {
      Write-Log "dry run: pinned $($modernReport.version) $modernScopeName validated; unrelated gates unchanged"
      return $false
    }
    if (@($modernReport.files | Where-Object status -eq 'patched').Count -eq 0) {
      Write-Log "asar $modernScopeName patches already present"
      return $false
    }
    Write-Log "repacking $modernScopeName with original unpacked files and shared extents"
    $modernRepack = Invoke-NodePatcher $nodePath (Join-Path $PSScriptRoot 'split-desktop-asar.cjs') `
      @('repack', $asarPath, $extractDir, $newAsarPath)
    Write-Log "$modernScopeName preserved ASAR layout: $modernRepack"
    Copy-Item -LiteralPath $newAsarPath -Destination $asarPath -Force
    $newWebviewAsarPath = Join-Path $WorkDir 'webview.asar'
    if (Test-Path -LiteralPath $webviewAsarPath -PathType Leaf) {
      Copy-Item -LiteralPath $newWebviewAsarPath -Destination $webviewAsarPath -Force
    }
    return $true
  }

  if ($OnlyModelExperience) {
    $assetsDir = Join-Path $extractDir 'webview\assets'
    $fastModeTarget = $null
    foreach ($candidate in (Get-ChildItem -LiteralPath $assetsDir -Filter 'read-service-tier-for-request-*.js' -File -ErrorAction SilentlyContinue | Select-Object -ExpandProperty FullName)) {
      $text = Get-Content -Raw -LiteralPath $candidate
      if (Test-FastModeRequestTargetText $text) {
        $fastModeTarget = $candidate
        break
      }
    }
    if ([string]::IsNullOrWhiteSpace($fastModeTarget)) {
      foreach ($candidate in (Invoke-RgList $rgPath 'Failed to read service tier for request' $assetsDir)) {
        $text = Get-Content -Raw -LiteralPath $candidate
        if (Test-FastModeRequestTargetText $text) {
          $fastModeTarget = $candidate
          break
        }
      }
    }
    if ([string]::IsNullOrWhiteSpace($fastModeTarget)) {
      Fail 'could not find Model Experience Fast Mode request target'
    }

    $fastModeUiTarget = $null
    foreach ($candidate in (Get-ChildItem -LiteralPath $assetsDir -Filter 'use-service-tier-settings-*.js' -File -ErrorAction SilentlyContinue | Select-Object -ExpandProperty FullName)) {
      $text = Get-Content -Raw -LiteralPath $candidate
      if ($text.Contains('isServiceTierAllowed') -and
          ($text.Contains('featureRequirements?.fast_mode') -or
           $text -match 'let\{data:\w+,isPending:\w+\}=[^;]+,\w+=!1,\w+=!0,\w+;')) {
        $fastModeUiTarget = $candidate
        break
      }
    }
    if ([string]::IsNullOrWhiteSpace($fastModeUiTarget)) {
      foreach ($candidate in (Get-ChildItem -LiteralPath $assetsDir -Filter 'app-initial-*.js' -File -ErrorAction SilentlyContinue | Select-Object -ExpandProperty FullName)) {
        $text = Get-Content -Raw -LiteralPath $candidate
        if ((Test-ServiceTierAccessUiTargetText $text) -or
            ($text.Contains('isServiceTierAllowed') -and
            $text.Contains('featureRequirements?.fast_mode') -and
            (($text -match '=!!\w+\?\.isLoading\|\|\w+&&\w+,\w+=\w+&&!\w+&&\w+!=null&&\w+\?\.requirements\?\.featureRequirements\?\.fast_mode!==!1') -or
             ($text -match '=!!\w+\?\.isLoading\|\|\w+,\w+=!\w+&&\w+!=null&&\w+\?\.requirements\?\.featureRequirements\?\.fast_mode!==!1')))) {
          $fastModeUiTarget = $candidate
          break
        }
      }
    }
    if ([string]::IsNullOrWhiteSpace($fastModeUiTarget)) {
      Fail 'could not find Model Experience Fast Mode UI target'
    }

    $customModelsTarget = $null
    foreach ($candidate in (Get-ChildItem -LiteralPath $assetsDir -Filter 'model-list-filter-*.js' -File -ErrorAction SilentlyContinue | Select-Object -ExpandProperty FullName)) {
      $text = Get-Content -Raw -LiteralPath $candidate
      if (($text.Contains('useHiddenModels') -or $text -match '\?\w+\.has\(\w+\.model\):!\w+\.hidden') -and
          $text.Contains('supportedReasoningEfforts')) {
        $customModelsTarget = $candidate
        break
      }
    }
    if ([string]::IsNullOrWhiteSpace($customModelsTarget)) {
      foreach ($candidate in (Get-ChildItem -LiteralPath $assetsDir -Filter 'app-initial-*.js' -File -ErrorAction SilentlyContinue | Select-Object -ExpandProperty FullName)) {
        $text = Get-Content -Raw -LiteralPath $candidate
        if ($text.Contains('available_models') -and
            $text.Contains('useHiddenModels') -and
            $text.Contains('supportedReasoningEfforts') -and
            (Test-CustomModelVisibilityExpression -Text $text)) {
          $customModelsTarget = $candidate
          break
        }
      }
    }
    if ([string]::IsNullOrWhiteSpace($customModelsTarget)) {
      Fail 'could not find custom model visibility filter in extracted assets'
    }
    $powerSliderTarget = $null
    foreach ($candidate in (Get-ChildItem -LiteralPath $assetsDir -Filter 'model-and-reasoning-dropdown-*.js' -File -ErrorAction SilentlyContinue | Select-Object -ExpandProperty FullName)) {
      $text = Get-Content -Raw -LiteralPath $candidate
      if ($text.Contains('harborEnabled:') -and
          $text.Contains('isElectron:') -and
          $text.Contains('isEverydayWorkMode:') -and
          $text.Contains('model-picker-power-slider-impl')) {
        $powerSliderTarget = $candidate
        break
      }
    }
    if ([string]::IsNullOrWhiteSpace($powerSliderTarget)) {
      foreach ($candidate in (Get-ChildItem -LiteralPath $assetsDir -Filter 'model-picker-power-slider-impl-*.js' -File -ErrorAction SilentlyContinue | Select-Object -ExpandProperty FullName)) {
        $text = Get-Content -Raw -LiteralPath $candidate
        if ($text.Contains('PowerSlider')) {
          $powerSliderTarget = $candidate
          break
        }
      }
    }
    if ([string]::IsNullOrWhiteSpace($powerSliderTarget)) {
      foreach ($candidate in (Get-ChildItem -LiteralPath $assetsDir -Filter '*.js' -File -ErrorAction SilentlyContinue | Select-Object -ExpandProperty FullName)) {
        $text = Get-Content -Raw -LiteralPath $candidate
        if ($text.Contains('ModelPickerPowerSliderImpl') -or
          ($text.Contains('composer.modelPicker.power') -and $text.Contains('PowerSlider') -and -not $text.Contains('harborEnabled:'))) {
          $powerSliderTarget = $candidate
          break
        }
      }
    }
    if ([string]::IsNullOrWhiteSpace($powerSliderTarget)) {
      Fail 'could not find Model Experience compact Power slider harbor gate'
    }
    $ultraSliderTarget = Find-UltraSliderTarget $rgPath $assetsDir
    Write-Log "Model Experience Fast Mode request target: $fastModeTarget"
    Write-Log "Model Experience Fast Mode UI target: $fastModeUiTarget"
    Write-Log "Model Experience custom models target: $customModelsTarget"
    Write-Log "Model Experience Power slider target: $powerSliderTarget"
    Write-Log "Model Experience Ultra slider local-fallback target: $ultraSliderTarget"
    $fastModeResult = Invoke-NodePatcher $nodePath $patchers.Fast @($fastModeTarget)
    Write-Log "Model Experience Fast Mode request result: $fastModeResult"
    $fastModeUiResult = Invoke-NodePatcher $nodePath $patchers.FastUi @($fastModeUiTarget)
    Write-Log "Model Experience Fast Mode UI result: $fastModeUiResult"
    $customModelsResult = Invoke-NodePatcher $nodePath $patchers.CustomModels (@($customModelsTarget) + @($CustomModels))
    Write-Log "Model Experience custom models result: $customModelsResult ($($CustomModels -join ', '))"
    $powerSliderResult = Invoke-NodePatcher $nodePath $patchers.PowerSlider @($powerSliderTarget)
    Write-Log "Model Experience Power slider result: $powerSliderResult"
    $ultraSliderResult = Invoke-NodePatcher $nodePath $patchers.UltraSlider @($(if ([string]::IsNullOrWhiteSpace($ultraSliderTarget)) { '__none__' } else { $ultraSliderTarget }))
    Write-Log "Model Experience Ultra slider local-fallback result: $ultraSliderResult"
    foreach ($syntaxTarget in @($fastModeTarget, $fastModeUiTarget, $customModelsTarget, $powerSliderTarget, $ultraSliderTarget) | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Sort-Object -Unique) {
      & $nodePath --check $syntaxTarget
      if ($LASTEXITCODE -ne 0) {
        Fail "Model Experience patched asset failed node --check: $syntaxTarget"
      }
    }
    Write-Log 'Model Experience patched asset syntax checks passed'

    if ($DryRun) {
      Write-Log 'dry run: Model Experience target validation completed; no package was changed'
      return $false
    }
    if ($fastModeResult -eq 'already-patched' -and
        $fastModeUiResult -eq 'already-patched' -and
        $customModelsResult -eq 'already-patched' -and
        $powerSliderResult -eq 'already-patched' -and
        $ultraSliderResult -in @('already-patched', 'not-applicable')) {
      Write-Log 'asar Model Experience patches already present'
      return $false
    }
    Write-Log 'repacking app.asar'
    Invoke-NpxAsar 'pack' $extractDir $newAsarPath
    Copy-Item -LiteralPath $newAsarPath -Destination $asarPath -Force
    return $true
  }

  if ($OnlyProjectArchiveState) {
    $statePatcher = Join-Path $PSScriptRoot 'patch-project-archive-state.cjs'
    $stateBackupRoot = Join-Path $WorkDir 'project-archive-originals'
    $stateResults = Invoke-NodePatcher $nodePath $statePatcher @($extractDir, $stateBackupRoot)
    Write-Log "project/archive state patch result: $stateResults"
    $stateAssets = @(& $nodePath $statePatcher $extractDir '--paths')
    if ($LASTEXITCODE -ne 0) { Fail 'could not select project/archive source layout' }
    foreach ($stateAsset in $stateAssets) {
      & $nodePath --check (Join-Path $extractDir $stateAsset)
      if ($LASTEXITCODE -ne 0) { Fail "project/archive patched source syntax failed: $stateAsset" }
    }
    if ($DryRun) {
      Write-Log 'dry run: project/archive patch validated; installed package unchanged'
      return $false
    }
    if (@(($stateResults | ConvertFrom-Json) | Where-Object status -eq 'patched').Count -eq 0) {
      Write-Log 'asar project/archive patches already present'
      return $false
    }
    Write-Log 'repacking app.asar with original unpacked entries and shared extents'
    $stateRepacker = Join-Path $PSScriptRoot 'split-desktop-asar.cjs'
    $repackResult = Invoke-NodePatcher $nodePath $stateRepacker @('repack-project', $asarPath, $extractDir, $newAsarPath)
    Write-Log "project/archive preserved layout: $repackResult"
    Copy-Item -LiteralPath $newAsarPath -Destination $asarPath -Force
    $newWebviewAsarPath = Join-Path $WorkDir 'webview.asar'
    if (Test-Path -LiteralPath $webviewAsarPath -PathType Leaf) {
      Copy-Item -LiteralPath $newWebviewAsarPath -Destination $webviewAsarPath -Force
    }
    return $true
  }

  if ($OnlyBundledMarketplaceCopy) {
    $viteBuildDir = Join-Path $extractDir '.vite\build'
    if (-not (Test-Path -LiteralPath $viteBuildDir -PathType Container)) {
      Fail "vite build directory not found in extracted asar: $viteBuildDir"
    }
    $bundledMarketplaceCopyTarget = $null
    foreach ($candidate in (Get-ChildItem -LiteralPath $viteBuildDir -Filter '*.js' -File -ErrorAction SilentlyContinue | Select-Object -ExpandProperty FullName)) {
      $text = Get-Content -Raw -LiteralPath $candidate
      if (($text.Contains('plugin_marketplace_folder_write_failed') -and $text.Contains('copy_plugins') -and $text.Contains('verbatimSymlinks:!0')) -or
          ($text.Contains('plugin_marketplace_folder_write_failed') -and $text.Contains('async function Bs(e,t)')) -or
          $text.Contains('codex_windows_bundled_marketplace_copy_fallback')) {
        $bundledMarketplaceCopyTarget = $candidate
        break
      }
    }
    if ([string]::IsNullOrWhiteSpace($bundledMarketplaceCopyTarget)) {
      Fail 'could not find bundled marketplace copy helper in extracted main bundle'
    }
    Write-Log "bundled marketplace copy patch target: $bundledMarketplaceCopyTarget"
    $bundledMarketplaceCopy = Invoke-NodePatcher $nodePath $patchers.BundledMarketplaceCopy @($bundledMarketplaceCopyTarget)
    Write-Log "bundled marketplace copy patch result: $bundledMarketplaceCopy"

    if ($DryRun) {
      Write-Log 'dry run: bundled marketplace copy patch target validation completed; no package was changed'
      return $false
    }
    if ($bundledMarketplaceCopy -eq 'already-patched') {
      Write-Log 'asar bundled marketplace copy patch already present'
      return $false
    }
    Write-Log 'repacking app.asar'
    Invoke-NpxAsar 'pack' $extractDir $newAsarPath
    Copy-Item -LiteralPath $newAsarPath -Destination $asarPath -Force
    return $true
  }

  if ($pinned.version) {
    if ($PatchWindowsStoreUpdateFallback) { Fail 'Windows Store update fallback is not validated for this pinned desktop layout' }
    $modelsPath = Join-Path $WorkDir 'custom-models.json'
    [IO.File]::WriteAllText($modelsPath, (ConvertTo-Json -InputObject @($CustomModels) -Compress), [Text.UTF8Encoding]::new($false))
    $modernResult = Invoke-NodePatcher $nodePath (Join-Path $PSScriptRoot 'patch-desktop-261029.cjs') @($extractDir, (Join-Path $WorkDir 'desktop-originals'), $modelsPath)
    Write-Log "Pinned desktop patch result: $modernResult"
    $modernReport = $modernResult | ConvertFrom-Json
    if ($pinned.replay) {
      if ($modernReport.version -cne $pinned.version) { Fail 'Identified and patched Desktop profiles differ' }
      $replay = Invoke-NodePatcher $nodePath (Join-Path $PSScriptRoot 'verify-desktop-fast.cjs') @($modernReport.version, $extractDir)
      Write-Log "Desktop Fast fixture replay: $replay"
    }
    $modernFeatures = [ordered]@{
      'fast-mode' = @('fast-request'); 'fast-mode UI' = @('fast-ui'); 'custom models' = @('custom-models')
      'Ultra slider local-fallback' = @('ultra', 'ultra-host'); 'locale i18n' = @('locale')
      'browser-use gate' = @('browser-in-app', 'browser-external', 'browser-pane')
      'computer-use gate' = @('computer-use', 'cua-runtime', 'cua-model-gate')
      'Node REPL trusted-paths' = @('trusted-paths'); 'Node REPL proxy environment' = @('proxy-env')
      'bundled marketplace copy' = @('bundled-deep-research')
    }
    foreach ($feature in $modernFeatures.Keys) {
      $kinds = @($modernFeatures[$feature])
      $featureStatus = if (@($modernReport.files | Where-Object { $_.status -eq 'patched' -and @($_.kinds | Where-Object { $_ -in $kinds }).Count }).Count) { 'patched' } else { 'already-patched' }
      Write-Log "$feature patch result: $featureStatus"
    }
    foreach ($feature in @('Power slider', 'plugin', 'goal')) {
      Write-Log "$feature patch result: already-open-native"
    }
    Write-Log 'Windows CUA surface patch result: already-open-native-windows'
    foreach ($asset in $modernReport.files) {
      $assetPath = Join-Path $extractDir $asset.file
      if ($asset.file -like 'webview/*' -and (Test-Path -LiteralPath (Join-Path $extractDir 'package.json') -PathType Leaf)) {
        $syntaxCopy = Join-Path $WorkDir ('syntax-' + [guid]::NewGuid().ToString('N') + '.mjs')
        try {
          Copy-Item -LiteralPath $assetPath -Destination $syntaxCopy -Force
          & $nodePath --check $syntaxCopy
        } finally {
          if (Test-Path -LiteralPath $syntaxCopy) { Remove-Item -LiteralPath $syntaxCopy -Force }
        }
      } else {
        & $nodePath --check $assetPath
      }
      if ($LASTEXITCODE -ne 0) { Fail "Pinned desktop asset syntax failed: $($asset.file)" }
    }
    # A combined preview must exercise the second transform on the actual
    # repacked Desktop candidate, not on a separate copy of the stock archives.
    if ($DryRun -and !$WithProviderRouting) {
      Write-Log "dry run: complete pinned $($modernReport.version) desktop layout validated"
      return $false
    }
    if (@($modernReport.files | Where-Object status -eq 'patched').Count -eq 0 -and -not $threadAutomationChanged -and -not $toolGateChanged) {
      Write-Log 'Pinned desktop patches already present'
      return $false
    }
    Write-Log 'repacking pinned app.asar with original unpacked files and shared extents'
    $modernRepack = Invoke-NodePatcher $nodePath (Join-Path $PSScriptRoot 'split-desktop-asar.cjs') @('repack', $asarPath, $extractDir, $newAsarPath)
    Write-Log "Pinned desktop preserved ASAR layout: $modernRepack"
    Copy-Item -LiteralPath $newAsarPath -Destination $asarPath -Force
    $newWebviewAsarPath = Join-Path $WorkDir 'webview.asar'
    if (Test-Path -LiteralPath $webviewAsarPath -PathType Leaf) {
      Copy-Item -LiteralPath $newWebviewAsarPath -Destination $webviewAsarPath -Force
    }
    return $true
  }

  # Current runtime-backed CUA plugins need the Windows surface gate in addition
  # to the shared Computer Use feature gate. Older bundles have no surface list.
  $computerUseSurface = 'not-applicable'
  $surfaceCandidates = @(Invoke-RgList $rgPath 'cuaReplSurfaces|CODEX_CUA_WINDOWS_SURFACE_V1' (Join-Path $extractDir '.vite\build'))
  if ($surfaceCandidates.Count -gt 0) {
    $computerUseSurfaceTarget = Find-ComputerUseSurfaceTarget $extractDir
    Write-Log "Windows CUA surface patch target: $computerUseSurfaceTarget"
    $computerUseSurface = Invoke-NodePatcher $nodePath $patchers.ComputerUseSurface @($computerUseSurfaceTarget)
    & $nodePath --check $computerUseSurfaceTarget
    if ($LASTEXITCODE -ne 0) {
      Fail "Windows CUA surface patched asset failed node --check: $computerUseSurfaceTarget"
    }
  }
  Write-Log "Windows CUA surface patch result: $computerUseSurface"

  $targets = Find-PatchTargets $rgPath $extractDir

  $fast = Invoke-NodePatcher $nodePath $patchers.Fast @($targets.FastMode)
  Write-Log "fast-mode patch result: $fast"
  $fastUi = Invoke-NodePatcher $nodePath $patchers.FastUi @($targets.FastModeUi)
  Write-Log "fast-mode UI patch result: $fastUi"
  $customModelsResult = Invoke-NodePatcher $nodePath $patchers.CustomModels (@($targets.CustomModels) + @($CustomModels))
  Write-Log "custom models patch result: $customModelsResult ($($CustomModels -join ', '))"
  $powerSlider = Invoke-NodePatcher $nodePath $patchers.PowerSlider @($targets.PowerSlider)
  Write-Log "Power slider patch result: $powerSlider"
  $ultraSlider = Invoke-NodePatcher $nodePath $patchers.UltraSlider @($(if ([string]::IsNullOrWhiteSpace($targets.UltraSlider)) { '__none__' } else { [string]$targets.UltraSlider }))
  Write-Log "Ultra slider local-fallback patch result: $ultraSlider"

  $localeI18n = Invoke-NodePatcher $nodePath $patchers.LocaleI18n @($targets.LocaleI18n)
  Write-Log "locale i18n patch result: $localeI18n"
  $pluginArgs = @(
    $(if ([string]::IsNullOrWhiteSpace($targets.PluginSidebar)) { '__none__' } else { [string]$targets.PluginSidebar })
    $(if ([string]::IsNullOrWhiteSpace($targets.PluginSkills)) { '__none__' } else { [string]$targets.PluginSkills })
    $(if ([string]::IsNullOrWhiteSpace($targets.PluginDetail)) { '__none__' } else { [string]$targets.PluginDetail })
    $(if ([string]::IsNullOrWhiteSpace($targets.PluginPageAuth)) { '__none__' } else { [string]$targets.PluginPageAuth })
  )
  $plugins = Invoke-NodePatcher $nodePath $patchers.Plugins $pluginArgs
  Write-Log "plugin patch result: $plugins"
  $goalArgs = @(
    $(if ([string]::IsNullOrWhiteSpace($targets.GoalComposer)) { '__none__' } else { [string]$targets.GoalComposer })
    [string]$targets.GoalSlash
  )
  $goal = Invoke-NodePatcher $nodePath $patchers.Goal $goalArgs
  Write-Log "goal patch result: $goal"
  $browserUse = Invoke-NodePatcher $nodePath $patchers.BrowserUse @($targets.BrowserUseFeatureHook, $targets.BrowserSidebarAvailability, $targets.DesktopFeatureSender, $targets.DesktopFeatureMain)
  Write-Log "browser-use gate patch result: $browserUse"
  $computerUseArgs = @(
    [string]$targets.ComputerUseAvailability
    $(if ([string]::IsNullOrWhiteSpace($targets.ComputerUseInstallFlow)) { '__none__' } else { [string]$targets.ComputerUseInstallFlow })
    [string]$targets.ComputerUseSetup
  )
  $computerUse = Invoke-NodePatcher $nodePath $patchers.ComputerUse $computerUseArgs
  Write-Log "computer-use gate patch result: $computerUse"
  $nodeReplTrustedPaths = Invoke-NodePatcher $nodePath $patchers.NodeReplTrustedPaths @($targets.NodeReplTrustedPaths)
  Write-Log "Node REPL trusted-paths patch result: $nodeReplTrustedPaths"
  $nodeReplProxyEnv = Invoke-NodePatcher $nodePath (Join-Path $PSScriptRoot 'patch-node-repl-proxy-env.cjs') @($targets.NodeReplTrustedPaths)
  Write-Log "Node REPL proxy environment patch result: $nodeReplProxyEnv"
  $bundledMarketplaceCopy = Invoke-NodePatcher $nodePath $patchers.BundledMarketplaceCopy @($targets.BundledMarketplaceCopy)
  Write-Log "bundled marketplace copy patch result: $bundledMarketplaceCopy"

  & $nodePath --check $targets.NodeReplTrustedPaths
  if ($LASTEXITCODE -ne 0) {
    Fail "Node REPL trusted-paths target failed node --check: $($targets.NodeReplTrustedPaths)"
  }
  Write-Log 'Node REPL trusted-paths syntax check passed'

  $windowsStoreFallback = 'not-requested'
  if ($PatchWindowsStoreUpdateFallback) {
    $windowsStoreFallback = Invoke-NodePatcher $nodePath (Join-Path $PSScriptRoot 'patch-windows-store-update-fallback.cjs') @((Join-Path $extractDir '.vite\build'))
    Write-Log "Windows Store update fallback patch result: $windowsStoreFallback"
  }

  if ($DryRun) {
    Write-Log 'dry run: patch target validation completed; no package was changed'
    return $false
  }

  if ($fast -eq 'already-patched' -and
      $fastUi -eq 'already-patched' -and
      $customModelsResult -eq 'already-patched' -and
      $powerSlider -eq 'already-patched' -and
      $ultraSlider -in @('already-patched', 'not-applicable') -and
      $localeI18n -eq 'already-patched' -and
      $plugins -eq 'already-patched' -and
      $goal -eq 'already-patched' -and
      $browserUse -eq 'already-patched' -and
      $computerUse -eq 'already-patched' -and
      $nodeReplTrustedPaths -eq 'already-patched' -and
      $nodeReplProxyEnv -in @('already-patched', 'not-applicable') -and
      $windowsStoreFallback -in @('already-patched', 'not-requested') -and
      $bundledMarketplaceCopy -eq 'already-patched' -and
      $computerUseSurface -in @('already-patched', 'not-applicable') -and -not $threadAutomationChanged -and -not $toolGateChanged) {
    Write-Log 'asar patch already present'
    return $false
  }

  Write-Log 'repacking app.asar'
  Invoke-NpxAsar 'pack' $extractDir $newAsarPath
  Copy-Item -LiteralPath $newAsarPath -Destination $asarPath -Force
  return $true
}

. (Join-Path $PSScriptRoot 'lib\asar-integrity.ps1')
. (Join-Path $PSScriptRoot 'lib\msix-payload.ps1')

function Get-ManifestPublisher {
  param([string]$WorkPackageRoot)
  $manifestPath = Join-Path $WorkPackageRoot 'AppxManifest.xml'
  [xml]$manifest = Get-Content -Raw -LiteralPath $manifestPath
  return $manifest.Package.Identity.Publisher
}

function Test-CodeSigningCertificate {
  param([object]$Certificate)
  $codeSigningOid = '1.3.6.1.5.5.7.3.3'
  # X509Store returns raw certificates without the Certificate provider's
  # EnhancedKeyUsageList adapter in a fresh shell. Read the signed EKU extension.
  foreach ($extension in @($Certificate.Extensions)) {
    if ($extension -is [Security.Cryptography.X509Certificates.X509EnhancedKeyUsageExtension]) {
      foreach ($usage in $extension.EnhancedKeyUsages) {
        if ($usage.Value -eq $codeSigningOid) { return $true }
      }
    }
  }
  foreach ($usage in @($Certificate.EnhancedKeyUsageList)) {
    $objectId = [string]$usage.ObjectId
    if ([string]::IsNullOrWhiteSpace($objectId)) {
      $objectId = [string]$usage.ObjectId.Value
    }
    if ($objectId -eq $codeSigningOid) {
      return $true
    }
  }
  return $false
}

function Get-OrCreateSigningCertificate {
  param([string]$Publisher)
  # The SDK's Certificate provider can be absent in a clean Windows PowerShell
  # session. Reading the store directly still finds an existing signing key.
  $store = [Security.Cryptography.X509Certificates.X509Store]::new('My', 'CurrentUser')
  try {
    $store.Open([Security.Cryptography.X509Certificates.OpenFlags]::ReadOnly)
    $cert = $store.Certificates |
      Where-Object {
        $_.Subject -eq $Publisher -and
        $_.HasPrivateKey -and
        $_.NotAfter -gt (Get-Date) -and
        (Test-CodeSigningCertificate $_)
      } |
      Sort-Object NotAfter -Descending |
      Select-Object -First 1
  } finally {
    $store.Close()
  }
  if ($cert) {
    Write-Log "using existing signing certificate: $($cert.Thumbprint)"
    return $cert
  }
  Write-Log "creating signing certificate: $Publisher"
  return New-SelfSignedCertificate -Type CodeSigningCert -Subject $Publisher -CertStoreLocation Cert:\CurrentUser\My -NotAfter (Get-Date).AddYears(5)
}

function Trust-SigningCertificate {
  param([System.Security.Cryptography.X509Certificates.X509Certificate2]$Cert)
  $storeTargets = @(
    [pscustomobject]@{ Name = 'Root'; Location = [System.Security.Cryptography.X509Certificates.StoreLocation]::CurrentUser },
    [pscustomobject]@{ Name = 'TrustedPeople'; Location = [System.Security.Cryptography.X509Certificates.StoreLocation]::CurrentUser }
  )
  if (Test-IsAdministrator) {
    $storeTargets += @(
      [pscustomobject]@{ Name = 'Root'; Location = [System.Security.Cryptography.X509Certificates.StoreLocation]::LocalMachine },
      [pscustomobject]@{ Name = 'TrustedPeople'; Location = [System.Security.Cryptography.X509Certificates.StoreLocation]::LocalMachine }
    )
  }

  foreach ($target in $storeTargets) {
    $store = [System.Security.Cryptography.X509Certificates.X509Store]::new($target.Name, $target.Location)
    try {
      $store.Open([System.Security.Cryptography.X509Certificates.OpenFlags]::ReadWrite)
      if (-not ($store.Certificates | Where-Object { $_.Thumbprint -eq $Cert.Thumbprint })) {
        $store.Add($Cert)
      }
    } finally {
      $store.Close()
    }
  }
  Write-Log "trusted signing certificate in CurrentUser Root/TrustedPeople: $($Cert.Thumbprint)"
}

function Invoke-MakeAppxPack {
  param(
    [string]$MakeAppx,
    [string]$WorkPackageRoot,
    [string]$MsixPath
  )
  if (Test-Path -LiteralPath $MsixPath) {
    Remove-Item -LiteralPath $MsixPath -Force
  }
  Write-Log "packing MSIX: $MsixPath"
  # Limit parallel packing memory; retain external resource guards for full builds.
  & $MakeAppx pack /d $WorkPackageRoot /p $MsixPath /o /ml 1610612736
  if ($LASTEXITCODE -ne 0) {
    Fail "makeappx pack failed with exit code $LASTEXITCODE"
  }
}

function Invoke-SignPackage {
  param(
    [string]$SignTool,
    [string]$MsixPath,
    [System.Security.Cryptography.X509Certificates.X509Certificate2]$Cert
  )
  Write-Log 'signing MSIX'
  & $SignTool sign /fd SHA256 /sha1 $Cert.Thumbprint $MsixPath
  if ($LASTEXITCODE -ne 0) {
    Fail "signtool sign failed with exit code $LASTEXITCODE"
  }
}

function Stop-CodexDesktopProcesses {
  param([string]$InstallLocation)
  $targetRoot = if ($InstallLocation) { $InstallLocation.TrimEnd('\') } else { $null }
  $processes = Get-Process -Name 'Codex', 'ChatGPT' -ErrorAction SilentlyContinue | Where-Object {
    $_.Path -and (
      ($targetRoot -and $_.Path.StartsWith($targetRoot, [StringComparison]::OrdinalIgnoreCase)) -or
      $_.Path -like '*\WindowsApps\OpenAI.Codex_*\app\Codex.exe' -or
      $_.Path -like '*\WindowsApps\OpenAI.Codex_*\app\ChatGPT.exe'
    )
  }
  foreach ($p in $processes) {
    Write-Log "stopping Codex package process name=$($p.ProcessName) pid=$($p.Id)"
    Stop-Process -Id $p.Id -Force -ErrorAction SilentlyContinue
  }
}

function Install-PatchedPackage {
  param(
    [string]$MsixPath,
    [string]$PackageFamilyName
  )
  # Authenticode validates the signed block map; it does not prove the ZIP payload
  # matches that map. Reject a damaged package before interrupting a working app.
  $payload = Test-MsixPayload -Path $MsixPath
  Write-Log "MSIX payload verified: files=$($payload.Files) blocks=$($payload.Blocks)"
  $installed = Invoke-TransactionalMsixInstall -MsixPath $MsixPath -PackageName $PackageFamilyName
  Write-Log "installed package: $($installed.PackageFullName)"
  if ($Launch -and -not $NoLaunch) {
    $entry = Get-InstalledAppxApplicationEntry -Package $installed
    $appUserModelId = Start-InstalledAppxPackage -Package $installed
    $desktopProcess = Wait-InstalledAppxDesktopProcess -Executable $entry.Executable -ProcessName $entry.ProcessName -TimeoutSeconds 20

    # A second activation makes an already-running Electron instance surface its window.
    $null = Invoke-InstalledAppxApplicationActivation -AppUserModelId $appUserModelId
    Write-Log "Codex Desktop package process started: $($entry.Executable) pid=$($desktopProcess.Id)"
  }
}

function Find-CodexCli {
  $binRoot = Join-Path $env:LOCALAPPDATA 'OpenAI\Codex\bin'
  if (Test-Path -LiteralPath $binRoot) {
    $hit = Get-ChildItem -LiteralPath $binRoot -Recurse -Filter 'codex.exe' -File -ErrorAction SilentlyContinue |
      Sort-Object LastWriteTime -Descending |
      Select-Object -First 1
    if ($hit) {
      return $hit.FullName
    }
  }

  if (-not [string]::IsNullOrWhiteSpace($script:workApp)) {
    $workCli = Join-Path $script:workApp 'resources\codex.exe'
    if (Test-Path -LiteralPath $workCli -PathType Leaf) {
      return $workCli
    }
  }

  $cmd = Get-Command codex.exe -ErrorAction SilentlyContinue | Select-Object -First 1
  if ($cmd -and $cmd.Source -notlike '*\WindowsApps\OpenAI.Codex_*\app\resources\codex.exe') {
    return $cmd.Source
  }
  return $null
}

function Add-LocalMarketplace {
  param(
    [string]$Source,
    [string]$Name
  )
  if (-not (Test-Path -LiteralPath (Join-Path $Source '.agents\plugins\marketplace.json'))) {
    Fail "local marketplace source does not contain .agents\plugins\marketplace.json: $Source"
  }
  $dest = Join-Path (Join-Path $env:USERPROFILE '.codex\marketplaces') $Name
  New-Item -ItemType Directory -Force -Path (Split-Path -Parent $dest) | Out-Null
  Write-Log "copying local marketplace: $Source -> $dest"
  & robocopy.exe $Source $dest /MIR /R:2 /W:1 /NFL /NDL /NJH /NJS /NP | Out-Null
  if ($LASTEXITCODE -gt 7) {
    Fail "robocopy marketplace failed with exit code $LASTEXITCODE"
  }
  $jsonPath = Join-Path $dest '.agents\plugins\marketplace.json'
  $json = Get-Content -Raw -LiteralPath $jsonPath | ConvertFrom-Json
  $json.name = $Name
  if ($json.metadata -and $json.metadata.displayName -eq 'Codex official') {
    $json.metadata.displayName = 'Codex official local'
  }
  # Set-Content -Encoding UTF8 emits a BOM on PowerShell 5.1 and the Rust JSON parser
  # then rejects the file with "expected value at line 1 column 1".
  [System.IO.File]::WriteAllText(
    $jsonPath,
    ($json | ConvertTo-Json -Depth 100),
    [System.Text.UTF8Encoding]::new($false))
  $codex = Find-CodexCli
  if (-not $codex) {
    Write-Log "codex CLI not found; marketplace copied but not registered: $dest"
    return
  }
  Write-Log "registering local marketplace: $Name"
  & $codex plugin marketplace add $dest
  if ($LASTEXITCODE -ne 0) {
    Write-Log "warning: marketplace registration returned exit code $LASTEXITCODE"
  }
}

function Patch-ChromePluginWindowsRegistryParsing {
  param([string]$WorkApp)

  if ($OnlyModelExperience) { return 'skipped-targeted-model-experience' }
  if ($OnlyComputerUseSurfaceAndProxyEnv) { return 'skipped-targeted-computer-use-surface-and-proxy-env' }
  if ($OnlyNodeReplProxyEnv) { return 'skipped-targeted-node-repl-proxy-env' }
  if ($OnlyComputerUseSurface) {
    return 'skipped-targeted-computer-use-surface'
  }

  $chromePluginRoot = Join-Path $WorkApp 'resources\plugins\openai-bundled\plugins\chrome'
  if (-not (Test-Path -LiteralPath $chromePluginRoot -PathType Container)) {
    return 'not-present'
  }

  $changed = $false
  $genericOld = 'if (match && match[1] === label) return stripRegistryString(match[2]);'
  $genericNew = 'if (match && (valueName == null || match[1] === label)) return stripRegistryString(match[2]);'
  foreach ($relativePath in @('scripts\open-chrome-window.js', 'scripts\installed-browsers.js')) {
    $path = Join-Path $chromePluginRoot $relativePath
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
      continue
    }
    $content = [System.IO.File]::ReadAllText($path, [System.Text.UTF8Encoding]::new($false))
    if ($content.Contains($genericNew)) {
      continue
    }
    if (-not $content.Contains($genericOld)) {
      Write-Log "warning: Chrome registry parser anchor not found: $path"
      continue
    }
    [System.IO.File]::WriteAllText($path, $content.Replace($genericOld, $genericNew), [System.Text.UTF8Encoding]::new($false))
    $changed = $true
  }

  $nativeHostPath = Join-Path $chromePluginRoot 'scripts\check-native-host-manifest.js'
  $diagnosticsPath = Join-Path $chromePluginRoot 'scripts\chromium-browser-diagnostics.mjs'
  if (Test-Path -LiteralPath $nativeHostPath -PathType Leaf) {
    $nativeOld = 'if (match && match[1] === valueName) return stripRegistryString(match[2]);'
    $nativeNew = 'if (match && (valueName === "(Default)" || match[1] === valueName)) return stripRegistryString(match[2]);'
    $nativeContent = [System.IO.File]::ReadAllText($nativeHostPath, [System.Text.UTF8Encoding]::new($false))
    $nativeLocalizedSupported = $nativeContent.Contains('parseWindowsNativeHostRegistryPath(output, registryKey)') -and
      (Test-Path -LiteralPath $diagnosticsPath -PathType Leaf) -and
      ([System.IO.File]::ReadAllText($diagnosticsPath, [System.Text.UTF8Encoding]::new($false))).Contains('export function parseWindowsNativeHostRegistryPath(output, registryKey)')
    if (-not $nativeContent.Contains($nativeNew) -and -not $nativeLocalizedSupported) {
      if ($nativeContent.Contains($nativeOld)) {
        [System.IO.File]::WriteAllText($nativeHostPath, $nativeContent.Replace($nativeOld, $nativeNew), [System.Text.UTF8Encoding]::new($false))
        $changed = $true
      } else {
        Write-Log "warning: Chrome native-host registry parser anchor not found: $nativeHostPath"
      }
    }
  }

  return $(if ($changed) { 'patched' } else { 'already-patched' })
}

function Invoke-FastModeVerification {
  param([string]$StagedApp)
  $codex = Join-Path $StagedApp 'resources\codex.exe'
  if (-not (Test-Path -LiteralPath $codex -PathType Leaf)) {
    Fail 'fast verification requires the CLI from the staged Desktop package'
  }
  Write-Log "fast verification CLI: $codex"

  $node = (Get-RequiredCommand 'node').Source
  $captureDir = Join-Path $env:TEMP ('codex-fast-wire-' + [guid]::NewGuid().ToString('N'))
  New-Item -ItemType Directory -Force -Path $captureDir | Out-Null
  $serverPath = Join-Path $captureDir 'ws-capture-server.cjs'
  $logPath = Join-Path $captureDir 'frames.jsonl'
  $readyPath = $logPath + '.ready'

  $serverSource = @'
const crypto = require("crypto");
const fs = require("fs");
const http = require("http");
const zlib = require("zlib");

const port = Number(process.argv[2]);
const outPath = process.argv[3];

function write(obj) {
  fs.appendFileSync(outPath, JSON.stringify(obj) + "\n");
}

function getServiceTier(text) {
  try {
    const payload = JSON.parse(text);
    if (typeof payload.service_tier === "string") return payload.service_tier;
  } catch {
    // WebSocket payloads can wrap the request JSON, so fall back to a text match.
  }
  const match = String(text).match(/"service_tier"\s*:\s*"([^"]+)"/);
  return match ? match[1] : null;
}

function decodeFrames(buffer) {
  const frames = [];
  let offset = 0;
  while (offset + 2 <= buffer.length) {
    const frameStart = offset;
    const b1 = buffer[offset++];
    const b2 = buffer[offset++];
    const opcode = b1 & 0x0f;
    const masked = (b2 & 0x80) !== 0;
    let length = b2 & 0x7f;
    if (length === 126) {
      if (offset + 2 > buffer.length) return { frames, rest: buffer.subarray(frameStart) };
      length = buffer.readUInt16BE(offset);
      offset += 2;
    } else if (length === 127) {
      if (offset + 8 > buffer.length) return { frames, rest: buffer.subarray(frameStart) };
      const high = buffer.readUInt32BE(offset);
      const low = buffer.readUInt32BE(offset + 4);
      offset += 8;
      length = high * 4294967296 + low;
    }
    let mask;
    if (masked) {
      if (offset + 4 > buffer.length) return { frames, rest: buffer.subarray(frameStart) };
      mask = buffer.subarray(offset, offset + 4);
      offset += 4;
    }
    if (offset + length > buffer.length) return { frames, rest: buffer.subarray(frameStart) };
    const payload = Buffer.from(buffer.subarray(offset, offset + length));
    offset += length;
    if (masked) {
      for (let i = 0; i < payload.length; i += 1) payload[i] ^= mask[i % 4];
    }
    frames.push({ opcode, text: payload.toString("utf8") });
  }
  return { frames, rest: buffer.subarray(offset) };
}

const server = http.createServer((req, res) => {
  if (req.method === "GET" && req.url.startsWith("/v1/models")) {
    write({ kind: "http", method: req.method, url: req.url, service_tier: null });
    const body = JSON.stringify({
      object: "list",
      data: [{ id: "gpt-5.6-sol", object: "model", created: 0, owned_by: "openai" }],
    });
    res.writeHead(200, {
      "Content-Type": "application/json",
      "Content-Length": Buffer.byteLength(body),
    });
    res.end(body);
    return;
  }
  const chunks = [];
  req.on("data", (chunk) => chunks.push(chunk));
  req.on("end", () => {
    let body = Buffer.concat(chunks);
    const encoding = String(req.headers["content-encoding"] || "").toLowerCase();
    try {
      if (encoding.includes("gzip")) body = zlib.gunzipSync(body);
      else if (encoding.includes("deflate")) body = zlib.inflateSync(body);
      else if (encoding.includes("br")) body = zlib.brotliDecompressSync(body);
      else if (encoding.includes("zstd") && zlib.zstdDecompressSync) body = zlib.zstdDecompressSync(body);
    } catch {
      // Keep the raw body if a future client uses an encoding this runtime cannot decode.
    }
    const text = body.toString("utf8");
    const isResponsesRequest = req.url === "/v1/responses" || req.url.startsWith("/v1/responses?");
    write({
      kind: "http",
      method: req.method,
      url: req.url,
      service_tier: isResponsesRequest ? getServiceTier(text) : null,
    });
    const response = Buffer.from(JSON.stringify({ error: { message: "capture complete", type: "invalid_request_error" } }));
    res.writeHead(400, { "Content-Type": "application/json", "Content-Length": response.length });
    res.end(response);
  });
});

server.on("upgrade", (req, socket, head) => {
  const key = req.headers["sec-websocket-key"];
  const accept = crypto
    .createHash("sha1")
    .update(key + "258EAFA5-E914-47DA-95CA-C5AB0DC85B11")
    .digest("base64");
  socket.write([
    "HTTP/1.1 101 Switching Protocols",
    "Upgrade: websocket",
    "Connection: Upgrade",
    `Sec-WebSocket-Accept: ${accept}`,
    "",
    "",
  ].join("\r\n"));
  write({ kind: "upgrade", url: req.url });
  let pending = Buffer.from(head || []);
  function consume(chunk) {
    if (chunk.length > 0) pending = Buffer.concat([pending, chunk]);
    const decoded = decodeFrames(pending);
    pending = Buffer.from(decoded.rest);
    for (const frame of decoded.frames) {
      if (frame.opcode === 1) {
        const isResponsesRequest = req.url === "/v1/responses" || req.url.startsWith("/v1/responses?");
        write({ kind: "frame", url: req.url, service_tier: isResponsesRequest ? getServiceTier(frame.text) : null });
      }
      if (frame.opcode === 8) socket.destroy();
    }
  }
  if (pending.length > 0) consume(Buffer.alloc(0));
  socket.on("data", consume);
  setTimeout(() => socket.destroy(), 8000);
});

server.listen(port, "127.0.0.1", () => {
  fs.writeFileSync(outPath + ".ready", "ready");
});

setTimeout(() => server.close(() => process.exit(0)), 45000).unref();
'@

  Set-Content -LiteralPath $serverPath -Value $serverSource -Encoding ASCII
  $verificationCodexHome = Join-Path $captureDir 'codex-home'
  New-Item -ItemType Directory -Force -Path $verificationCodexHome | Out-Null
  $port = Get-Random -Minimum 41000 -Maximum 49000
  $server = Start-Process -FilePath $node -ArgumentList @($serverPath, [string]$port, $logPath) -PassThru -WindowStyle Hidden
  $codexJob = $null

  try {
    $deadline = (Get-Date).AddSeconds(8)
    while (-not (Test-Path -LiteralPath $readyPath)) {
      if ($server.HasExited) {
        Fail 'fast verification capture server exited before it became ready'
      }
      if ((Get-Date) -gt $deadline) {
        Fail 'fast verification capture server did not become ready'
      }
      Start-Sleep -Milliseconds 100
    }

    Write-Log 'verifying Fast Mode by capturing Codex wire request service_tier'
    $providerId = 'codex-fast-wire'
    $providerNameConfig = 'model_providers.' + $providerId + '.name="Codex Fast Wire Capture"'
    $baseUrlConfig = 'model_providers.' + $providerId + '.base_url="http://127.0.0.1:' + $port + '/v1"'
    $wireApiConfig = 'model_providers.' + $providerId + '.wire_api="responses"'
    $providerEnvKeyConfig = 'model_providers.' + $providerId + '.env_key="OPENAI_API_KEY"'
    $providerConfig = 'model_provider="' + $providerId + '"'
    $startVerificationJob = {
      param(
        [ValidateSet('exec', 'app-server')]
        [string]$Mode,
        [string]$OutputPath
      )

      Start-Job -ScriptBlock {
        param(
          [string]$CodexPath,
          [string]$ProviderConfig,
          [string]$ProviderNameConfig,
          [string]$BaseUrlConfig,
          [string]$WireApiConfig,
          [string]$ProviderEnvKeyConfig,
          [string]$VerificationCodexHome,
          [string]$Mode,
          [string]$OutputPath
        )
        $env:CODEX_HOME = $VerificationCodexHome
        $env:OPENAI_API_KEY = 'codex-fast-wire-verification'
        if ($Mode -eq 'app-server') {
          & $CodexPath debug app-server send-message-v2 'wire capture only' 2>&1 |
            Out-File -LiteralPath $OutputPath -Encoding utf8
        } else {
          & $CodexPath exec --ignore-user-config --ephemeral --json --skip-git-repo-check -c $ProviderConfig -c $ProviderNameConfig -c $BaseUrlConfig -c $WireApiConfig -c $ProviderEnvKeyConfig -c 'service_tier="fast"' -c 'model_reasoning_effort="low"' -c 'model="gpt-5.6-sol"' -c 'features.enable_request_compression=false' 'wire capture only' 2>&1 |
            Out-File -LiteralPath $OutputPath -Encoding utf8
        }
      } -ArgumentList $codex, $providerConfig, $providerNameConfig, $baseUrlConfig, $wireApiConfig, $providerEnvKeyConfig, $verificationCodexHome, $Mode, $OutputPath
    }

    $waitForWireTier = {
      param(
        [object]$Job,
        [int]$TimeoutSeconds
      )

      $deadline = (Get-Date).AddSeconds($TimeoutSeconds)
      while ((Get-Date) -lt $deadline) {
        Start-Sleep -Milliseconds 200
        if (Test-Path -LiteralPath $logPath) {
          foreach ($line in (Get-Content -LiteralPath $logPath)) {
            try {
              $entry = $line | ConvertFrom-Json -ErrorAction Stop
            } catch {
              continue
            }
            if ($entry.kind -notin @('frame', 'http')) {
              continue
            }
            if ([string]$entry.url -notmatch '^/v1/responses(?:\?|$)') {
              continue
            }
            if (-not [string]::IsNullOrWhiteSpace([string]$entry.service_tier)) {
              return [string]$entry.service_tier
            }
          }
        }
        if ($Job.State -in @('Completed', 'Failed', 'Stopped')) {
          Start-Sleep -Milliseconds 300
          break
        }
      }
      return $null
    }

    $verificationMode = 'exec'
    $execOutputPath = Join-Path $captureDir 'codex-exec.log'
    $codexJob = & $startVerificationJob $verificationMode $execOutputPath
    $wireTier = & $waitForWireTier $codexJob 12

    if (-not $wireTier) {
      $execState = [string]$codexJob.State
      if ($codexJob.State -eq 'Running') {
        Stop-Job -Job $codexJob -ErrorAction SilentlyContinue
      }
      Remove-Job -Job $codexJob -Force -ErrorAction SilentlyContinue

      $verificationMode = 'app-server'
      $appServerOutputPath = Join-Path $captureDir 'app-server.log'
      $appServerConfigPath = Join-Path $verificationCodexHome 'config.toml'
      $appServerConfig = @"
model_provider = "$providerId"
service_tier = "fast"
model_reasoning_effort = "low"
model = "gpt-5.6-sol"

[features]
enable_request_compression = false

[model_providers.$providerId]
name = "Codex Fast Wire Capture"
base_url = "http://127.0.0.1:$port/v1"
wire_api = "responses"
env_key = "OPENAI_API_KEY"
"@
      [System.IO.File]::WriteAllText($appServerConfigPath, $appServerConfig.TrimStart(), [System.Text.UTF8Encoding]::new($false))
      Write-Log "warning: codex exec fast verification produced no wire request (state=$execState); trying app-server fallback"
      $codexJob = & $startVerificationJob $verificationMode $appServerOutputPath
      $wireTier = & $waitForWireTier $codexJob 25
    }

    if ($codexJob -and $codexJob.State -eq 'Running') {
      Wait-Job -Job $codexJob -Timeout 5 | Out-Null
    }
    if ($verificationMode -eq 'app-server') {
      $appServerOutput = if (Test-Path -LiteralPath $appServerOutputPath) {
        Get-Content -Raw -LiteralPath $appServerOutputPath
      } else {
        ''
      }
      $threadTierMatches = [regex]::Matches($appServerOutput, '(?i)(?:\\?["'']?(?:serviceTier|service_tier)\\?["'']?)\s*[:=]\s*\\?["'']?(?<tier>[A-Za-z0-9_-]+)')
      $threadTiers = @($threadTierMatches | ForEach-Object { $_.Groups['tier'].Value } | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
      $threadTier = $threadTiers | Where-Object { $_ -eq 'priority' } | Select-Object -First 1
      if (-not $threadTier) {
        $observedTiers = if ($threadTiers.Count -gt 0) { $threadTiers -join ',' } else { '<none>' }
        Fail "fast verification app-server fallback did not report thread/start serviceTier=priority (observed=$observedTiers)"
      }
      Write-Log 'fast verification fallback: thread/start serviceTier=priority (app-server)'
    }
    if (-not $wireTier) {
      Fail 'fast verification did not find service_tier in the captured request'
    }
    if ($wireTier -eq 'priority') {
      Write-Log 'fast verification: request wire service_tier=priority (Codex Fast Mode)'
    } elseif ($wireTier -eq 'fast') {
      Write-Log 'fast verification: request wire service_tier=fast'
    } else {
      Fail "fast verification captured unexpected service_tier=$wireTier"
    }

    if ($KeepWorkDir) {
      Write-Log "fast verification capture kept at: $captureDir"
    }
  } finally {
    if ($codexJob -and $codexJob.State -eq 'Running') {
      Stop-Job -Job $codexJob -ErrorAction SilentlyContinue
    }
    if ($codexJob) {
      Remove-Job -Job $codexJob -Force -ErrorAction SilentlyContinue
    }
    if ($server -and -not $server.HasExited) {
      Stop-Process -Id $server.Id -Force -ErrorAction SilentlyContinue
    }
    if (-not $KeepWorkDir -and (Test-Path -LiteralPath $captureDir)) {
      Remove-Item -LiteralPath $captureDir -Recurse -Force -ErrorAction SilentlyContinue
    }
  }
}

function Cleanup-WindowsSdk {
  $nugetTempRoot = Join-Path $env:TEMP 'codex-windows-sdk-buildtools'
  if ($script:InstalledWindowsSdkViaNuGet -and (Test-Path -LiteralPath $nugetTempRoot)) {
    Write-Log "cleanup NuGet Windows SDK BuildTools cache: $nugetTempRoot"
    Remove-Item -LiteralPath $nugetTempRoot -Recurse -Force -ErrorAction SilentlyContinue
  }

  if ($script:InstalledWindowsSdkViaWinget) {
    $winget = Get-Command winget.exe -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($winget) {
      Write-Log 'uninstalling Windows SDK via winget'
      try {
        Invoke-ProcessWithTimeout `
          -FilePath $winget.Source `
          -ArgumentList @('uninstall', '--id', 'Microsoft.WindowsSDK.10.0.26100', '-e', '--source', 'winget', '--accept-source-agreements') `
          -TimeoutSeconds $WindowsSdkInstallTimeoutSeconds `
          -Description 'winget Windows SDK uninstall'
      } catch {
        Write-Log "warning: winget Windows SDK uninstall failed: $($_.Exception.Message)"
      }
    }
  }

  $temp = Join-Path $env:TEMP 'windowssdk'
  if (Test-Path -LiteralPath $temp) {
    Remove-Item -LiteralPath $temp -Recurse -Force -ErrorAction SilentlyContinue
  }
}

Assert-ComputerUseSurfaceOptions
$OutputRoot = Resolve-OutputRoot -Candidate $OutputRoot -WasExplicit $OutputRootWasExplicit
$sourceApp = Find-CodexAppPath
$sourcePackageRoot = Get-PackageRoot $sourceApp
if ($OnlyProviderRouting -or $WithProviderRouting) {
  [xml]$sourceManifest = Get-Content -LiteralPath (Join-Path $sourcePackageRoot 'AppxManifest.xml') -Raw
  $identity = $sourceManifest.Package.Identity
  if ($identity.Name -cne 'OpenAI.Codex' -or $identity.ProcessorArchitecture -ine 'x64') { Fail 'Unexpected routing package identity' }
  $routingProfile = ([version]$identity.Version).ToString(3) + '.0'
}
$packageShortId = Get-PackageShortId $sourcePackageRoot
if ($OnlyProviderRouting) { $packageShortId += '-routing' }
if ($WithProviderRouting) { $packageShortId += '_combined' }
$workRoot = Join-Path $OutputRoot $packageShortId
$workPackageRoot = Join-Path $workRoot 'package'
$workApp = Join-Path $workPackageRoot 'app'
$artifactsDir = Join-Path $workRoot 'artifacts'
$tempWorkRoot = if ([string]::IsNullOrWhiteSpace($AsarWorkRoot)) {
  Join-Path $env:TEMP 'codex-msix-work'
} else {
  [IO.Path]::GetFullPath($AsarWorkRoot)
}
$tempWork = Join-Path $tempWorkRoot ('w-' + [guid]::NewGuid().ToString('N').Substring(0, 16))
$msixPath = Join-Path $artifactsDir ($packageShortId + '_patched.msix')

Write-Log "source app: $sourceApp"
Write-Log "source package: $sourcePackageRoot"
Write-Log "output root: $workRoot"

if ($AddLocalPluginMarketplace) {
  Add-LocalMarketplace $LocalPluginMarketplaceSource $LocalPluginMarketplaceName
}

New-Item -ItemType Directory -Force -Path $artifactsDir | Out-Null
New-Item -ItemType Directory -Force -Path $tempWork | Out-Null

try {
  # Resolve packaging tools before copying and patching a large package tree.
  if (-not $DryRun) {
    $makeappx = Require-WindowsSdkTool 'makeappx.exe'
    $signtool = Require-WindowsSdkTool 'signtool.exe'
  }
  $archiveRecord = Join-Path $artifactsDir 'desktop-archives.sha256'
  $sourceArchiveHashes = Copy-PackageLayout $sourcePackageRoot $workPackageRoot $archiveRecord
  Remove-OldPackageArtifacts $workPackageRoot

  $chromeRegistryParsing = if ($OnlyProviderRouting) { 'skipped-targeted-provider-routing' } elseif ($OnlyProjectArchiveState) { 'skipped-targeted-project-archive-state' } elseif ($OnlyThreadAutomations) { 'skipped-targeted-thread-automations' } else { Patch-ChromePluginWindowsRegistryParsing $workApp }
  Write-Log "Chrome localized registry parsing patch result: $chromeRegistryParsing"

  # Validate the runtime inside the package copy before it can enter an MSIX.
  if (-not ($OnlyBundledMarketplaceCopy -or $OnlyComputerUseSurface -or $OnlyNodeReplProxyEnv -or $OnlyComputerUseSurfaceAndProxyEnv -or $OnlyModelExperience -or $OnlyProjectArchiveState -or $OnlyThreadAutomations -or $OnlyProviderRouting)) {
    $stagedNodeModules = Join-Path $workApp 'resources\cua_node\bin\node_modules'
    $entryInstructions = Repair-WindowsCuaEntryInstructions -NodeModulesRoot $stagedNodeModules
    Write-Log "Windows CUA entry instructions patch result: $entryInstructions"
    $stagedHelper = Join-Path $stagedNodeModules '@oai\sky\bin\windows\codex-computer-use.exe'
    $helperPatch = Repair-StagedWindowsComputerUseHelper `
      -HelperPath $stagedHelper `
      -PatcherPath (Join-Path $PSScriptRoot 'patch-computer-use-helper-win10.ps1') `
      -BackupRoot (Join-Path $tempWork 'helper-backup') `
      -PatchRequested:$PatchWindows10ScreenshotHelper
    Write-Log "staged Windows 10 helper patch result: $helperPatch"
  }

  $patched = Invoke-PatchAppAsar $workApp $sourceApp $tempWork
  $asar = Join-Path $workApp 'resources\app.asar'
  if ($WithProviderRouting) {
    $routingOutput = Join-Path $tempWork 'routing'
    $nodePath = (Get-RequiredCommand 'node').Source
    $routingScript = Join-Path $PSScriptRoot 'patch-provider-routing.cjs'
    $raw = Invoke-NodePatcher $nodePath $routingScript @($asar, $routingOutput, $routingProfile)
    $result = $raw | ConvertFrom-Json
    Write-Log "Provider routing patch result: $raw"
    if ($result.profile -cne $routingProfile) { Fail 'Routing candidate version changed' }
    if ($result.status -ceq 'patched' -and @($result.archives).Count -eq 2) {
      foreach ($name in @('app.asar','webview.asar')) {
        Copy-Item -LiteralPath (Join-Path $routingOutput $name) -Destination (Join-Path $workApp "resources\$name") -Force
      }
    } elseif ($result.status -cne 'already-patched') { Fail 'Incomplete routing output' }
    $readback = (Invoke-NodePatcher $nodePath $routingScript @('--inspect', $asar)) | ConvertFrom-Json
    if ($readback.from -cne 'current' -or $readback.profile -cne $routingProfile -or $readback.modules -ne 6) { Fail 'Combined routing readback failed' }
    $webview = Join-Path $workApp 'resources\webview.asar'
    $replay = Invoke-NodePatcher $nodePath (Join-Path $PSScriptRoot 'verify-desktop-fast.cjs') @($routingProfile, $webview)
    Write-Log "Combined Desktop Fast replay: $replay"
    if ($DryRun) {
      Update-ElectronAsarIntegrity $workApp
      Assert-AsarIntegrityConsistent -ExePath (Join-Path $workApp 'ChatGPT.exe') -AppRoot $workApp
      Write-Log 'Combined preview checked the integrity host and both candidate archives. No install.'
    }
  }
  if ($DryRun) {
    # Surface integrity-host detection during a dry run so an unrecognized table format is
    # reported before anyone repacks a package that cannot start.
    Test-AsarIntegrityTargets $workApp | Out-Null
  }
  if (-not $DryRun) {
    Write-Log "app.asar header sha256: $(Get-AsarHeaderSha256 $asar)"
    Update-ElectronAsarIntegrity $workApp

    $publisher = Get-ManifestPublisher $workPackageRoot
    $cert = Get-OrCreateSigningCertificate $publisher
    Trust-SigningCertificate $cert
    $updateVersion = Set-MsixUpdateVersion -ManifestPath (Join-Path $workPackageRoot 'AppxManifest.xml')
    Write-Log "transactional update package version: $updateVersion"
    Invoke-MakeAppxPack $makeappx $workPackageRoot $msixPath
    Invoke-SignPackage $signtool $msixPath $cert
    Save-DesktopArchiveRecord -Path $archiveRecord -Original $sourceArchiveHashes -DestinationRoot $workPackageRoot
    Write-Log "patched MSIX: $msixPath"

    if ($Install) {
      Install-PatchedPackage $msixPath 'OpenAI.Codex'
    }
  }

  if ($VerifyFastModeRequest) {
    Invoke-FastModeVerification $workApp
  }

  if ($CleanupWindowsSdkAfterInstall) {
    Cleanup-WindowsSdk
  }

  if ($CleanupAfter -and (Test-Path -LiteralPath $workRoot)) {
    Write-Log "cleanup build root: $workRoot"
    Remove-DirectoryRobust -Path $workRoot -RequiredRoot $OutputRoot -BestEffort
  }

  Write-Log 'done'
} finally {
  if ($KeepWorkDir) {
    Write-Log "keeping workdir: $tempWork"
  } elseif (Test-Path -LiteralPath $tempWork) {
    Remove-DirectoryRobust -Path $tempWork -RequiredRoot $tempWorkRoot -BestEffort
  }
}

# Native tools such as robocopy use nonzero success codes. Do not leak one after a successful script run.
$global:LASTEXITCODE = 0
