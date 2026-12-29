[CmdletBinding()]
param([Parameter(Mandatory=$true)][string]$TemporaryRoot)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'lib\registered-desktop-runtime.ps1')
. (Join-Path $PSScriptRoot 'lib\toml-config.ps1')
$tokens=$null; $errors=$null
$ast=[Management.Automation.Language.Parser]::ParseFile((Join-Path $PSScriptRoot 'install-computer-use-local.ps1'),[ref]$tokens,[ref]$errors)
if ($errors.Count) { throw 'Installer parse failed.' }
foreach ($definition in $ast.EndBlock.Statements) {
  if ($definition -is [Management.Automation.Language.FunctionDefinitionAst]) { . ([scriptblock]::Create($definition.Extent.Text)) }
}

$root = Join-Path ([IO.Path]::GetFullPath($TemporaryRoot)) ('registered-runtime-' + [guid]::NewGuid().ToString('N'))
$local = Join-Path $root 'local'
$script:package = [pscustomobject]@{ Name='OpenAI.Codex'; Status='Ok'; PackageFamilyName='OpenAI.Codex_test'; InstallLocation=(Join-Path $root 'WindowsApps\OpenAI.Codex_test') }
$paths = Get-RegisteredDesktopRuntimePaths $script:package
$userCli = Join-Path $local 'bin\1111111111111111\codex.exe'
$userCua = Join-Path $local 'runtimes\cua_node\1111111111111111\bin'
$userRepl = Join-Path $userCua 'node_repl.exe'
$desktop = Join-Path $script:package.InstallLocation 'app\ChatGPT.exe'
$config = Join-Path $root 'home\config.toml'
New-Item -ItemType Directory -Force -Path $paths.Bin,(Split-Path $userCli -Parent),$userCua,(Split-Path $config -Parent) | Out-Null
[IO.File]::WriteAllText($paths.Cli,'current CLI')
[IO.File]::WriteAllText($paths.Node,'current Node')
[IO.File]::WriteAllText($paths.NodeRepl,'current REPL')
Copy-Item -LiteralPath $paths.Cli -Destination $userCli
Copy-Item -LiteralPath $paths.NodeRepl -Destination $userRepl
Copy-Item -LiteralPath $paths.Node -Destination $userCua
# The test does not run a fake Node executable. Use the interpreter as the
# extracted/package Node fixture so the production --version probe also runs.
Copy-Item -LiteralPath (Get-Command node.exe -ErrorAction Stop).Source -Destination $paths.Node -Force
Copy-Item -LiteralPath $paths.Node -Destination $userCua -Force

function Assert([bool]$Condition,[string]$Message) { if (-not $Condition) { throw $Message }; $script:checks++ }
function Reject([scriptblock]$Action,[string]$Message) {
  try { & $Action | Out-Null } catch {
    Assert ($_.Exception.Message -like $Message) "Unexpected rejection: $($_.Exception.Message)"
    return
  }
  throw "Expected rejection: $Message"
}
function Get-AppxPackage { [CmdletBinding()]param($Name); if ($Name -cne 'OpenAI.Codex') { throw 'Wrong package lookup' }; $script:package }
function Get-AppxPackageManifest { [CmdletBinding()]param($Package); $script:appManifest }
function Get-CimInstance { [CmdletBinding()]param($ClassName,$Filter); $script:processes }
function Proc($id,$parent,$path,$argsText='') {
  [pscustomobject]@{ ProcessId=$id; ParentProcessId=$parent; Name=(Split-Path $path -Leaf); ExecutablePath=$path
    CommandLine=$argsText; CreationDate=[DateTime]::new(2026,1,1).AddSeconds($id); SessionId=1 }
}
$script:checks = 0
$script:appManifest = [xml]'<Package><Applications><Application Id="App" Executable="app\ChatGPT.exe"/></Applications></Package>'
$script:processes = @((Proc 1 0 $desktop),(Proc 2 1 $paths.Cli 'codex.exe app-server'),
  (Proc 3 2 $paths.NodeRepl),(Proc 4 0 $userCli 'codex.exe app-server'),(Proc 5 4 $userRepl))
