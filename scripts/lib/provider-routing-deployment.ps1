[CmdletBinding()]
param([string]$LaunchRun,[string]$LaunchId,[string]$LaunchHash,[switch]$LaunchInstall)

# Provider-only deployment. Prepare as the Desktop user. Only the verified
# installer may close the current app and perform the transactional update.
function New-ProviderRunDirectory([string]$Path) {
  $null=Assert-RepairLocalDirectory -Path (Split-Path -Parent $Path) -Create
  $null=New-Item -Path $Path -ItemType Directory -ErrorAction Stop
  $sid=[Security.Principal.WindowsIdentity]::GetCurrent().User
  $acl=New-Object System.Security.AccessControl.DirectorySecurity
  $acl.SetAccessRuleProtection($true,$false)
  foreach($owner in @($sid,[Security.Principal.SecurityIdentifier]::new('S-1-5-18'),[Security.Principal.SecurityIdentifier]::new('S-1-5-32-544'))){
    $acl.AddAccessRule([Security.AccessControl.FileSystemAccessRule]::new($owner,'FullControl','ContainerInherit,ObjectInherit','None','Allow'))
  }
  Set-Acl -LiteralPath $Path -AclObject $acl
  if(!(Get-Acl -LiteralPath $Path).AreAccessRulesProtected){throw 'Cannot protect the private run directory'}
}
function New-ProviderStateSnapshot {
  param([Parameter(Mandatory=$true)][string]$Run, [string]$Desktop=(Join-Path $env:USERPROFILE '.codex'))
  if(!(Get-Acl -LiteralPath $Run).AreAccessRulesProtected){throw 'Run directory must be private'}
  $scripts=Split-Path -Parent $PSScriptRoot
  $ps=Join-Path $env:WINDIR 'System32\WindowsPowerShell\v1.0\powershell.exe'
  if(Test-Path -LiteralPath "$Run\backup"){throw 'This run already has a backup'}
  & $ps -NoProfile -ExecutionPolicy RemoteSigned -File "$scripts\manage-codex-backups.ps1" -Action Backup -CodexHome $Desktop -BackupRoot "$Run\backup" *> "$Run\backup.log"
  if($LASTEXITCODE -ne 0){throw "State backup failed. Check $Run\backup.log"}
  $folders=@(Get-ChildItem -LiteralPath "$Run\backup" -Directory)
  if($folders.Count -ne 1){throw 'Missing or ambiguous backup'}
  $backup=$folders[0].FullName
  foreach($name in @('.codex-global-state.json','session_index.jsonl')){
    if(Test-Path -LiteralPath "$desktop\$name" -PathType Leaf){Copy-Item -LiteralPath "$desktop\$name" -Destination $backup}
  }
  # Use the online SQLite backup API so committed WAL pages are included.
  $copySqlite=@'
from contextlib import closing
from pathlib import Path
import sys, sqlite3
home, dest = map(Path, sys.argv[1:])
for name in ('state_5.sqlite', 'cwfp-provider-routing-v1.sqlite'):
    src, dst = home / name, dest / name
    if not src.exists():
        continue
    with closing(sqlite3.connect(src.as_uri()+'?mode=ro', uri=True, timeout=5)) as source:
        with closing(sqlite3.connect(dst)) as db:
            source.backup(db, pages=512)
            if db.execute('PRAGMA quick_check').fetchall() != [('ok',)]:
                raise RuntimeError('Unhealthy backup: '+name)
'@
  $copySqlite | & python -I -X utf8 - $desktop $backup
  if($LASTEXITCODE -ne 0){throw 'SQLite snapshot failed'}
  $snapshots=[ordered]@{}
  foreach($name in @('config.toml','state_5.sqlite','cwfp-provider-routing-v1.sqlite','.codex-global-state.json','session_index.jsonl')){
    if(Test-Path -LiteralPath "$desktop\$name" -PathType Leaf){
      $snapshots[$name]=(Get-FileHash -LiteralPath "$backup\$name").Hash
    }
  }
  if($snapshots['config.toml'] -and (Get-FileHash -LiteralPath "$desktop\config.toml").Hash -cne $snapshots['config.toml']){throw 'Configuration changed while backing up'}
  return [pscustomobject]@{path=$backup;hashes=$snapshots}
}
function New-ProviderRoutingPlan {
  param([string]$Run,[string]$Expected,[switch]$KeepArtifacts,[switch]$RemoveRunBackup)
  if ($KeepArtifacts -and $RemoveRunBackup) { throw 'Conflicting provider artifact policy.' }
  if(!(Get-Acl -LiteralPath $Run).AreAccessRulesProtected){throw 'Run directory must be private'}
  $patch=Get-Content -LiteralPath "$Run\patch.json" -Raw -Encoding UTF8 | ConvertFrom-Json
  $recovery=Get-Content -LiteralPath "$Run\recovery.json" -Raw -Encoding UTF8 | ConvertFrom-Json
  if($patch.source -cne $Expected -or $recovery.source -cne $Expected -or $patch.signer -cne $recovery.signer){throw 'Inconsistent build inputs'}
  $snapshot=New-ProviderStateSnapshot -Run $Run
  $backup=$snapshot.path
  $snapshots=$snapshot.hashes
  Set-ProviderArtifactMarker $backup $Run
  $id=[guid]::NewGuid().ToString('N')
  $dir=Join-Path $Run $id
  $null=New-Item -ItemType Directory -Path $dir
  $null=New-Item -ItemType Directory -Path "$Run\lib"
  $helpers=[ordered]@{}
  foreach($name in @('msix-safe-install.ps1','asar-integrity.ps1','appx-launch.ps1','repair-storage.ps1','repair-artifact-tree.ps1','provider-artifacts.ps1')){
    Copy-Item -LiteralPath "$PSScriptRoot\$name" -Destination "$Run\lib"
    $helpers[$name]=(Get-FileHash -LiteralPath "$PSScriptRoot\$name").Hash
  }
  $installer=Join-Path $PSScriptRoot 'install-provider-routing.ps1'
  Copy-Item -LiteralPath $installer -Destination $Run
  $plan=[ordered]@{
    id=$id
    user=[Security.Principal.WindowsIdentity]::GetCurrent().User.Value
    session=(Get-Process -Id $PID).SessionId
    patch=$patch
    recovery=$recovery
    backup=$backup
    keepArtifacts=[bool]$KeepArtifacts
    removeRunBackup=[bool]$RemoveRunBackup
    snapshots=$snapshots
    helpers=$helpers
    installer=(Get-FileHash -LiteralPath $installer).Hash
  }
  $plan | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath "$dir\plan.json" -Encoding UTF8
  $id | Set-Content -LiteralPath "$Run\run-id.txt" -Encoding ASCII
  [pscustomobject]@{Run=$Run;RunId=$id;PlanHash=(Get-FileHash -LiteralPath "$dir\plan.json").Hash}
}
function Start-ProviderRoutingDeployment {
  param(
    [Parameter(Mandatory=$true)][string]$Run,
    [Parameter(Mandatory=$true)][ValidatePattern('^[0-9a-f]{32}$')][string]$RunId,
    [Parameter(Mandatory=$true)][ValidatePattern('^[0-9a-fA-F]{64}$')][string]$PlanHash,
    [switch]$Install
  )
  $dir=Join-Path $Run $RunId
  $installer=Join-Path $Run 'install-provider-routing.ps1'
  if(!$Install -or (Test-Path -LiteralPath "$dir\status.json") -or (Test-Path -LiteralPath "$dir\release.json")){throw 'Install authorization missing or run already used'}
  if((Get-FileHash -LiteralPath "$dir\plan.json").Hash -cne $PlanHash){throw 'Plan changed'}
  $plan=Get-Content -LiteralPath "$dir\plan.json" -Raw -Encoding UTF8 | ConvertFrom-Json
  if($plan.id -cne $RunId -or (Get-FileHash -LiteralPath $installer).Hash -cne $plan.installer -or
     (Get-FileHash -LiteralPath "$PSScriptRoot\install-provider-routing.ps1").Hash -cne $plan.installer){throw 'Unexpected installer'}
  $ps=Join-Path $PSHOME 'powershell.exe'
  $arguments=@('-NoProfile','-NonInteractive','-ExecutionPolicy','RemoteSigned','-File',('"'+$installer+'"'),'-PlanHash',$PlanHash,'-RunId',$RunId,'-Install')
  Write-Host "Windows will request administrator approval. Desktop will briefly close. Status: $dir\status.json"
  $child=Start-Process -FilePath $ps -Verb RunAs -ArgumentList $arguments -WindowStyle Hidden -WorkingDirectory $Run -PassThru -ErrorAction Stop
  $child.Id | Set-Content -LiteralPath "$dir\pid.txt" -Encoding ASCII
  Write-Host "UAC installer PID $($child.Id)"
}

