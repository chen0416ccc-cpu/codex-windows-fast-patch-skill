# Disposable local fixtures only. Never use the shared staging root.
param([Parameter(Mandatory=$true)][string]$TemporaryRoot)
$ErrorActionPreference='Stop'
. "$PSScriptRoot\lib\repair-storage.ps1"
. "$PSScriptRoot\lib\repair-artifact-tree.ps1"
. "$PSScriptRoot\lib\provider-artifacts.ps1"
$lab=Join-Path ([IO.Path]::GetFullPath($TemporaryRoot)) ('provider-artifacts-'+[guid]::NewGuid().ToString('N'))
$null=New-Item -ItemType Directory -Path $lab
$lab=Assert-RepairLocalDirectory $lab
function Get-RepairStorageLayout([string]$DataRoot) {
  if($DataRoot -ine $lab){throw 'Test escaped the private root'}
  [pscustomobject]@{TemporaryRoot=(Join-Path $lab 'temp')}
}
function Get-CimInstance {
  if($script:inUse){ [pscustomobject]@{ProcessId=-1;CommandLine=$script:inUse;ExecutablePath=''} }
}
function Require([bool]$Ok,[string]$Message){if(!$Ok){throw $Message}}
function Refuse([scriptblock]$Action,[string]$Pattern){
  try{& $Action}catch{if($_.Exception.Message -like $Pattern){return};throw}
  throw "Expected refusal $Pattern"
}
function New-Lab {
  $script:run=Join-Path $lab ('provider-routing-runs\'+[guid]::NewGuid().ToString('N'))
  $script:backup=Join-Path $run 'backup\20261222-123456'
  $null=New-Item -ItemType Directory -Path $backup -Force
  $script:stage=Get-ProviderStagePath $run
  Require ($stage.StartsWith("$lab\temp\pr-")) 'Test isolation'
  $null=New-Item -ItemType Directory -Path "$stage\d" -Force
  Set-ProviderArtifactMarker $stage $run
  Set-ProviderArtifactMarker $backup $run
  [IO.File]::WriteAllText("$backup\config.toml",'test snapshot')
  [IO.File]::WriteAllText("$run\install.log",'retain')
  [IO.File]::WriteAllText("$stage\d\payload",'mock')
  $script:plan=[pscustomobject]@{
    id=[guid]::NewGuid().ToString('N');keepArtifacts=$false;removeRunBackup=$false;backup=$backup
    patch=@{version='1.2.3.4';path="$stage\b\patch.msix"}
    recovery=@{version='1.2.3.5';path="$stage\original-recovery-1.2.3.5.msix"}
  }
  $script:evidence=@{run=$plan.id;stage='installed';desktopPid=123;windowSeen=$true;coreSeen=$true;version=$plan.patch.version;error=''}
}
function Finish { Clear-ProviderArtifacts -Run $run -Plan $plan -State $evidence }
New-Lab
$other=$stage
$null=Clear-ProviderArtifacts -Run $run -Preview 'patched' -KeepArtifacts
Require (Test-Path -LiteralPath $stage) 'Preview retention'
New-Lab
$null=Clear-ProviderArtifacts -Run $run -Preview 'already-patched'
Require (!(Test-Path -LiteralPath $stage) -and (Test-Path -LiteralPath "$run\install.log")) 'Successful preview not cleaned'
New-Lab
foreach($phase in 'failed','verifying','recovered','ready'){
  $evidence.stage=$phase
  Refuse {Finish} '*Incomplete*'
}
$evidence.stage='installed'
$evidence.windowSeen=$false
Refuse {Finish} '*Incomplete*'
$evidence.windowSeen=$true
$evidence.coreSeen=$false
Refuse {Finish} '*Incomplete*'
$evidence.coreSeen=$true
$evidence.version='1.2.3.5'
Refuse {Finish} '*Incomplete*'
$evidence.version=$plan.patch.version
$savedPatch=$plan.patch.path
$plan.patch.path="$stage\b\..\unrelated.msix"
Refuse {Finish} '*Stage does not match*'
$plan.patch.path=$savedPatch
$plan.keepArtifacts=$true
Require ((Finish) -eq 'retained-requested') 'Explicit keep'
$plan.keepArtifacts=$false
$script:inUse=$stage
Refuse {Finish} '*in use*'
$script:inUse=$null
[IO.File]::WriteAllText("$stage\.cwfp-owner",'wrong')
Refuse {Finish} '*ownership*'
[IO.File]::WriteAllText("$stage\.cwfp-owner",$run)
[IO.File]::WriteAllText("$stage\unrelated.txt",'retain')
Refuse {Finish} '*Unknown provider*'
Require ((Test-Path -LiteralPath "$stage\d\payload") -and (Test-Path -LiteralPath "$backup\config.toml")) 'Refusal modified the run'
New-Lab
$null=New-Item -ItemType Junction -Path "$stage\d\link" -Target $other
try { Refuse {Finish} '*reparse point*' } finally { [IO.Directory]::Delete("$stage\d\link") }
$deep=(ConvertTo-ExtendedPath "$stage\d") + ('\nested-dependency' * 19)
$null=[IO.Directory]::CreateDirectory($deep)
[IO.File]::WriteAllText("$deep\extra",'long path')
[IO.File]::WriteAllText($plan.recovery.path,'recovery')
$null=New-Item -ItemType Directory -Path "$stage\b"
[IO.File]::WriteAllText($plan.patch.path,'patch')
Require ((Finish) -like 'stage=removed backup=retained bytes=*') 'Missing summary'
Require (!(Test-Path -LiteralPath $stage) -and (Test-Path -LiteralPath "$backup\config.toml")) 'Default must preserve snapshot'
New-Lab
$plan.removeRunBackup=$true
$plan.backup=$other
Refuse {Finish} '*snapshot path*'
$plan.backup=$backup
[IO.File]::WriteAllText("$backup\.cwfp-owner",'another')
Refuse {Finish} '*ownership*'
Require (Test-Path -LiteralPath $stage) 'Stage removed before both targets passed validation'
[IO.File]::WriteAllText("$backup\.cwfp-owner",$run)
[IO.File]::WriteAllText("$backup\unknown.txt",'retain')
Refuse {Finish} '*Unknown provider*'
Require (Test-Path -LiteralPath $stage) 'Stage removed with unrecognized backup data'
[IO.File]::Delete("$backup\unknown.txt")
Require ((Finish) -like 'stage=removed backup=removed bytes=*') 'Snapshot policy ignored'
Require (!(Test-Path -LiteralPath $stage) -and !(Test-Path -LiteralPath $backup)) 'Cleanup residue'
Require ((Test-Path -LiteralPath "$other\d\payload") -and (Test-Path -LiteralPath "$run\install.log")) 'Lost sibling or log'
Write-Output 'PASS provider previews, evidence, retention, activity, links, marker, scope, signed pair, snapshot and sibling guards'
