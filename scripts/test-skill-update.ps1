# Exercise real Git operations against a private local remote, including a moved main.
param([Parameter(Mandatory=$true)][string]$TemporaryRoot)
$ErrorActionPreference='Stop'
$tool = Join-Path $PSScriptRoot 'update-skill-from-github.ps1'
$lab=Join-Path ([IO.Path]::GetFullPath($TemporaryRoot)) ('update-'+[guid]::NewGuid().ToString('N'))
$up=Join-Path $lab 'up'
$local=Join-Path $lab 'local'
$project='https://github.com/chen0416ccc-cpu/codex-windows-fast-patch-skill.git'
$old=$env:GIT_ALLOW_PROTOCOL
$fixtureState=@{fetches=0;failFetch=$false;requests=0;sha=$null}
$exe=(Get-Command git -CommandType Application | Select-Object -First 1).Source
# Preserve the real origin check. Only the network operation uses a local URL.
function git {
  if($args[2] -eq 'fetch'){
    $fixtureState.fetches++
    if($fixtureState.failFetch){ throw 'Fixture offline' }
    & $exe -c "url.$up.insteadOf=$project" @args
  } else { & $exe @args }
}
function Invoke-RestMethod {
  $fixtureState.requests++
  if(!$fixtureState.sha){throw 'No API access'}
  @{ref='refs/heads/main';object=@{type='commit';sha=$fixtureState.sha}}
}
function Check([bool]$Ok,[string]$Why){if(!$Ok){throw $Why}}
function Probe([string]$Expected,[hashtable]$Options=@{}){
  $r=& $tool -SkillRoot $local @Options -Quiet
  Check ($r.Status -ceq $Expected) "Expected $Expected, got $($r.Status)"
  return $r
}
function Commit-Fixture([string]$Repo,[string]$Name){
  [IO.File]::WriteAllText((Join-Path $Repo 'SKILL.md'),$Name)
  & $exe -C $Repo add SKILL.md
  & $exe -C $Repo -c user.name=Fixture -c user.email=test@example.invalid -c commit.gpgSign=false commit --quiet -m $Name
  if($LASTEXITCODE){throw 'Fixture commit failed'}
}
try{
  $env:GIT_ALLOW_PROTOCOL='file'
  $null=New-Item -ItemType Directory -Path $up
  $null=New-Item -ItemType Directory -Path $local
  [IO.File]::WriteAllText((Join-Path $local 'SKILL.md'),'copy')
  $null=Probe 'unversioned'
  [IO.File]::Delete((Join-Path $local 'SKILL.md'))
  & $exe init -q -b main $up
  & $exe init -q -b main $local
  Commit-Fixture $up 'first'
  & $exe -C $local fetch -q $up main
  & $exe -C $local checkout -q -B main FETCH_HEAD
  & $exe -C $local remote add origin $project
  $fixtureState.fetches=0
  $null=Probe 'offline' @{Offline=$true}
  Check ($fixtureState.fetches -eq 0 -and $fixtureState.requests -eq 0) 'Offline made a request'
  $r=Probe 'current'
  Check ($r.CleanMatch -and $r.Main -ceq $r.Installed) 'Current clone not confirmed'
  $fixtureState.failFetch=$true
  $r=Probe 'fetch-failed'
  Check (!$r.Main -and !$r.CleanMatch) 'Stale remote treated as verified'
  $fixtureState.sha='invalid'
  $null=Probe 'fetch-failed'
  $fixtureState.sha=$r.Installed
  $confirmed=Probe 'current'
  Check ($confirmed.Source -eq 'github-api' -and $confirmed.CleanMatch) 'API match not confirmed'
  $fixtureState.sha='a'*40
  $different=Probe 'fetch-failed'
  Check (!$different.CleanMatch -and $different.Main -ceq $fixtureState.sha) 'API mismatch hidden'
  $stopped=$false
  try{$null=& $tool -SkillRoot $local -Quiet -ReviewedMain $different.Main}catch{$stopped=$_.Exception.Message -like '*fetch-failed*'}
  Check ($stopped -and ((& $exe -C $local rev-parse HEAD) -eq $r.Installed)) 'API-only update applied'
  $fixtureState.failFetch=$false
  Commit-Fixture $up 'second'
  $review=Probe 'review-main'
  Check ($review.Before -ne $review.Main) 'Update not detected'
  Commit-Fixture $up 'third'
  $stopped=$false
  try{$null=& $tool -SkillRoot $local -Quiet -ReviewedMain $review.Main}catch{$stopped=$_.Exception.Message -like 'Main advanced*'}
  Check ($stopped -and ((& $exe -C $local rev-parse HEAD) -eq $review.Before)) 'Stale review applied'
  & $exe -C $local checkout -q -b private
  $p=Probe 'pinned'
  $stopped=$false
  try{$null=& $tool -SkillRoot $local -Quiet -ReviewedMain $p.Main}catch{$stopped=$_.Exception.Message -like '*pinned*'}
  Check ($stopped -and ((& $exe -C $local rev-parse HEAD) -eq $p.Before)) 'Private branch moved'
  & $exe -C $local checkout -q --detach
  $null=Probe 'pinned'
  & $exe -C $local checkout -q main
  $extra=Join-Path $local 'local-only'
  [IO.File]::WriteAllText($extra,'keep')
  $dirty=Probe 'local-changes'
  Check (!$dirty.CleanMatch -and ([IO.File]::ReadAllText($extra) -eq 'keep')) 'Local edit lost'
  [IO.File]::Delete($extra)
  $review=Probe 'review-main'
  $done=Probe 'updated' @{ReviewedMain=$review.Main}
  Check ($done.CleanMatch -and [IO.File]::ReadAllText("$local\SKILL.md") -ceq 'third') 'Verified update not applied'
  $null=Probe 'current'
  Commit-Fixture $local 'local-only'
  $null=Probe 'separate-history'
  & $exe -C $local remote set-url origin $up
  $null=Probe 'other-origin'
  Write-Output 'PASS copy, offline, first use, fetch failure, malformed API, API match, mismatch, no API write, drift, stale review, branch, detached, changes, update, repeat, divergence and other origin'
}finally{ $env:GIT_ALLOW_PROTOCOL=$old }