# Record the handoff only after the elevated installer reports that it can
# survive Desktop shutdown. This coordinator never performs deployment itself.
function Complete-ProviderRoutingDeployment {
  param(
    [Parameter(Mandatory=$true)][string]$Run,
    [Parameter(Mandatory=$true)][ValidatePattern('^[0-9a-f]{32}$')][string]$RunId,
    [Parameter(Mandatory=$true)][ValidatePattern('^[0-9a-fA-F]{64}$')][string]$PlanHash,
    [switch]$Install
  )
  $dir=Join-Path $Run $RunId
  if(!$Install -or (Test-Path -LiteralPath "$dir\release.json")){throw 'Missing authorization or already released'}
  if((Get-FileHash -LiteralPath "$dir\plan.json").Hash -cne $PlanHash){throw 'Plan changed before release'}
  $plan=Get-Content -LiteralPath "$dir\plan.json" -Raw -Encoding UTF8 | ConvertFrom-Json
  $installerId=[int](Get-Content -LiteralPath "$dir\pid.txt" -Raw)
  if($plan.id -cne $RunId -or $installerId -le 0){throw 'Invalid plan or installer ID'}
  $deadline=(Get-Date).AddMinutes(4)
  do {
    Start-Sleep -Milliseconds 500
    if(Test-Path -LiteralPath "$dir\status.json"){
      $status=Get-Content -LiteralPath "$dir\status.json" -Raw -Encoding UTF8 | ConvertFrom-Json
      if($status.stage -eq 'ready'){break}
      if($status.stage -ne 'checking'){throw "Installation stopped at $($status.stage). Check $dir\install.log"}
    }
    if(!(Get-Process -Id $installerId -ErrorAction SilentlyContinue) -or (Get-Date) -gt $deadline){throw "No verified independent installer. Check $dir"}
  } while($true)
  $proc=Get-Process -Id $installerId -ErrorAction Stop
  # Newer ConvertFrom-Json versions parse UTC timestamps as DateTime.
  # Preserve the exact round-trip representation for the PID reuse check and release.
  if ($status.started -is [datetime]) { $status.started=$status.started.ToUniversalTime().ToString('o') }
  if($status.run -cne $RunId -or $status.pid -ne $proc.Id -or $status.session -ne $plan.session -or
     $proc.SessionId -ne $plan.session -or $proc.StartTime.ToUniversalTime().ToString('o') -cne $status.started){
    throw 'Installer identity mismatch'
  }
  $pkg=Get-AppxPackage -Name OpenAI.Codex | Sort-Object Version -Descending | Select-Object -First 1
  if($pkg.PackageFullName -cne $plan.patch.source -or $pkg.Status -ne 'Ok'){throw 'Source package changed'}
  @(
    '# 会话提供商子菜单安装交接'
    ''
    "独立安装进程 $($proc.Id) 已通过预检。Codex 将短暂关闭，重启后请回到原会话继续。"
    "原安装为 $($pkg.PackageFullName)，计划安装 $($plan.patch.version)。"
    "请先查看 $dir\status.json 和 $dir\install.log，避免重复安装。"
    "备份目录为 $($plan.backup)。"
    "以下路径记录安装时的材料。验收后请查 status.json 中的 cleanup 和 install.log。保留制包目录为 $($plan.keepArtifacts)，清理本次快照为 $($plan.removeRunBackup)。"
    "安装包为 $($plan.patch.path)，SHA-256 为 $($plan.patch.sha256)。"
    "回退包为 $($plan.recovery.path)，SHA-256 为 $($plan.recovery.sha256)。"
    "安装计划为 $dir\plan.json，SHA-256 为 $PlanHash。"
    '待核对注册版本、进程、资源包、会话绑定与统一设置。实际菜单交互和请求去向需单独验证。'
  ) | Set-Content -LiteralPath "$dir\handoff.md" -Encoding UTF8
  [ordered]@{planHash=$PlanHash;pid=$proc.Id;started=$status.started;handoffHash=(Get-FileHash -LiteralPath "$dir\handoff.md").Hash} |
    ConvertTo-Json | Set-Content -LiteralPath "$dir\release.part" -Encoding UTF8
  [IO.File]::Move("$dir\release.part","$dir\release.json")
  Write-Host "Released to the independent installer. Check $dir\status.json after Desktop restarts."
}

if($LaunchInstall -and $MyInvocation.InvocationName -ne '.'){
  $ErrorActionPreference='Stop'
  Start-ProviderRoutingDeployment -Run $LaunchRun -RunId $LaunchId -PlanHash $LaunchHash -Install
}
