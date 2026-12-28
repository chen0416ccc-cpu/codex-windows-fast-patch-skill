# Run the provider launch check against a synthetic process timeline only.
$ErrorActionPreference='Stop'
$source=Join-Path $PSScriptRoot 'lib\install-provider-routing.ps1'
$parseErrors=$null
$ast=[Management.Automation.Language.Parser]::ParseFile($source,[ref]$null,[ref]$parseErrors)
$functions=@($ast.FindAll({param($a) $a -is [Management.Automation.Language.FunctionDefinitionAst] -and $a.Name -eq 'Start-VerifiedProviderDesktop'},$false))
if($parseErrors -or $functions.Count -ne 1){throw 'Missing provider launch check'}
. ([scriptblock]::Create($functions[0].Extent.Text))
$self=[pscustomobject]@{SessionId=1}
$pkg=[pscustomobject]@{PackageFullName='test_1';Status='Ok';InstallLocation='C:\test_pkg'}
$entry=[pscustomobject]@{ProcessName='ChatGPT';Executable='C:\test_pkg\app\ChatGPT.exe'}
function Write-Log([string]$Message){}
function Start-Sleep([int]$Seconds){$script:tick+=$Seconds}
function Start-InstalledAppxPackage($Package){
  if($Package.PackageFullName -cne 'test_1'){throw 'Wrong package'}
  $script:calls++
}
function Get-DesktopPackage {
  if($case -eq 'changed'){return [pscustomobject]@{PackageFullName='test_2';Status='Ok'}}
  return $pkg
}
function Get-Process([string]$Name){
  $ui=$Name -eq 'ChatGPT'
  if($case -in 'missing','changed'){return}
  if($case -eq 'retry' -and ($calls -lt 2 -or $tick -lt 80)){return}
  if($case -eq 'cold' -and !$ui -and $tick -lt 80){return}
  if($case -eq 'no-core' -and !$ui){return}
  if($case -eq 'core-only' -and $ui){return}
  $p=if($ui){$entry.Executable}else{'C:\test_pkg\app\resources\codex.exe'}
  if($case -eq 'wrong-path'){$p=$p.Replace('test_pkg','other')}
  $session=if($case -eq 'wrong-session'){2}else{1}
  $processId=if($case -eq 'replaced' -and $tick -lt 5){111}else{222}
  $handle=if(!$ui -or $case -eq 'hidden' -or ($case -eq 'cold' -and $tick -lt 70)){0}else{42}
  [pscustomobject]@{Id=$processId;Path=$p;SessionId=$session;MainWindowHandle=$handle}
}
function Test-Activation($case,[int]$expectedCalls,[int]$at,[string]$failure=''){
  $script:tick=0
  $script:calls=0
  $state=@{desktopPid=123;coreSeen=$true;windowSeen=$true}
  $errorText=''
  try{Start-VerifiedProviderDesktop -Package $pkg -Entry $entry}catch{$errorText=$_.Exception.Message}
  if($calls -ne $expectedCalls -or $tick -ne $at -or
    ($failure -and ($errorText -notlike "$failure*" -or $state.desktopPid)) -or
    (!$failure -and ($errorText -or !$state.windowSeen -or !$state.coreSeen -or $state.desktopPid -ne 222))){
    throw "$case calls=$calls tick=$tick desktop=$($state.desktopPid) error=$errorText"
  }
  Write-Output "PASS $case calls=$calls elapsed=$tick"
}
Test-Activation normal 1 8
Test-Activation cold 1 88
Test-Activation retry 2 88
Test-Activation replaced 1 13
Test-Activation changed 1 25 'Package changed'
foreach($c in 'no-core','core-only','hidden'){Test-Activation $c 1 120 'No stable'}
foreach($c in 'missing','wrong-path','wrong-session'){Test-Activation $c 2 120 'No stable'}
