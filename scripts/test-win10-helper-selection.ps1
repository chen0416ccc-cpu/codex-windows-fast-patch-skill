$ErrorActionPreference = 'Stop'
$scriptPath = Join-Path $PSScriptRoot 'patch-computer-use-helper-win10.ps1'
$ast = [Management.Automation.Language.Parser]::ParseFile($scriptPath, [ref]$null, [ref]$null)
$fn = $ast.Find({param($n)
  $n -is [Management.Automation.Language.FunctionDefinitionAst] -and $n.Name -eq 'Resolve-ActiveCuaBin'
}, $true)
. ([scriptblock]::Create($fn.Extent.Text))
$paths = @{Cli='C:\package\codex.exe'; Bin='C:\package\bin'; NodeRepl='C:\package\bin\node_repl.exe'}
$local = Join-Path $env:LOCALAPPDATA 'OpenAI\Codex\runtimes\cua_node\active\bin'
$repl = Join-Path $local 'node_repl.exe'
function Test-Selection([string[]]$Backends, [string[]]$Repls, [string]$Expected) {
  $result = $null
  try { $result = Resolve-ActiveCuaBin $paths @{Backends=$Backends; NodeRepls=$Repls} }
  catch {
    if ($Expected -or $_.Exception.Message -notlike '*-HelperPath*') { throw }
    return
  }
  if (-not $Expected -or $result -ine $Expected) { throw "Unexpected helper directory $result" }
}
Test-Selection @($paths.Cli) @() $paths.Bin
Test-Selection @($paths.Cli) @($paths.NodeRepl) $paths.Bin
Test-Selection @('external') @($repl) $local
Test-Selection @() @()
Test-Selection @('external') @()
Test-Selection @($paths.Cli) @($repl)
Test-Selection @('external') @($paths.NodeRepl)
Test-Selection @('external','ambiguous') @($repl)
Test-Selection @('external') @($repl,$paths.NodeRepl)
Test-Selection @('external') @('C:\other\bin\node_repl.exe')
Write-Output 'Win10 helper selection passed 10 cases'
