[CmdletBinding(SupportsShouldProcess = $true)]
param(
  [switch]$ResumePreparedBuild,
  [string]$PreparedOutputRoot,
  [string]$PreparedTranscriptPath,
  [string]$ExpectedPatchSourcePackageFullName,
  [string]$ExpectedPatchSourcePackageInstallLocation,
  [string[]]$CustomModels,
  [string]$DataRoot,
  [switch]$KeepArtifacts
)

$ErrorActionPreference = 'Stop'
$runner = Join-Path $PSScriptRoot 'repatch-model-experience-recoverable.ps1'
. (Join-Path $PSScriptRoot 'lib\repair-storage.ps1')
. (Join-Path $PSScriptRoot 'lib\post-update-readiness.ps1')
. (Join-Path $PSScriptRoot 'lib\appx-launch.ps1')

function Assert-LocalDirectory {
  param([string]$Path, [switch]$Create)
  return Assert-RepairLocalDirectory -Path $Path -Create:$Create
}

if (-not (Test-Path -LiteralPath $runner -PathType Leaf)) { throw "Recoverable runner not found: $runner" }
foreach ($scope in @('Process', 'User', 'Machine')) {
  if ([Environment]::GetEnvironmentVariable('CODEX_HOME', $scope)) {
    throw "CODEX_HOME is set at $scope scope; refusing to target an isolated CLI home."
  }
}

$identity = [Security.Principal.WindowsIdentity]::GetCurrent()
$package = Get-AppxPackage -Name OpenAI.Codex -ErrorAction Stop |
  Sort-Object Version -Descending |
  Select-Object -First 1
if (-not $package) { throw 'The current-user Codex MSIX package is unavailable.' }

$patchSourcePackage = $package
if ($ExpectedPatchSourcePackageFullName) {
  $allUserPackages = @(Get-AppxPackage -Name OpenAI.Codex -AllUsers -ErrorAction Stop |
    Where-Object { $_.PackageFullName -ceq $ExpectedPatchSourcePackageFullName })
  if ($allUserPackages.Count -eq 1) {
    $patchSourcePackage = $allUserPackages[0]
    $currentSid = $identity.User.Value
    $sourceRegistration = @($patchSourcePackage.PackageUserInformation | Where-Object {
      $securityId = $_.UserSecurityId
      $sid = if ($securityId.PSObject.Properties['Sid']) { [string]$securityId.Sid }
        elseif ($securityId.PSObject.Properties['Value']) { [string]$securityId.Value }
        else { [string]$securityId }
      ($sid -eq 'S-1-5-18' -and [string]$_.InstallState -eq 'Staged') -or
        ($sid -eq $currentSid -and [string]$_.InstallState -in @('Installed', 'Staged'))
    })
    $srcVer = [version]$patchSourcePackage.Version
    $regVer = [version]$package.Version
    $sameMajorMinorBuild = ($srcVer.Major -eq $regVer.Major -and $srcVer.Minor -eq $regVer.Minor -and $srcVer.Build -eq $regVer.Build)
    if ($sourceRegistration.Count -ne 1 -or ($srcVer -le $regVer -and -not $sameMajorMinorBuild)) {
      throw 'The explicit patch source must be a higher-version or same-build package registered to this user or staged for SYSTEM.'
    }
  } elseif ($ExpectedPatchSourcePackageInstallLocation -and
      (Test-Path -LiteralPath (Join-Path $ExpectedPatchSourcePackageInstallLocation 'AppxManifest.xml') -PathType Leaf)) {
    [xml]$srcManifest = Get-Content -LiteralPath (Join-Path $ExpectedPatchSourcePackageInstallLocation 'AppxManifest.xml') -Raw
    $srcId = $srcManifest.Package.Identity
    $srcVer = [version]$srcId.Version
    $regVer = [version]$package.Version
    $sameMajorMinorBuild = ($srcVer.Major -eq $regVer.Major -and $srcVer.Minor -eq $regVer.Minor -and $srcVer.Build -eq $regVer.Build)
    if ($srcId.Name -cne 'OpenAI.Codex' -or $srcId.Publisher -cne $package.Publisher -or
        ($srcVer -le $regVer -and -not $sameMajorMinorBuild)) {
      throw 'The explicit patch source directory manifest does not match OpenAI.Codex or is older than the registered build.'
    }
    $patchSourcePackage = [pscustomobject]@{
      PackageFullName = $ExpectedPatchSourcePackageFullName
      Version = [string]$srcVer
      InstallLocation = $ExpectedPatchSourcePackageInstallLocation
      Publisher = [string]$srcId.Publisher
    }
  } else {
    throw "Expected exactly one all-user patch source or valid source directory: $ExpectedPatchSourcePackageFullName"
  }
  if (-not (Test-Path -LiteralPath (Join-Path $patchSourcePackage.InstallLocation 'app') -PathType Container)) {
    throw 'The explicit patch source package has no accessible app directory.'
  }
}