$inventory = Get-CurrentCodexAppServerRuntimeInventory -LocalCodexRoot $local -CodexHomeRoot (Split-Path $config -Parent)
Assert ($inventory.Layout -ceq 'package-backed' -and $inventory.CodexCliPath -ceq $paths.Cli -and
  $inventory.NodeReplPath -ceq $paths.NodeRepl) 'Package-backed session selected a historical user copy.'
[IO.File]::WriteAllText($config,"[mcp_servers.node_repl.env]`nCODEX_CLI_PATH = '$($paths.Cli)'`n")
$before = (Get-FileHash -LiteralPath $config).Hash
$null = Repair-CodexExecutorRuntime $inventory (Split-Path $config -Parent) -SkipEnvironment
Assert ((Get-FileHash -LiteralPath $config).Hash -eq $before -and -not (Test-Path (Join-Path (Split-Path $config -Parent) 'backups'))) 'Package layout attempted a CLI pin rewrite.'
[IO.File]::WriteAllText($config,"[mcp_servers.node_repl.env]`nCODEX_CLI_PATH = '$userCli'`n")
Reject { Repair-CodexExecutorRuntime $inventory (Split-Path $config -Parent) -SkipEnvironment } '*persisted CLI pin differs*'
$script:processes += Proc 6 2 $userRepl
Reject { Get-CurrentCodexAppServerRuntimeInventory -LocalCodexRoot $local } '*Mixed or ambiguous*'
$reusedParent = Proc 7 0 $desktop
$lateBackend = Proc 2 7 $paths.Cli 'codex.exe app-server'
$unrelated = Get-DesktopProcessRuntimeEvidence $desktop @($reusedParent,$lateBackend,(Proc 3 2 $paths.NodeRepl))
Assert ($unrelated.Backends.Count -eq 0 -and $unrelated.NodeRepls.Count -eq 0) 'A reused Desktop PID was treated as a verified ancestor.'
$unknownParent = Proc 1 0 $desktop
$unknownParent.CreationDate = $null
$unrelated = Get-DesktopProcessRuntimeEvidence $desktop @($unknownParent,(Proc 2 1 $paths.Cli 'codex.exe app-server'))
Assert ($unrelated.Backends.Count -eq 0) 'A Desktop process with unknown creation time was trusted.'
$script:processes = @((Proc 1 0 $desktop),(Proc 2 1 $userCli 'codex.exe app-server'),(Proc 3 2 $userRepl))
$extracted = Get-CurrentCodexAppServerRuntimeInventory -LocalCodexRoot $local -CodexHomeRoot (Split-Path $config -Parent)
Assert ($extracted.Layout -ceq 'extracted' -and $extracted.CodexCliPath -ceq $userCli -and $extracted.NodeReplPath -ceq $userRepl) 'The established extracted layout no longer resolves.'

