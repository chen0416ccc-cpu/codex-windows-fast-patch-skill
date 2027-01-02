[CmdletBinding()]
param([ValidateSet('26.1123.92249','26.1123.101703','26.1201.41126','26.1209.21633','26.1209.22210','26.1209.41427','26.1212.21740','26.1212.32238','26.1212.42035','26.1215.22330','26.1215.40051','26.1215.41732','26.1215.61830','26.1215.71434','26.1218.42203','26.1218.51550','26.1218.102019','26.1218.151242')][string]$PluginVersion = '26.1123.92249')
$ErrorActionPreference = 'Stop'
$tokens = $null
$errors = $null
$ast = [System.Management.Automation.Language.Parser]::ParseFile((Join-Path $PSScriptRoot 'install-computer-use-local.ps1'), [ref]$tokens, [ref]$errors)
if ($errors.Count) { throw 'Installer parse failed' }
foreach ($statement in $ast.EndBlock.Statements) {
  if ($statement -is [System.Management.Automation.Language.FunctionDefinitionAst]) {
    . ([scriptblock]::Create($statement.Extent.Text))
  }
}
$script:checks = 0
$script:version = $PluginVersion
$script:installerHash = '12BF0600D5EFD75E168FF8E1FDCB435F57813BAAD46BB8AC22C11207A7384988'
$script:hostHash = 'E56779986FB4284D878E5FA4516B74121D7D6CDB66C03A8E7C856A074217A535'
if ($PluginVersion -eq '26.1123.101703') { $script:hostHash = '8A156C07C5A5DEF4C73A522A6C47603EB106B1787E16C01573C8389A62CB7AB2' }
if ($PluginVersion -eq '26.1201.41126') {
  $script:hostHash = '2C0A183255759A2C72E3776578B2708D995CF799A0B33958B0FAEAADA844933D'
  $script:installerHash = 'D0686F4C734B46E52445D95067D4CA2D71FA70155B9DDFC83F78FDCAC7CC06F7'
}
if ($PluginVersion -eq '26.1209.21633') {
  $script:hostHash = '2F44B758F486FBC748A7C01295C0BF1E9CA3758C87AEEB072249ACFA8964C83F'
  $script:installerHash = 'C2D49DC2F5691781672056EDB1AA7F56A3E1E96E624235708D0E235894FD55C1'
}
if ($PluginVersion -eq '26.1209.22210') {
  $script:hostHash = '685B731B7B18691FD088B1518DF228EE5B73F587D7046C7E0CD24A823E20AD1F'
  $script:installerHash = 'C2D49DC2F5691781672056EDB1AA7F56A3E1E96E624235708D0E235894FD55C1'
}
if ($PluginVersion -eq '26.1209.41427') {
  $script:hostHash = 'C21F5E2D6F1DF81FAEBF6B226BCCAFC069F2928A32E4321E84130496DC902003'
  $script:installerHash = 'C2D49DC2F5691781672056EDB1AA7F56A3E1E96E624235708D0E235894FD55C1'
}
if ($PluginVersion -eq '26.1212.21740') {
  $script:hostHash = 'D4BE687BEADF7D0212DFE77ED8AAAA6229F5812734B767AF56EAAEE361FA944E'
  $script:installerHash = 'CD13339618720179E32844221EF47C72B51C863267512089CFE926E0EF1DD3CF'
}
if ($PluginVersion -eq '26.1212.32238') {
  $script:hostHash = '151AF5036DE4F9C229980FBEC985C32F96FA35ADE6DF9E37BBC4AD015315D86C'
  $script:installerHash = 'CD13339618720179E32844221EF47C72B51C863267512089CFE926E0EF1DD3CF'
}
if ($PluginVersion -eq '26.1212.42035') {
  $script:hostHash = '5A7C921C411E7B8E4925A5729FAA5243CE0F6FB2B5C20925421A746D9D88FC67'
  $script:installerHash = 'CD13339618720179E32844221EF47C72B51C863267512089CFE926E0EF1DD3CF'
}
if ($PluginVersion -eq '26.1215.22330') {
  $script:hostHash = '207C8DC48A2DF4326C2B1E89C2DDB454397608F75FFE729DC351FC3732EE29DF'
  $script:installerHash = 'CD13339618720179E32844221EF47C72B51C863267512089CFE926E0EF1DD3CF'
}
if ($PluginVersion -eq '26.1215.40051') {
  $script:hostHash = '69B6CCCD2E226907AE52D7B74E0ACE9F1666B53290A7D56A9A904FEE3BAB107E'
  $script:installerHash = 'CD13339618720179E32844221EF47C72B51C863267512089CFE926E0EF1DD3CF'
}
if ($PluginVersion -eq '26.1215.41732') {
  $script:hostHash = 'A748990235776929EA51C379D7AEBEEE78D23FFAC559AC6BADE1A6D43CBB7457'
  $script:installerHash = 'CD13339618720179E32844221EF47C72B51C863267512089CFE926E0EF1DD3CF'
}
if ($PluginVersion -eq '26.1215.61830') {
  $script:hostHash = 'E2E48407051670D1EFA2AF68A152A2989DE59F34C17A6675D2EA66FA9188C1EC'
  $script:installerHash = 'CD13339618720179E32844221EF47C72B51C863267512089CFE926E0EF1DD3CF'
}
if ($PluginVersion -eq '26.1215.71434') {
  $script:hostHash = '9B90567BFD709427E12C280F0E4DBF40638086BF34D285A92806CBCCF76C207E'
  $script:installerHash = 'CD13339618720179E32844221EF47C72B51C863267512089CFE926E0EF1DD3CF'
}
if ($PluginVersion -eq '26.1218.42203') {
  $script:hostHash = 'A8DCE5F663809C97242381345A6955FCC6118B84EE7D5BB58437328ECBAEED69'
  $script:installerHash = 'CD13339618720179E32844221EF47C72B51C863267512089CFE926E0EF1DD3CF'
}
if ($PluginVersion -eq '26.1218.51550') {
  $script:hostHash = '87C9758F4C15F6B144795DAD181267DA0D8BBA158EE4918169002C5B452DD0D1'
  $script:installerHash = 'CD13339618720179E32844221EF47C72B51C863267512089CFE926E0EF1DD3CF'
}
if ($PluginVersion -eq '26.1218.102019') {
  $script:hostHash = 'E94A0A3D1D85B9DE8ABF4B3B5B2898C1DA5FC853C5885DF507110C7DAA292840'
  $script:installerHash = 'CD13339618720179E32844221EF47C72B51C863267512089CFE926E0EF1DD3CF'
}
if ($PluginVersion -eq '26.1218.151242') {
  $script:hostHash = 'B7481FBC995F0BBBC7EB2F574EC385C38A37EF55DCA90D2C67DFBC85ECE3DF3E'
  $script:installerHash = 'CD13339618720179E32844221EF47C72B51C863267512089CFE926E0EF1DD3CF'
}
$servicePaths = @('C:\fixture\resources\plugins\openai-bundled\plugins\chrome\scripts\browser-service.mjs', 'C:\fixture\cache\scripts\browser-service.mjs')
$script:missing = $servicePaths
$script:mismatch = $null
$script:cacheVersion = $script:version
function Test-Path { param($LiteralPath, $PathType) return $LiteralPath -notin @($script:missing) }
function Get-FileHash {
  param($LiteralPath, $Algorithm)
  return [pscustomobject]@{ Hash = $(if ($LiteralPath.EndsWith('.mjs')) { $script:installerHash } else { $script:hostHash }) }
}
function Get-PluginVersion { param($Root) if ($Root -eq 'C:\fixture\cache') { return $script:cacheVersion }; return $script:version }
function Test-FilesMatchByContent { param($Left, $Right) return $Left -ne $script:mismatch }
function Write-Log { param($Message) }
function Check($Actual, $Expected) {
  if ($Actual -cne $Expected) { throw "Expected $Expected, got $Actual" }
  $script:checks++
}
function Reject([scriptblock]$Action, [string]$Pattern) {
  try { & $Action } catch { if ($_.Exception.Message -notlike $Pattern) { throw }; $script:checks++; return }
  throw 'Expected rejection'
}
$inventory = [pscustomobject]@{ PackageResourcesRoot = 'C:\fixture\resources' }
$cache = 'C:\fixture\cache'
Check (Get-ChromeNativeHostLayout $cache $inventory) 'manifest-only'
Check (Get-ChromeNativeHostLayout $cache ([pscustomobject]@{})) 'legacy-v2'
$script:version = '26.1112.1'
Check (Get-ChromeNativeHostLayout $cache $inventory) 'legacy-v2'
$script:version = $PluginVersion
$pinnedHash = $script:installerHash
$script:installerHash = 'unknown'
Check (Get-ChromeNativeHostLayout $cache $inventory) 'legacy-v2'
$script:installerHash = $pinnedHash
$pinnedHost = $script:hostHash
$script:hostHash = 'unknown'
Reject { Get-ChromeNativeHostLayout $cache $inventory } '*host differs*'
$script:hostHash = $pinnedHost
foreach ($relative in @('scripts\installManifest.mjs', 'extension-host\windows\x64\extension-host.exe', 'scripts\browser-client.mjs', 'scripts\extension-ids.json')) {
  $script:mismatch = Join-Path $cache $relative
  Reject { Get-ChromeNativeHostLayout $cache $inventory } '*cache differs*'
}
foreach ($servicePath in $servicePaths) {
  $script:missing = @($servicePaths | Where-Object { $_ -ne $servicePath })
  Reject { Get-ChromeNativeHostLayout $cache $inventory } '*Unexpected plugin-local browser service*'
}
$script:missing = $servicePaths
$script:mismatch = $null
$script:cacheVersion = 'old'
Reject { Get-ChromeNativeHostLayout $cache $inventory } '*cache version differs*'
$script:cacheVersion = $script:version
function Get-ChromeNativeHostV2AcceptableResources { throw 'Legacy v2 must not be read or written for pinned manifest-only layout' }
Update-ChromeNativeHostV2State $cache $inventory 'C:\fixture\home'
$script:checks++
Test-ChromeNativeHostV2State $cache $inventory 'C:\fixture\home'
$script:checks++
Write-Output "Manifest-only Chrome layout tests passed: $script:checks assertions"