$configuredDataRoot = if ($DataRoot) { $DataRoot } else { $env:CODEX_WINDOWS_REPAIR_DATA_ROOT }
if ($ResumePreparedBuild -and $PreparedOutputRoot) {
  $preparedDataRoot = Get-RepairDataRootFromRunPath $PreparedOutputRoot
  if ($DataRoot -and (Get-RepairStorageLayout $DataRoot).DataRoot -ine $preparedDataRoot) {
    throw 'Prepared output does not belong to the explicitly configured data root.'
  }
  $configuredDataRoot = $preparedDataRoot
}
$storage = Get-RepairStorageLayout -DataRoot $configuredDataRoot
$dataRoot = $storage.DataRoot
$runRoot = $storage.RunRoot
$logRoot = $storage.LogRoot
$knownLogs = @((Get-RepairKnownDataRoots -DataRoot $dataRoot) | ForEach-Object { Join-Path $_ 'model-experience-repair-logs' })
$transaction = Get-PostUpdateTransaction -LogRoot $knownLogs -StatusScript (Join-Path $PSScriptRoot 'get-model-experience-repair-status.ps1')
if ($transaction -and $transaction.Assessment.Status -in @('installer-running', 'installer-status-unknown', 'different-user',
    'installed-needs-verification', 'verified-cleanup-needed')) {
  throw "An existing repair requires attention instead of a new installer: $($transaction.Assessment.Status); state=$($transaction.StatePath)"
}
if (-not $PSBoundParameters.ContainsKey('CustomModels')) {
  $CustomModels = @((Get-RepairModelInventory).customModels)
  Write-Host "Selected $($CustomModels.Count) repair model IDs from the active catalog."
}
if (@($CustomModels).Count -eq 0) { throw 'CustomModels must not be empty.' }