$relative = 'app\resources\plugins\openai-bundled\plugins\chrome\extension-host\windows\x64\extension-host.exe'
$expectedHost = Join-Path $script:package.InstallLocation $relative
New-Item -ItemType Directory -Force -Path (Split-Path $expectedHost -Parent) | Out-Null
[IO.File]::WriteAllText($expectedHost,'current Chrome host')
$script:appManifest = [xml]@"
<Package xmlns:x="fixture-namespace"><Applications><Application Id="CodexChromeNativeHost">
<Extensions><x:Extension Category="windows.appExecutionAlias" Executable="$relative" EntryPoint="Windows.FullTrustApplication">
<x:AppExecutionAlias><x:ExecutionAlias Alias="codex-chrome-native-host.exe"/></x:AppExecutionAlias>
</x:Extension></Extensions></Application></Applications></Package>
"@
$alias = Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps\OpenAI.Codex_test\codex-chrome-native-host.exe'
$script:aliasData = @('OpenAI.Codex_test','OpenAI.Codex_test!CodexChromeNativeHost',$expectedHost,'0','')
function Get-AppExecutionAliasData { param($HostPath); return ,$script:aliasData }
Test-PackageChromeHostAlias $alias $inventory
$script:checks++
Reject { Test-PackageChromeHostAlias 'C:\fake\codex-chrome-native-host.exe' $inventory } '*current package family*'
foreach ($index in 0,1,2) {
  $previous = $script:aliasData[$index]
  $script:aliasData[$index] = 'unrelated'
  Reject { Test-PackageChromeHostAlias $alias $inventory } '*does not resolve to the host*'
  $script:aliasData[$index] = $previous
}
$null = $script:appManifest.SelectSingleNode("//*[local-name()='Extension']").SetAttribute('Executable','app\wrong.exe')
Reject { Test-PackageChromeHostAlias $alias $inventory } '*does not declare the expected Chrome host*'
$probe = Join-Path $root 'probe.cjs'
[IO.File]::WriteAllText($probe, @'
const fs = require('fs');
const cli = process.argv.at(-1);
if (fs.readFileSync(cli, 'utf8') !== 'current CLI') process.exit(1);
console.log(cli);
'@)
$node = (Get-Command node.exe -ErrorAction Stop).Source
foreach ($view in @('', 'webview.asar')) {
  $used = Invoke-DesktopModelProbe -NodePath $node -Probe $probe -CliPath $paths.Cli -WebviewPath $view
  Assert ($LASTEXITCODE -eq 0 -and $used -and $used -ne $paths.Cli -and -not (Test-Path -LiteralPath $used)) 'WindowsApps probe must run against an exact temporary copy and remove it'
}
$direct = Invoke-DesktopModelProbe -NodePath $node -Probe $probe -CliPath $userCli
Assert ($LASTEXITCODE -eq 0 -and $direct -eq $userCli -and (Test-Path -LiteralPath $direct)) 'Extracted CLI must be used in place'
Assert ((Resolve-DesktopProbeNode $paths.Node) -eq $node) 'Prefer working PATH Node over WindowsApps'
$extractedNode = Join-Path $userCua 'node.exe'
Assert ((Resolve-DesktopProbeNode $extractedNode) -eq $extractedNode) 'Preserve extracted runtime preference'
$savedPath = $env:PATH
try {
  $env:PATH = $env:SystemRoot + '\System32'
  Assert ((Resolve-DesktopProbeNode $paths.Node) -eq $paths.Node) 'Package Node must work without PATH Node'
  Reject { Resolve-DesktopProbeNode (Join-Path $root 'missing.exe') } '*No runnable node.exe*'
  $env:PATH = Split-Path -Parent $userCli
  Copy-Item -LiteralPath (Join-Path $env:SystemRoot 'System32\where.exe') -Destination (Join-Path $env:PATH 'node.exe')
  Assert ((Resolve-DesktopProbeNode $paths.Node) -eq $paths.Node) 'A broken external Node must not hide package Node'
} finally { $env:PATH = $savedPath }
Assert ((Get-DesktopFastReplayRequests '26.1212.4238.1') -eq 4) '4238 retains four request paths'
Assert ((Get-DesktopFastReplayUi '26.1212.4238.1') -eq 6) '4238 retains six UI paths'
foreach ($v in @('26.1215.4371.0','26.1215.5372.1','26.1215.8310.1','26.1215.9514.2')) {
  Assert ((Get-DesktopFastReplayRequests $v) -eq 7) "Seven request paths required for $v"
  Assert ((Get-DesktopFastReplayUi $v) -eq 6) "Six UI paths required for $v"
}
foreach ($v in @('26.1218.5643.1','26.1218.6710.1','26.1218.14179.1')) {
  Assert ((Get-DesktopFastReplayRequests $v) -eq 1) "$v consolidates to one request path"
  Assert ((Get-DesktopFastReplayUi $v) -eq 1) "$v consolidates to one UI path"
}
Assert ((Get-DesktopFastReplayRequests '1.2.3.4') -eq 0) 'Unrelated releases have no inferred replay'
Assert ((Get-DesktopFastReplayUi '1.2.3.4') -eq 0) 'Unrelated releases have no inferred UI replay'
Write-Output "Registered Desktop runtime tests passed: $script:checks checks"
