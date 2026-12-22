# Run with 64-bit Windows PowerShell. Without -Install this is a preview.
[CmdletBinding()]
param(
  [switch]$Install,
  [switch]$InstallPrerequisites,
  [switch]$KeepArtifacts,
  [switch]$RemoveRunBackup,
  [string]$DataRoot
)
$ErrorActionPreference='Stop'
if($PSVersionTable.PSEdition -ne 'Desktop' -or ![Environment]::Is64BitProcess){
  throw 'Use 64-bit Windows PowerShell 5.1 (powershell.exe).'
}
. "$PSScriptRoot\lib\repair-storage.ps1"
. "$PSScriptRoot\lib\repair-artifact-tree.ps1"
. "$PSScriptRoot\lib\provider-routing-deployment.ps1"
. "$PSScriptRoot\lib\provider-artifacts.ps1"
if ($RemoveRunBackup -and (!$Install -or $KeepArtifacts)) {
  throw 'RemoveRunBackup requires Install without KeepArtifacts.'
}
foreach($scope in @('Process','User','Machine')){
  if([Environment]::GetEnvironmentVariable('CODEX_HOME',$scope)){throw "Unexpected CODEX_HOME in $scope scope. Check Desktop home first."}
}
$pkg=Get-AppxPackage -Name OpenAI.Codex | Sort-Object Version -Descending | Select-Object -First 1
if(!$pkg -or $pkg.Status -ne 'Ok' -or $pkg.PackageFamilyName -cne 'OpenAI.Codex_2p2nqsd0c76g0' -or
   $pkg.Architecture -ine 'x64'){
  throw 'Provider routing requires a healthy Windows x64 Codex package.'
}
$expected=$pkg.PackageFullName
$layout=Get-RepairStorageLayout -DataRoot $DataRoot
$id=[guid]::NewGuid().ToString('N')
$stage=Join-Path $layout.TemporaryRoot ('pr-'+$id.Substring(0,10))
$run=Join-Path $layout.DataRoot "provider-routing-runs\$id"
$ps=Join-Path $PSHOME 'powershell.exe'
$patcher=Join-Path $PSScriptRoot 'patch_codex_fast_mode_windows_msix.ps1'
$application=Join-Path $pkg.InstallLocation 'app'
$null=Get-Command node.exe -CommandType Application -ErrorAction Stop
$profile=([version]$pkg.Version).ToString(3)+'.0'
$inspection=& node "$PSScriptRoot\patch-provider-routing.cjs" --inspect "$application\resources\app.asar"
if ($LASTEXITCODE -ne 0) { throw 'Check the module delta with inspect-desktop-compatibility.cjs before building.' }
$checked=$inspection | ConvertFrom-Json
if ($checked.profile -cne $profile -or $checked.modules -ne 6) {throw 'Routing resources do not match the registered package. Inspect the local build.'}
New-ProviderRunDirectory -Path $run
New-ProviderRunDirectory -Path $stage
Set-ProviderArtifactMarker $stage $run
Write-Host "Run directory: $run"
Write-Host "Staging directory: $stage"
$common=@('-NoProfile','-ExecutionPolicy','RemoteSigned','-File')
$target=@('-AppPath',$application,'-OnlyProviderRouting','-AsarWorkRoot',"$stage\t")
$oldTemp=$env:TEMP
$oldTmp=$env:TMP
$finishedPreview=$false
try {
  $env:TEMP=$stage
  $env:TMP=$stage
  $previewPolicy=if ($KeepArtifacts) {'-KeepWorkDir'} else {'-CleanupAfter'}
  & $ps @common $patcher @target -DryRun $previewPolicy -OutputRoot "$stage\d" *> "$run\dryrun.log"
  if($LASTEXITCODE -ne 0){throw "Provider routing preview failed. Check $run\dryrun.log"}
  $marker='Provider routing patch result: '
  $report=@(Select-String -LiteralPath "$run\dryrun.log" -SimpleMatch $marker)
  if($report.Count -ne 1){throw 'Missing or ambiguous preview report'}
  $line=$report[0].Line
  $preview=$line.Substring($line.IndexOf($marker)+$marker.Length) | ConvertFrom-Json
  if ($preview.profile -cne $profile -or $preview.from -cne $checked.from) {throw 'Routing inputs changed during preview'}
  if($preview.status -ceq 'already-patched'){
    $finishedPreview=$true
    Write-Host 'already-patched. No signing, restart or installation needed.'
    return
  }
  if($preview.status -cne 'patched' -or $preview.from -notin @('stock','v1','v2','v3','v4','v5','v6','v7','v8','stale-current')){throw 'Unexpected provider profile'}
  Write-Host "Preview passed for $expected from $($preview.from)."
  if(!$Install){$finishedPreview=$true; return}

  # Build and verify both packages before the independent elevated phase.
  $null=Get-Command python.exe -CommandType Application -ErrorAction Stop
  & python -I -c 'import sqlite3,sys,tomllib'
  if($LASTEXITCODE -ne 0){throw 'Install Python 3.11+ with SQLite support first.'}
  if(([version]$pkg.Version).Revision -ge 65534){throw 'Insufficient package revision numbers'}
  $extra=@()
  if ($KeepArtifacts) { $extra+='-KeepWorkDir' }
  if($InstallPrerequisites){$extra+='-InstallPrerequisites'}
  & $ps @common $patcher @target @extra -OutputRoot "$stage\b" *> "$run\pack.log"
  if($LASTEXITCODE -ne 0){throw "Patch packaging failed. Check $run\pack.log"}
  $verify=Join-Path $PSScriptRoot 'lib\test-provider-package.ps1'
  & $ps @common $verify -staging $stage -expected $expected -mode patch -from $preview.from -deploy $run
  if($LASTEXITCODE -ne 0){throw 'Patch verification failed'}
  $patch=Get-Content -LiteralPath "$run\patch.json" -Raw -Encoding UTF8 | ConvertFrom-Json
  & $ps @common "$PSScriptRoot\lib\new-provider-recovery.ps1" -Stage $stage -Expected $expected -Run $run -Signer $patch.signer *> "$run\recovery.log"
  if($LASTEXITCODE -ne 0){throw "Recovery build failed. Check $run\recovery.log"}
  & $ps @common $verify -staging $stage -expected $expected -mode recovery -deploy $run
  if($LASTEXITCODE -ne 0){throw 'Recovery verification failed'}
} finally {
  $env:TEMP=$oldTemp
  $env:TMP=$oldTmp
  if ($finishedPreview) {
    try {
      $cleanup=Clear-ProviderArtifacts -Run $run -Preview $preview.status -KeepArtifacts:$KeepArtifacts
      Write-Host "Provider preview cleanup $cleanup"
    } catch { Write-Warning "Preview passed. Cleanup incomplete. $($_.Exception.Message)" }
  }
}
$ready=New-ProviderRoutingPlan -Run $run -Expected $expected -KeepArtifacts:$KeepArtifacts -RemoveRunBackup:$RemoveRunBackup
Write-Host "Private plan: $run\$($ready.RunId)\plan.json SHA256=$($ready.PlanHash)"
& $ps @common "$PSScriptRoot\lib\provider-routing-deployment.ps1" -LaunchRun $run -LaunchId $ready.RunId -LaunchHash $ready.PlanHash -LaunchInstall
if($LASTEXITCODE -ne 0){throw 'Windows did not start the installer. Check the current run before retrying.'}
Complete-ProviderRoutingDeployment -Run $run -RunId $ready.RunId -PlanHash $ready.PlanHash -Install
