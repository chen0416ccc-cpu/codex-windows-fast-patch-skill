[CmdletBinding()]
param(
  [Parameter(Mandatory=$true)][string]$SourceAsarRoot,
  [Parameter(Mandatory=$true)][string]$TemporaryRoot,
  [string]$SplitResourcesRoot
)
$ErrorActionPreference='Stop'
$script:patcherRoot=$PSScriptRoot
$source=[IO.Path]::GetFullPath($SourceAsarRoot)
$root=Join-Path ([IO.Path]::GetFullPath($TemporaryRoot)) ('desktop-dispatch-'+[guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $root -Force|Out-Null
$ast=[Management.Automation.Language.Parser]::ParseFile(
  (Join-Path $PSScriptRoot 'patch_codex_fast_mode_windows_msix.ps1'),[ref]$null,[ref]$null)
foreach($name in @('Fail','Get-RequiredCommand','Write-PatcherFiles','Invoke-NodePatcher','Invoke-PatchAppAsar')) {
  $function=$ast.Find({param($node)
    $node -is [Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq $name
  },$true)
  if(-not $function){throw "Missing patcher function: $name"}
  Invoke-Expression $function.Extent.Text.Replace('$PSScriptRoot','$script:patcherRoot')
}
function Write-Log([string]$Message){$script:reports.Add($Message)}
function Invoke-NpxAsar([string]$Action,[string]$Source,[string]$Target) {
  if($Action -ne 'extract'){throw 'Dry-run dispatcher attempted repacking'}
  New-Item -ItemType Directory -Path $Target|Out-Null
  if ($SplitResourcesRoot) {
    Copy-Item -LiteralPath (Join-Path $script:source '.vite') -Destination $Target -Recurse
  } else {
    Get-ChildItem -LiteralPath $script:source -Force|Copy-Item -Destination $Target -Recurse
  }
}
$CustomModels=@('fixture-model')
$DryRun=$true
$LogPrefix='fixture'
$names=@($ast.ParamBlock.Parameters.Name.VariablePath.UserPath|Where-Object{($_ -like 'Only*' -or $_ -like 'Patch*') -and $_ -ne 'OnlyToolGates'})
$checks=0
$variants = Get-Content -LiteralPath (Join-Path $PSScriptRoot 'desktop-2612155372-model-variants.json') -Raw | ConvertFrom-Json
$sevenPaths = @('26.1215.4371.0','26.1215.5372.0') + @($variants.version)
try {
  foreach($mode in @('full','models','marketplace','heartbeat','full-heartbeat')) {
    foreach($name in $names){Set-Variable -Name $name -Value $false -Scope Script}
    switch($mode) {
      'models' {$OnlyModelExperience=$true}
      'marketplace' {$OnlyBundledMarketplaceCopy=$true}
      'heartbeat' {$OnlyThreadAutomations=$true}
      'full-heartbeat' {$PatchThreadAutomations=$true}
    }
    $script:reports=[Collections.Generic.List[string]]::new()
    $work=Join-Path $root $mode
    $app=Join-Path $work 'app'
    New-Item -ItemType Directory -Path (Join-Path $app 'resources') -Force|Out-Null
    if ($SplitResourcesRoot) {
      Copy-Item -LiteralPath (Join-Path $SplitResourcesRoot 'webview.asar') -Destination (Join-Path $app 'resources\webview.asar')
    }
    if(Invoke-PatchAppAsar $app $app $work){throw 'DryRun requested package replacement'}
    $entry=$reports|Where-Object{$_ -match '^(Pinned desktop|Model Experience pinned desktop|bundled marketplace copy pinned desktop|Thread automation instructions) patch result:'}
    if(-not $entry){throw "Dispatcher skipped the pinned $mode profile"}
    $desktopLine = @($entry | Where-Object { $_ -match '^(Pinned desktop|Model Experience pinned desktop)' })[0]
    $version = if ($desktopLine) { ($desktopLine.Substring($desktopLine.IndexOf(':')+1) | ConvertFrom-Json).version }
    $needsFast = $mode -in @('full','models','full-heartbeat') -and ($version -in $sevenPaths -or $version -in @('26.1212.4238.0','26.1218.5643.0','26.1218.6710.0','26.1218.14179.0'))
    $replays=@($reports | Where-Object {$_ -like 'Desktop Fast fixture replay: *'})
    if($replays.Count -ne [int]$needsFast){throw "Unexpected Desktop Fast replay count for $mode"}
    if($needsFast){
      $fast=($replays[0].Substring('Desktop Fast fixture replay: '.Length)|ConvertFrom-Json).desktopFast
      $expectedUi = if ($version -in @('26.1218.5643.0','26.1218.6710.0','26.1218.14179.0')) {1} else {6}
      $expectedReq = if ($version -in @('26.1218.5643.0','26.1218.6710.0','26.1218.14179.0')) {1} elseif ($version -in $sevenPaths) {7} else {4}
      if($fast.ui -ne $expectedUi -or $fast.requests -ne $expectedReq -or $fast.explicitFast -ne 'priority'){throw 'Incomplete Desktop Fast replay'}
      $checks++
    }
    foreach($line in $entry) {
      $report=$line.Substring($line.IndexOf(':')+1)|ConvertFrom-Json
      if($report.file) {
        if($report.status -ne 'patched' -and -not ($report.version -in @('26.1201.5006.0','26.1209.2770.0','26.1209.5187.0','26.1212.2500.0','26.1215.2850.0','26.1215.4371.0','26.1215.5372.0','26.1218.5643.0','26.1218.6710.0','26.1218.14179.0') -and $report.status -eq 'already-open-native')){throw 'Unexpected original heartbeat status'}
      } else {
        $changed=@($report.files|Where-Object status -eq 'patched'); if($changed.Count -eq 0){throw 'Original desktop files were not patched'}; if(@($changed | Where-Object { $_.file -eq '.vite/build/app-server-host.js' }).Count -gt 0){throw 'Tool policy asset was unexpectedly run through desktop layout patcher'}
        if($mode -eq 'models' -and @($report.files.kinds|Where-Object{$_ -eq 'trusted-paths'}).Count){throw 'Model-only mode included trust edits'}
        if($mode -eq 'marketplace' -and $report.files.Count -ne 1){throw 'Marketplace-only mode changed unrelated files'}
      }
      $checks++
    }
    if(Test-Path -LiteralPath (Join-Path $work 'app.asar')){throw 'DryRun repacked an ASAR'}
    $checks++
  }
  Write-Output "PINNED_DESKTOP_DISPATCH_PASSED checks=$checks modes=5"
} finally {
  $full=[IO.Path]::GetFullPath($root)
  $parent=[IO.Path]::GetFullPath($TemporaryRoot).TrimEnd('\')
  if((Split-Path -Parent $full) -ine $parent){throw 'Temporary cleanup path mismatch'}
  Remove-Item -LiteralPath $full -Recurse -Force
}
