[CmdletBinding()]
param(
  [string]$SkillRoot = (Split-Path -Parent $PSScriptRoot),
  [ValidatePattern('^[a-fA-F0-9]{40}$')][string]$ReviewedMain,
  [switch]$Offline,
  [switch]$Quiet
)

# Check on every invocation. Only apply an independently reviewed, re-fetched SHA.
$ErrorActionPreference = 'Stop'
$root = (Get-Item -LiteralPath $SkillRoot -ErrorAction Stop).FullName
if (!(Test-Path -LiteralPath (Join-Path $root 'SKILL.md') -PathType Leaf)) { throw 'Invalid skill root.' }
$before = $null
$main = $null
$source = 'none'
function Invoke-SkillGit {
  param([string[]]$Arguments)
  $result = & git -C $root @Arguments 2>$null
  if ($LASTEXITCODE -ne 0) { throw "Git failed during $($Arguments[0])" }
  return $result
}
function Get-SkillCheckoutState {
  $head = Invoke-SkillGit @('rev-parse','HEAD')
  $branch = Invoke-SkillGit @('branch','--show-current')
  $dirty = @(Invoke-SkillGit @('status','--porcelain=v1','--untracked-files=all')).Count -ne 0
  [pscustomobject]@{ Head=$head; Branch=$branch; Dirty=$dirty }
}
function Write-SkillStatus([string]$Status, [string]$Reason, $After = $before) {
  $ok = $Status -in @('current','updated') -and $After.Head -ceq $main -and !$After.Dirty
  $localId = if ($After.Head) { $After.Head.Substring(0, 12) } else { 'unknown' }
  $mainId = if ($main) { $main.Substring(0, 12) } else { 'unverified' }
  if (!$Quiet) { Write-Host "[Fast Patch] $Status | installed=$localId | main=$mainId | $Reason" }
  if ($ReviewedMain -and !$ok) { throw "Skill update stopped ($Status). $Reason" }
  [pscustomobject]@{
    SkillRoot=$root; Before=$before.Head; Branch=$After.Branch; Main=$main
    Installed=$After.Head; Status=$Status; CleanMatch=$ok; Reason=$Reason; Source=$source
  }
}

if (!(Test-Path -LiteralPath (Join-Path $root '.git'))) {
  return Write-SkillStatus 'unversioned' 'No Git metadata. Compare the recorded source separately and preserve this copy.'
}
if (!(Get-Command git -CommandType Application -ErrorAction SilentlyContinue)) {
  return Write-SkillStatus 'git-missing' 'Git is unavailable. Continue with local diagnostics.'
}
try {
  $before = Get-SkillCheckoutState
  $url = Invoke-SkillGit @('remote','get-url','origin')
} catch {
  return Write-SkillStatus 'checkout-error' 'Cannot read checkout or origin. Check the loaded skill directory and Git status.'
}
if ($url -cnotmatch '^(?:https://github\.com/|git@github\.com:|ssh://git@github\.com/)chen0416ccc-cpu/codex-windows-fast-patch-skill(?:\.git)?/?$') {
  return Write-SkillStatus 'other-origin' 'Compare this source and project main separately.'
}
if ($Offline) { return Write-SkillStatus 'offline' 'Network check skipped by request.' }
if (!$Quiet) { Write-Host "[Fast Patch] Checking GitHub main for $root ..." }
$oldPrompt = $env:GIT_TERMINAL_PROMPT
$oldSpeed = $env:GIT_HTTP_LOW_SPEED_LIMIT
$oldTime = $env:GIT_HTTP_LOW_SPEED_TIME
try {
  $env:GIT_TERMINAL_PROMPT = '0'
  if (!$oldSpeed -and !$oldTime) {
    $env:GIT_HTTP_LOW_SPEED_LIMIT = '1'
    $env:GIT_HTTP_LOW_SPEED_TIME = '15'
  }
  Invoke-SkillGit @('fetch','--quiet','--no-tags','origin','refs/heads/main:refs/remotes/origin/main') | Out-Null
  $main = Invoke-SkillGit @('rev-parse','refs/remotes/origin/main')
  $counts = (Invoke-SkillGit @('rev-list','--left-right','--count',"$($before.Head)...$main")) -split '\s+'
  $source = 'git'
} catch {
  # A public ref can confirm equality even if Git's own proxy is unavailable.
  # Never merge on an API-only check or fall back to stale remote-tracking refs.
  $main = $null
  try {
    $ref = Invoke-RestMethod -UseBasicParsing -TimeoutSec 8 -ErrorAction Stop -MaximumRedirection 0 `
      -Uri 'https://api.github.com/repos/chen0416ccc-cpu/codex-windows-fast-patch-skill/git/ref/heads/main' `
      -Headers @{ 'User-Agent'='Fast-Patch-Update'; 'Cache-Control'='no-cache' }
    if ($ref.ref -cne 'refs/heads/main' -or $ref.object.type -cne 'commit' -or
        $ref.object.sha -cnotmatch '^[0-9a-f]{40}$') { throw 'Invalid main ref' }
    $main = $ref.object.sha
    $source = 'github-api'
  } catch {
    return Write-SkillStatus 'fetch-failed' 'Cannot verify GitHub main. Check Git connectivity, proxy and remote settings.'
  }
} finally {
  $env:GIT_TERMINAL_PROMPT = $oldPrompt
  $env:GIT_HTTP_LOW_SPEED_LIMIT = $oldSpeed
  $env:GIT_HTTP_LOW_SPEED_TIME = $oldTime
}
if ($ReviewedMain -and $ReviewedMain -ine $main) { throw 'Main advanced. Review the new diff before updating.' }
$now = Get-SkillCheckoutState
if ($now.Branch -cne $before.Branch -or $now.Head -cne $before.Head) { throw 'Checkout changed during preflight.' }
if ($before.Dirty -or $now.Dirty) { return Write-SkillStatus 'local-changes' 'Preserve local edits.' $now }
if ($now.Head -ceq $main) {
  $why = if ($source -eq 'github-api') { 'Git fetch failed. The public GitHub API confirms the installed revision.' }
         else { 'Working tree matches main.' }
  return Write-SkillStatus 'current' $why $now
}
if ($now.Branch -cne 'main') { return Write-SkillStatus 'pinned' 'Preserve the selected branch or detached checkout.' $now }
if ($source -ne 'git') { return Write-SkillStatus 'fetch-failed' 'GitHub main differs. Git fetch failed, so no update was applied. Check the Git proxy.' $now }
if ([int]$counts[0] -ne 0) { return Write-SkillStatus 'separate-history' 'Review local commits separately.' $now }
if (!$ReviewedMain) {
  return Write-SkillStatus 'review-main' "Behind by $($counts[1]). Review the diff and apply this exact main SHA." $now
}
Invoke-SkillGit @('merge','--quiet','--ff-only','--no-overwrite-ignore',$main) | Out-Null
$after = Get-SkillCheckoutState
if ($after.Head -cne $main -or $after.Dirty -or $after.Branch -cne 'main') {
  throw 'The installed checkout differs from the reviewed project main.'
}
Write-SkillStatus 'updated' "Fast-forwarded from $($before.Head)." $after