$sessionId = (Get-Process -Id $PID -ErrorAction Stop).SessionId
$sid = $identity.User.Value
$null = Assert-RepairLocalDirectory -Path $dataRoot -AllowMissing
$suffix = (Get-Date -Format 'yyyyMMdd-HHmmss') + '-' + [guid]::NewGuid().ToString('N')
$outputRoot = Join-Path $runRoot $suffix
if ($ResumePreparedBuild) {
  if (-not $PreparedOutputRoot -or -not $PreparedTranscriptPath) {
    throw 'ResumePreparedBuild requires both PreparedOutputRoot and PreparedTranscriptPath.'
  }
  $outputRoot = [IO.Path]::GetFullPath($PreparedOutputRoot)
  if ((Split-Path -Parent $outputRoot) -ine [IO.Path]::GetFullPath($runRoot).TrimEnd('\')) {
    throw "Prepared output must be a direct child of $($runRoot): $outputRoot"
  }
  $null = Assert-LocalDirectory -Path $outputRoot
  $PreparedTranscriptPath = [IO.Path]::GetFullPath($PreparedTranscriptPath)
  if ((Split-Path -Parent $PreparedTranscriptPath) -ine [IO.Path]::GetFullPath($logRoot).TrimEnd('\')) {
    throw "Prepared transcript must be a direct child of $($logRoot)."
  }
  $preparedTranscriptItem = Get-Item -LiteralPath $PreparedTranscriptPath -Force -ErrorAction Stop
  if ($preparedTranscriptItem.PSIsContainer -or ($preparedTranscriptItem.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
    throw 'Prepared transcript must be an ordinary file.'
  }
} elseif ($PreparedOutputRoot -or $PreparedTranscriptPath) {
  throw 'PreparedOutputRoot and PreparedTranscriptPath require ResumePreparedBuild.'
}
$transcriptPath = Join-Path $logRoot ($suffix + '.transcript.txt')
if (-not $ResumePreparedBuild -and (Test-Path -LiteralPath $outputRoot)) { throw "Repair output root already exists: $outputRoot" }
if (Test-Path -LiteralPath $transcriptPath) { throw "Repair transcript already exists: $transcriptPath" }

$payload = [ordered]@{
  Runner = $runner
  DataRoot = $dataRoot
  KeepArtifacts = [bool]$KeepArtifacts
  OutputRoot = $outputRoot
  TranscriptPath = $transcriptPath
  ExpectedUserSid = $sid
  ExpectedSessionId = $sessionId
  ExpectedPackageFullName = $package.PackageFullName
  ExpectedPatchSourcePackageFullName = $patchSourcePackage.PackageFullName
  ExpectedPatchSourcePackageInstallLocation = $patchSourcePackage.InstallLocation
  ResumePreparedBuild = [bool]$ResumePreparedBuild
  PreparedTranscriptPath = if ($ResumePreparedBuild) { $PreparedTranscriptPath } else { $null }
  CustomModels = @($CustomModels)
}
$payloadBase64 = [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes(($payload | ConvertTo-Json -Depth 5 -Compress)))
$bootstrap = @'
$payloadJson = [Text.Encoding]::UTF8.GetString([Convert]::FromBase64String('__PAYLOAD__'))
$payload = $payloadJson | ConvertFrom-Json
& $payload.Runner `
  -DataRoot $payload.DataRoot `
  -KeepArtifacts:([bool]$payload.KeepArtifacts) `
  -OutputRoot $payload.OutputRoot `
  -TranscriptPath $payload.TranscriptPath `
  -ExpectedUserSid $payload.ExpectedUserSid `
  -ExpectedSessionId ([int]$payload.ExpectedSessionId) `
  -ExpectedPackageFullName $payload.ExpectedPackageFullName `
  -ExpectedPatchSourcePackageFullName $payload.ExpectedPatchSourcePackageFullName `
  -ExpectedPatchSourcePackageInstallLocation $payload.ExpectedPatchSourcePackageInstallLocation `
  -ResumePreparedBuild:([bool]$payload.ResumePreparedBuild) `
  -PreparedTranscriptPath $payload.PreparedTranscriptPath `
  -CustomModels @($payload.CustomModels)
exit $LASTEXITCODE
'@
$bootstrap = $bootstrap.Replace('__PAYLOAD__', $payloadBase64)
$bootstrapTokens = $null
$bootstrapErrors = $null
$null = [Management.Automation.Language.Parser]::ParseInput($bootstrap, [ref]$bootstrapTokens, [ref]$bootstrapErrors)
if ($bootstrapErrors.Count -gt 0) {
  throw "Generated elevated bootstrap failed PowerShell parsing: $($bootstrapErrors[0].Message)"
}
$encodedCommand = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($bootstrap))
$powershellExe = Get-AppxNativePowerShellPath
$workerCommandLine = '"' + $powershellExe + '" -NoProfile -ExecutionPolicy RemoteSigned -EncodedCommand ' + $encodedCommand
$launchResultPath = $transcriptPath + '.launch.json'
$workerLauncher = @'
$commandLine = '__WORKER_COMMAND__'
$currentDirectory = '__CURRENT_DIRECTORY__'
$resultPath = '__RESULT_PATH__'
$processClass = [wmiclass]'Win32_Process'
$startup = ([wmiclass]'Win32_ProcessStartup').CreateInstance()
$startup.ShowWindow = 0
$result = $processClass.Create($commandLine, $currentDirectory, $startup)
if ($result.ReturnValue -ne 0 -or $result.ProcessId -le 0) { throw "WMI independent installer launch failed: $($result.ReturnValue)" }
$process = Get-CimInstance Win32_Process -Filter "ProcessId=$($result.ProcessId)" -ErrorAction Stop
$parent = Get-CimInstance Win32_Process -Filter "ProcessId=$($process.ParentProcessId)" -ErrorAction Stop
if ($process.ExecutablePath -ine '__POWERSHELL_EXE__' -or $process.SessionId -ne '__SESSION_ID__' -or $parent.Name -ine 'WmiPrvSE.exe') {
  Stop-Process -Id $result.ProcessId -Force -ErrorAction SilentlyContinue
  throw 'WMI installer process identity, session, or independent parent check failed.'
}
@{ pid = [int]$result.ProcessId; parent = [string]$parent.Name; sessionId = [int]$process.SessionId; startedUtc = [DateTime]::UtcNow.ToString('o') } |
  ConvertTo-Json | Set-Content -LiteralPath $resultPath -Encoding UTF8
'@
$workerLauncher = $workerLauncher.Replace('__WORKER_COMMAND__', $workerCommandLine.Replace("'", "''"))
$workerLauncher = $workerLauncher.Replace('__CURRENT_DIRECTORY__', $dataRoot.Replace("'", "''"))
$workerLauncher = $workerLauncher.Replace('__RESULT_PATH__', $launchResultPath.Replace("'", "''"))
$workerLauncher = $workerLauncher.Replace('__POWERSHELL_EXE__', $powershellExe.Replace("'", "''"))
$workerLauncher = $workerLauncher.Replace('__SESSION_ID__', [string]$sessionId)
$launcherEncodedCommand = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($workerLauncher))
$arguments = @('-NoProfile', '-ExecutionPolicy', 'RemoteSigned', '-EncodedCommand', $launcherEncodedCommand)

Write-Host "Registered package: $($package.PackageFullName)"
Write-Host "Patch source package: $($patchSourcePackage.PackageFullName)"
Write-Host "Installer identity: $($identity.Name); session=$sessionId"
if ($ResumePreparedBuild) {
  Write-Host "Resuming verified prepared build: $outputRoot"
  Write-Host "Prepared patch transcript: $PreparedTranscriptPath"
} else {
  Write-Host "Recovery and build root: $outputRoot"
}
Write-Host "Transcript: $transcriptPath"
Write-Host "Deployment state (written after installer identity checks): $transcriptPath.state.json"
Write-Host 'The launcher requests normal Windows UAC consent, then WMI starts the deployment worker independently of the Desktop process tree.'

if ($PSCmdlet.ShouldProcess($package.PackageFullName, 'Start independent elevated recoverable Model Experience repair')) {
  $null = Assert-LocalDirectory -Path $dataRoot -Create
  $null = Assert-LocalDirectory -Path $runRoot -Create
  $null = Assert-LocalDirectory -Path $logRoot -Create
  if (Test-Path -LiteralPath $launchResultPath) { throw "Installer launch checkpoint already exists: $launchResultPath" }
  $principal = [Security.Principal.WindowsPrincipal]::new($identity)
  if ($principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    & ([scriptblock]::Create($workerLauncher))
    if ($LASTEXITCODE -ne 0) { throw "Elevated WMI worker bootstrap failed with exit code $LASTEXITCODE" }
  } else {
    try {
      $process = Start-Process -FilePath $powershellExe -Verb RunAs -ArgumentList $arguments -WindowStyle Hidden -PassThru -ErrorAction Stop
    } catch {
      throw "UAC did not authorize the external repair process; Codex was not closed or changed. $($_.Exception.Message)"
    }
  }
  $deadline = (Get-Date).AddSeconds(15)
  while (-not (Test-Path -LiteralPath $launchResultPath) -and (Get-Date) -lt $deadline) { Start-Sleep -Milliseconds 200 }
  if (-not (Test-Path -LiteralPath $launchResultPath -PathType Leaf)) {
    throw "Elevated independent-worker launch has no checkpoint; no package shutdown was started. Check $transcriptPath"
  }
  $launch = Get-Content -LiteralPath $launchResultPath -Raw | ConvertFrom-Json
  if ([int]$launch.pid -le 0 -or $launch.parent -cne 'WmiPrvSE.exe' -or [int]$launch.sessionId -ne $sessionId) {
    throw "Independent installer launch checkpoint failed validation: $launchResultPath"
  }
  Write-Host "Independent elevated installer started: pid=$($launch.pid); parent=$($launch.parent); session=$($launch.sessionId)"
  Write-Host "Launch checkpoint: $launchResultPath"
  Write-Host "Inspect transcript and retained recovery artifacts after Codex relaunch: $transcriptPath"
}
