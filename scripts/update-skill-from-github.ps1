[CmdletBinding()]
param(
  [string]$SkillRoot = (Split-Path -Parent $PSScriptRoot),
  [ValidatePattern('^[a-fA-F0-9]{40}$')][string]$ReviewedMain
)

# Capture the exact main reviewed by the agent. A second fetch must agree
# before a clean direct clone can advance. This command never publishes.
$ErrorActionPreference = 'Stop'
$root = (Get-Item -LiteralPath $SkillRoot -ErrorAction Stop).FullName
function Invoke-SkillGit {
  param([string[]]$Arguments)
  $result = & git -C $root @Arguments
  if ($LASTEXITCODE -ne 0) { throw "Git failed during $($Arguments[0])" }
  return $result
}
function Get-SkillCheckoutState {
  $head = Invoke-SkillGit @('rev-parse','HEAD')
  $branch = Invoke-SkillGit @('branch','--show-current')
  $dirty = @(Invoke-SkillGit @('status','--porcelain=v1','--untracked-files=all')).Count -ne 0
  [pscustomobject]@{ Head=$head; Branch=$branch; Dirty=$dirty }
}

if (-not (Test-Path -LiteralPath (Join-Path $root '.git')) -or
    -not (Test-Path -LiteralPath (Join-Path $root 'SKILL.md') -PathType Leaf)) {
  throw 'No skill checkout here. Inspect the recorded source and preserve the installed overlay.'
}
$url = Invoke-SkillGit @('remote','get-url','origin')
if ($url -notmatch '^(?:https://github\.com/|git@github\.com:|ssh://git@github\.com/)chen0416ccc-cpu/codex-windows-fast-patch-skill(?:\.git)?/?$') {
  throw 'Origin is not a direct project clone. Compare the configured source and project main separately.'
}
$before = Get-SkillCheckoutState
Invoke-SkillGit @('fetch','--quiet','--no-tags','origin','refs/heads/main:refs/remotes/origin/main') | Out-Null
$main = Invoke-SkillGit @('rev-parse','refs/remotes/origin/main')
$counts = (Invoke-SkillGit @('rev-list','--left-right','--count',"$($before.Head)...$main")) -split '\s+'
$state = if ($before.Dirty) { 'local-changes' }
  elseif ($before.Head -ceq $main) { 'current' }
  elseif (-not $before.Branch -or [int]$counts[0] -ne 0) { 'separate-history' }
  else { 'review-main' }
if ($ReviewedMain) {
  if ($ReviewedMain -ine $main) { throw 'Main advanced. Review the new diff before updating.' }
  if ($state -notin @('current','review-main')) { throw "Preserve local work and compare separately ($state)." }
  if ($state -eq 'review-main') {
    $now = Get-SkillCheckoutState
    if ($now.Dirty -or $now.Branch -cne $before.Branch -or $now.Head -cne $before.Head) {
      throw 'Checkout changed during preflight.'
    }
    Invoke-SkillGit @('merge','--quiet','--ff-only','--no-overwrite-ignore',$main) | Out-Null
    $state = 'updated'
  }
}
$after = Get-SkillCheckoutState
if ($state -in @('current','updated') -and ($after.Head -cne $main -or $after.Dirty)) {
  throw 'The installed checkout differs from the fetched project main.'
}
[pscustomobject]@{
  SkillRoot=$root; Before=$before.Head; Main=$main; Installed=$after.Head; Status=$state
  CleanMatch=($after.Head -ceq $main -and -not $after.Dirty)
}