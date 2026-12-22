# Offline contract test. No UAC, signing, real backup or application launch.
param([Parameter(Mandatory=$true)][string]$TemporaryRoot)
$ErrorActionPreference='Stop'
. "$PSScriptRoot\lib\repair-storage.ps1"
. "$PSScriptRoot\lib\provider-routing-deployment.ps1"
function Get-AppxPackage([string]$Name) {
  if($Name -cne 'OpenAI.Codex'){throw 'Unexpected package'}
  return [pscustomobject]@{PackageFullName='fixture';Status='Ok';Version=[version]'26.1215.5372.2'}
}
function Test-Refusal([scriptblock]$Action,[string]$Reason){
  try { & $Action } catch { if($_.Exception.Message -match $Reason){return};throw }
  throw "Missing refusal for $Reason"
}
$run=Join-Path $TemporaryRoot ('routing-test-'+[guid]::NewGuid().ToString('N'))
New-ProviderRunDirectory $run
$id=[guid]::NewGuid().ToString('N')
$dir=Join-Path $run $id
$null=New-Item -ItemType Directory -Path $dir
$self=Get-Process -Id $PID
$plan=[ordered]@{
  id=$id;session=$self.SessionId;backup=$run
  patch=@{source='fixture';version='26.1215.5372.3';path='patch.msix';sha256='A'*64}
  recovery=@{path='recovery.msix';sha256='B'*64}
}
$plan|ConvertTo-Json -Depth 5|Set-Content -LiteralPath "$dir\plan.json" -Encoding UTF8
$hash=(Get-FileHash -LiteralPath "$dir\plan.json").Hash
$pid|Set-Content -LiteralPath "$dir\pid.txt" -Encoding ASCII
$status=[ordered]@{stage='ready';run=$id;pid=$PID;session=$self.SessionId;started='not-the-right-process'}
$status|ConvertTo-Json|Set-Content -LiteralPath "$dir\status.json" -Encoding UTF8
Test-Refusal {Start-ProviderRoutingDeployment -Run $run -RunId $id -PlanHash $hash} 'authorization'
Test-Refusal {Complete-ProviderRoutingDeployment -Run $run -RunId $id -PlanHash ('0'*64) -Install} 'Plan changed'
Test-Refusal {Complete-ProviderRoutingDeployment -Run $run -RunId $id -PlanHash $hash -Install} 'identity mismatch'
if(Test-Path -LiteralPath "$dir\release.json"){throw 'Released a stale process'}
$status.started=$self.StartTime.ToUniversalTime().AddTicks(-1).ToString('o')
$status|ConvertTo-Json|Set-Content -LiteralPath "$dir\status.json" -Encoding UTF8
Test-Refusal {Complete-ProviderRoutingDeployment -Run $run -RunId $id -PlanHash $hash -Install} 'identity mismatch'
$status.started=$self.StartTime.ToUniversalTime().ToString('o')
$status|ConvertTo-Json|Set-Content -LiteralPath "$dir\status.json" -Encoding UTF8
Complete-ProviderRoutingDeployment -Run $run -RunId $id -PlanHash $hash -Install
$release=Get-Content -LiteralPath "$dir\release.json" -Raw -Encoding UTF8|ConvertFrom-Json
if ((Get-Content -LiteralPath "$dir\release.json" -Raw -Encoding UTF8) -notlike "*$($status.started)*"){throw 'Start timestamp lost precision'}
if($release.planHash -cne $hash -or $release.pid -ne $pid -or $release.handoffHash -cne (Get-FileHash -LiteralPath "$dir\handoff.md").Hash){throw 'Incorrect release'}
Test-Refusal {Complete-ProviderRoutingDeployment -Run $run -RunId $id -PlanHash $hash -Install} 'already released'
Write-Host 'PASS private directory, stale PID, plan hash, authorization, handoff and duplicate release'
