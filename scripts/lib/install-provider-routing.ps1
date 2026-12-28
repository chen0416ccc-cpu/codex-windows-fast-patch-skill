param(
  [Parameter(Mandatory=$true)][ValidatePattern('^[a-fA-F0-9]{64}$')][string]$PlanHash,
  [Parameter(Mandatory=$true)][ValidatePattern('^[a-f0-9]{32}$')][string]$RunId,
  [switch]$Install
)
$ErrorActionPreference='Stop'
$ProgressPreference='SilentlyContinue'
$base=$PSScriptRoot
$dir=Join-Path $base $RunId
$planPath=Join-Path $dir 'plan.json'
$statusFile=Join-Path $dir 'status.json'
$reportFile=Join-Path $dir 'result.md'
$logFile=Join-Path $dir 'install.log'
function Fail([string]$Message){throw $Message}
function Write-Log([string]$Message){
  try{ [IO.File]::AppendAllText($logFile,((Get-Date -Format 'yyyy-MM-dd HH:mm:ss')+' '+$Message+[Environment]::NewLine),[Text.UTF8Encoding]::new($false)) }catch{}
}
function Assert-OrdinaryPath([string]$Path) {
  $p=[IO.Path]::GetFullPath($Path)
  if($p -notmatch '^[a-zA-Z]:\\' -or $p.Substring(3).Contains(':')){throw "Invalid local path $p"}
  if([IO.DriveInfo]::new([IO.Path]::GetPathRoot($p)).DriveType -ne 'Fixed'){throw 'Non-local work directory'}
  while($p){
    if((Get-Item -LiteralPath $p -Force -ErrorAction Stop).Attributes -band [IO.FileAttributes]::ReparsePoint){throw "Unexpected reparse point $p"}
    $p=Split-Path -Parent $p
  }
}
function Assert-Pinned([string]$Path,[string]$Digest){
  Assert-OrdinaryPath $Path
  if((Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash -cne $Digest){throw "File has changed: $Path"}
}
function Save-Text([string]$Path,[string]$Content){
  Assert-OrdinaryPath (Split-Path -Parent $Path)
  $temp=$Path+'.'+[Guid]::NewGuid().ToString('N')+'.part'
  [IO.File]::WriteAllText($temp,$Content,[Text.UTF8Encoding]::new($true))
  if(Test-Path -LiteralPath $Path){
    Assert-OrdinaryPath $Path
    [IO.File]::Replace($temp,$Path,[System.Management.Automation.Language.NullString]::Value)
  } else { [IO.File]::Move($temp,$Path) }
}
$self=Get-Process -Id $PID
$state=[ordered]@{run=$RunId;pid=$PID;started=$self.StartTime.ToUniversalTime().ToString('o');session=$self.SessionId;stage='initial';version='';desktopPid=0;coreSeen=$false;windowSeen=$false;error='';updated=''}
function Checkpoint([string]$Phase,[string]$Text,[switch]$Strict){
  $state.stage=$Phase
  $state.updated=(Get-Date -Format 'yyyy-MM-dd HH:mm:ss zzz')
  Write-Log "$Phase $Text"
  try{
    Save-Text $statusFile ($state | ConvertTo-Json -Depth 5)
    $summary=@('# 会话提供商子菜单安装结果','',('**'+$Text+'**'),'',('最近检查时间为 '+$state.updated+'。'),'',('安装进程编号为 '+$PID+'。'))
    if($state.version){$summary+=''; $summary+='本次检查到的注册版本为 '+$state.version+'。'}
    if($state.desktopPid){$summary+=''; $summary+='桌面进程编号为 '+$state.desktopPid+'。'}
    if($Phase -eq 'installed'){
      $summary+=''
      $summary+='已核对桌面启动器、两个资源包和核心文件，完成启动验证。保留已有的统一设置，未批量修改会话或更改默认提供商。'
      if($state.coreSeen){ $summary+='已观察到这一版随包提供的核心进程。' }
      $summary+=''
      $summary+='右键会话，悬停「会话提供商」展开选择。安装检查不包括窗口内操作和真实第三方请求。'
    }
    $summary+=''
    $summary+='如果窗口没有自动恢复，请在安装进程结束后重新打开 Codex，回到原会话发送「继续」。'
    Save-Text $reportFile ($summary -join [Environment]::NewLine)
  } catch { Write-Log $_.Exception.Message; if($Strict){throw} }
}
function Get-DesktopPackage {
  $p=Get-AppxPackage -Name OpenAI.Codex -ErrorAction Stop | Sort-Object Version -Descending | Select-Object -First 1
  if(!$p){throw 'Codex package not found'}
  return $p
}
function Assert-SourcePackage{
  $p=Get-DesktopPackage
  if($p.PackageFullName -cne $plan.patch.source -or [string]$p.Status -ne 'Ok'){throw 'Installed package changed or is not in a healthy state'}
  return $p
}
function Start-VerifiedProviderDesktop([object]$Package,[object]$Entry) {
  # Windows can return an activation PID that exits before Electron creates its
  # window. Retry activation only, once, after the matching processes are gone.
  $corePath=Join-Path $Package.InstallLocation 'app\resources\codex.exe'
  $state.desktopPid=0
  $state.windowSeen=$false
  $state.coreSeen=$false
  $null=Start-InstalledAppxPackage -Package $Package
  $retried=$false
  $absent=0
  $stable=0
  $previous=0
  for($n=0;$n -le 120;$n++){
    $apps=@(Get-Process -Name $Entry.ProcessName -ErrorAction SilentlyContinue | Where-Object {
      $_.SessionId -eq $self.SessionId -and $_.Path -ieq $Entry.Executable
    })
    $window=$apps | Where-Object { $_.MainWindowHandle -ne 0 } | Sort-Object Id | Select-Object -First 1
    $cores=@(Get-Process -Name codex -ErrorAction SilentlyContinue | Where-Object {
      $_.SessionId -eq $self.SessionId -and $_.Path -ieq $corePath
    })
    $state.windowSeen=($null -ne $window)
    $state.coreSeen=($cores.Count -gt 0)
    if($state.windowSeen -and $state.coreSeen){
      if($previous -eq $window.Id){$stable++}else{$stable=0}
      $previous=$window.Id
      if($stable -ge 8){
        $state.desktopPid=$window.Id
        Write-Log "Installed launch verified: desktop=$($window.Id) core=True window=True retry=$retried"
        return
      }
    }else{
      $stable=0
      $previous=0
    }
    if(!$apps.Count -and !$cores.Count){$absent++}else{$absent=0}
    if(!$retried -and $n -ge 25 -and $n -le 90 -and $absent -ge 3){
      $current=Get-DesktopPackage
      if($current.PackageFullName -cne $Package.PackageFullName -or [string]$current.Status -ne 'Ok'){
        throw 'Package changed before activation retry'
      }
      Write-Log 'No matching desktop or core remains. Retrying AppUserModelId activation once.'
      $retried=$true
      $null=Start-InstalledAppxPackage -Package $current
    }
    if($n -lt 120){Start-Sleep -Seconds 1}
  }
  throw "No stable package window and core: $($Entry.Executable) window=$($state.windowSeen) core=$($state.coreSeen) retry=$retried"
}
function Confirm-InstalledDesktop([object]$Package) {
  $state.version=[string]$Package.Version
  $target=($state.version -ceq $plan.patch.version)
  if ($target) {
    $index=$plan.patch
    Checkpoint 'verifying' '已注册会话提供商子菜单，正在核对安装文件并重新启动 Codex。'
  } else {
    if($state.version -cne $plan.recovery.version -and $Package.PackageFullName -cne $plan.patch.source){throw 'Unexpected recovered package'}
    $index=$plan.recovery
    Checkpoint 'recovering' '正在核对并启动更新前的程序。'
  }
  foreach($k in @('app\resources\app.asar','app\resources\webview.asar','app\ChatGPT.exe','app\resources\codex.exe')){
    if((Get-FileHash -LiteralPath (Join-Path $Package.InstallLocation $k) -Algorithm SHA256).Hash -cne $index.hashes.$k){throw "Installed contents differ for $k"}
  }
  $entry=Get-InstalledAppxApplicationEntry -Package $Package
  Assert-AsarIntegrityConsistent -ExePath $entry.Executable -AppRoot (Join-Path $Package.InstallLocation 'app')
  Start-VerifiedProviderDesktop -Package $Package -Entry $entry
}
Assert-Pinned $planPath $PlanHash
$plan=Get-Content -LiteralPath $planPath -Encoding UTF8 -Raw | ConvertFrom-Json
Assert-Pinned $PSCommandPath $plan.installer
if($plan.id -cne $RunId -or !$Install -or (Test-Path -LiteralPath $statusFile)){throw 'Missing install instruction or previously used plan'}
if((-not (Get-Acl -LiteralPath $base).AreAccessRulesProtected) -or (-not [Environment]::Is64BitProcess)){throw 'Unexpected installation environment'}
try {
  Checkpoint 'checking' '正在核对安装权限、签名和恢复包。' -Strict
  if([Security.Principal.WindowsIdentity]::GetCurrent().User.Value -cne $plan.user -or $self.SessionId -ne $plan.session){throw 'Wrong installer identity or session'}
  foreach($scope in @('Process','User','Machine')){if([Environment]::GetEnvironmentVariable('CODEX_HOME',$scope)){throw 'Unexpected CODEX_HOME'}}
  foreach($name in @('msix-safe-install.ps1','asar-integrity.ps1','appx-launch.ps1','repair-storage.ps1','repair-artifact-tree.ps1','provider-artifacts.ps1')){
    $lib=Join-Path $base "lib\$name"
    Assert-Pinned $lib $plan.helpers.$name
    . $lib
  }
  if(!(Test-MsixAdministrator)){throw 'Elevation required'}
  $src=Assert-SourcePackage
  Assert-MsixExternalExecutor $src
  $state.version=[string]$src.Version
  $v=[version]$src.Version
  if($src.PackageFamilyName -cne 'OpenAI.Codex_2p2nqsd0c76g0' -or $src.Architecture -ine 'x64' -or
     $plan.patch.profile -cne ($v.ToString(3)+'.0') -or $plan.recovery.profile -cne $plan.patch.profile -or
     $plan.patch.version -cne [version]::new($v.Major,$v.Minor,$v.Build,$v.Revision+1).ToString() -or
     $plan.recovery.version -cne [version]::new($v.Major,$v.Minor,$v.Build,$v.Revision+2).ToString() -or
     $plan.recovery.source -cne $plan.patch.source -or $plan.patch.signer -cne $plan.recovery.signer){
    throw 'Inconsistent paired package identity'
  }
  foreach($item in @($plan.patch,$plan.recovery)){
    Assert-Pinned $item.path $item.sha256
    $preflight=Test-MsixDeploymentPreflight -MsixPath $item.path -PackageName 'OpenAI.Codex'
    if($preflight.Target.Version.ToString() -cne $item.version -or $preflight.Existing.PackageFullName -cne $src.PackageFullName -or (Get-AuthenticodeSignature -LiteralPath $item.path).SignerCertificate.Thumbprint -cne $item.signer){throw 'MSIX preflight did not match the plan'}
  }
  foreach($entry in $plan.snapshots.psobject.Properties){
    Assert-Pinned (Join-Path $plan.backup $entry.Name) $entry.Value
  }
  Write-Log 'Installer lifetime, administrator token, session, source package, backup and both package preflights verified'
  Checkpoint 'ready' '安装与恢复检查通过，正在等待保存交接记录。' -Strict
  $deadline=(Get-Date).AddMinutes(8)
  $gate=Join-Path $dir 'release.json'
  do{
    if((Get-Date) -ge $deadline){throw 'No release received before timeout. The current application remains installed.'}
    Start-Sleep -Milliseconds 600
  }until(Test-Path -LiteralPath $gate -PathType Leaf)
  Assert-OrdinaryPath $gate
  $release=Get-Content -LiteralPath $gate -Encoding UTF8 -Raw | ConvertFrom-Json
  if($release.planHash -cne $PlanHash -or $release.pid -ne $PID -or $release.started -cne $state.started){throw 'Release mismatch'}
  $handoff=Join-Path $dir 'handoff.md'
  Assert-Pinned $handoff $release.handoffHash
  $src=Assert-SourcePackage
  Assert-MsixExternalExecutor $src
  if($plan.snapshots.'config.toml'){
    Assert-Pinned (Join-Path $env:USERPROFILE '.codex\config.toml') $plan.snapshots.'config.toml'
  }
  foreach($item in @($plan.patch,$plan.recovery)){ Assert-Pinned $item.path $item.sha256 }
  # A first-time MSIX install may need the validated local leaf in TrustedPeople.
  # Only export the public certificate after both signatures passed and UAC succeeded.
  $signer=$plan.patch.signer
  if(!(Test-Path -LiteralPath "Cert:\LocalMachine\TrustedPeople\$signer")){
    $cert=Get-Item -LiteralPath "Cert:\CurrentUser\My\$signer"
    if(!$cert.HasPrivateKey -or $cert.Subject -cne $src.Publisher -or $cert.Thumbprint -cne $signer){throw 'Signing identity unavailable'}
    $store=[Security.Cryptography.X509Certificates.X509Store]::new('TrustedPeople','LocalMachine')
    try {
      $store.Open([Security.Cryptography.X509Certificates.OpenFlags]::ReadWrite)
      $store.Add([Security.Cryptography.X509Certificates.X509Certificate2]::new($cert.RawData))
    } finally { $store.Close() }
    Write-Log "Added public MSIX signer to LocalMachine TrustedPeople: $signer"
  }
  Checkpoint 'deploying' '正在原位更新 Codex，桌面窗口会短暂关闭。' -Strict
  $outcome=Invoke-RecoverableMsixInstall -MsixPath $plan.patch.path -RecoveryMsixPath $plan.recovery.path -ValidateInstalledPackage {param($installed) Confirm-InstalledDesktop $installed}
  if($outcome.Success){
    # No cleanup until durable installation evidence exists. A cleanup error
    # must never turn a successful launch into a rollback or failed install.
    $state.cleanup='pending'
    try {
      Checkpoint 'installed' '会话提供商子菜单已安装，Codex 已重新启动。' -Strict
      $state.cleanup=Clear-ProviderArtifacts -Run $base -Plan $plan -State $state
    } catch {
      $state.cleanup='incomplete'
      Write-Log "Cleanup incomplete. $($_.Exception.Message)"
    }
    Write-Log "Artifact cleanup $($state.cleanup)"
    Checkpoint 'installed' "会话提供商子菜单已安装。制包材料清理结果为 $($state.cleanup)。"
    exit 0
  }
  $state.error=[string]$outcome.Error
  Write-Log $state.error
  Checkpoint 'recovered' '会话提供商子菜单未安装成功，已确认更新前的程序可以启动。请继续排查安装记录。'
  exit 2
} catch {
  $state.error=$_.Exception.Message
  Write-Log ($state.error + ' ' + $_.ScriptStackTrace)
  try{$state.version=[string](Get-DesktopPackage).Version}catch{}
  Checkpoint 'failed' '安装流程已停止，需查看安装记录后处理。'
  exit 1
}
