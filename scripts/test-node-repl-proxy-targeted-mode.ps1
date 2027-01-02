$ErrorActionPreference='Stop'
$scriptPath=Join-Path $PSScriptRoot 'patch_codex_fast_mode_windows_msix.ps1'
$tokens=$null; $errors=$null
$ast=[Management.Automation.Language.Parser]::ParseFile($scriptPath,[ref]$tokens,[ref]$errors)
if($errors.Count){throw 'Patch script parse failed.'}
foreach($name in @('Assert-ComputerUseSurfaceOptions','Patch-ChromePluginWindowsRegistryParsing','Get-SplitProxyProfile')){
    $definition=$ast.Find({param($node)$node -is [Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq $name},$true)
    if(-not $definition){throw "Missing function: $name"}
    . ([scriptblock]::Create($definition.Extent.Text))
}
function Fail([string]$Message){throw $Message}
$OnlyNodeReplProxyEnv=$true
$flags=@('OnlyComputerUseSurface','OnlyBundledMarketplaceCopy','OnlyModelExperience','AddLocalPluginMarketplace','VerifyFastModeRequest','PatchWindows10ScreenshotHelper','PatchWindowsStoreUpdateFallback')
foreach($flag in $flags){Set-Variable -Name $flag -Value $false}
Assert-ComputerUseSurfaceOptions
foreach($flag in $flags){
    Set-Variable -Name $flag -Value $true
    $rejected=$false
    try{Assert-ComputerUseSurfaceOptions}catch{if($_.Exception.Message -match 'OnlyNodeReplProxyEnv'){$rejected=$true}else{throw}}
    if(-not $rejected){throw "Unexpected mixed-mode acceptance: $flag"}
    Set-Variable -Name $flag -Value $false
}
if((Patch-ChromePluginWindowsRegistryParsing 'no-files-needed') -ne 'skipped-targeted-node-repl-proxy-env'){throw 'Unrelated registry patch was not skipped.'}
Write-Output 'NODE_REPL_PROXY_TARGETED_MODE_PASSED valid=1 conflicting_options=7 registry_skip=1'
$OnlyNodeReplProxyEnv=$false
$OnlyComputerUseSurfaceAndProxyEnv=$true
$combinedFlags=$flags+@('OnlyNodeReplProxyEnv')
Assert-ComputerUseSurfaceOptions
foreach($flag in $combinedFlags){
    Set-Variable -Name $flag -Value $true
    $rejected=$false
    try{Assert-ComputerUseSurfaceOptions}catch{if($_.Exception.Message -match 'OnlyComputerUseSurfaceAndProxyEnv'){$rejected=$true}else{throw}}
    if(-not $rejected){throw "Unexpected combined-mode acceptance: $flag"}
    Set-Variable -Name $flag -Value $false
}
if((Patch-ChromePluginWindowsRegistryParsing 'no-files-needed') -ne 'skipped-targeted-computer-use-surface-and-proxy-env'){throw 'Combined mode did not skip unrelated registry patch.'}
Write-Output 'CUA_AND_PROXY_TARGETED_MODE_PASSED valid=1 conflicting_options=8 registry_skip=1'

# Exercise production orchestration without extracting or installing a real package.
$definition = $ast.Find({param($node) $node -is [Management.Automation.Language.FunctionDefinitionAst] -and $node.Name -eq 'Invoke-PatchAppAsar'}, $true)
$body = $definition.Extent.Text.Replace('$PSScriptRoot', ("'" + $PSScriptRoot.Replace("'", "''") + "'"))
. ([scriptblock]::Create($body))
$testRoot = Join-Path ([IO.Path]::GetTempPath()) ('proxy-mode-' + [guid]::NewGuid().ToString('N'))
$testRoot = [IO.Path]::GetFullPath($testRoot)
$script:proxyFixture = 'const hints=["NODE_REPL_NODE_MODULE_DIRS","NODE_REPL_TRUSTED_CODE_PATHS"]; function env(n){let p=n;let e=`CODEX_WINDOWS_REGISTERED_CORE`;p=[...new Set([...n,e])];return p}'
$script:sourceProxyPatcher = Join-Path $PSScriptRoot 'patch-node-repl-proxy-env.cjs'
function Write-Log([string]$Message) {}
function Get-RequiredCommand([string]$Name) { Get-Command $Name -ErrorAction Stop }
$script:splitFixtures = @{
    5187 = @{
        Original = '36ACCA2D6950AB55FDD3BC3ECE373D034CC931FB5EC219C0E454A41A9D9A1C27'
        Patched = 'B0C32F5BF12C7A30A4C5B182A7997078EEEADA891672D2443499502F4AF4328B'
        OriginalHost = 'ADA453372CA46D25FB296970B793FD2D0B76870C1CFC7591A208161858171B55'
        PatchedHost = '0432A30CA400C0F2CCF62CEDB0F7464D04F77784971151295446DE05071A0B4E'
        Webview = '89BEE22FAC860B7A7787EFC288BFEC858D3CAF77169564DD3026C7862768825D'
    }
    2500 = @{
        Original = '1624E6648E2C1101286BB260797BCF1C6F7253DA3313234D5B221474B0E01608'
        Patched = '860AD337A2A92B767FE460A3771A1FBB7245A5765954C5EDCB000D257CB535B2'
        OriginalHost = '03813C47C06889AD011D1F388A33DC16AA9B1013230A440CBA0F3258E1575BD9'
        PatchedHost = '98B5B115C8D039525B055595DC94E2F8B7D6DBCA255A2BFF82A017F91CCD2A1E'
        Webview = '825A89CDFADFCFF02B55AFCB20C02E34811DF5FAE83BCD4024F3335B729C9B13'
    }
    4238 = @{
        Original = '3037E1C0B361F13E5150AF8FC0D64C103A85C821971F241EAA36A46A83EF8023'
        Patched = '670EAE774DEA54B5E68BCEABDA2C47D3D13E97C507AAA3AB47ACBCC858BB7F16'
        OriginalHost = 'C570339ED2962E0DCFBE51483433EC67B007B919C9490DEBB8CE2066E5D1571F'
        PatchedHost = '05785179493C81FCBBFCD65909F2AD3A0BCE39A95340ED1E85C365BA56ED0753'
        Webview = 'E40EEADCDB710DD4539E6DBA7D788191008DCCB8251019291DA2C30E8DB407DA'
    }
    2850 = @{
        Original = '636B51878DAB139640CFA0EC43FEC228F7DB9DB53CED572A3DB8E188374AFEE0'
        Patched = '3EA40257B065275AB47EE975BAAEF73363EA5F4FD8876994878E28E28D365B5F'
        OriginalHost = 'B21D85CE8491691393E66EAF99E82CCE40EF4C7C91920AF28FF720F9C2F9F8A3'
        PatchedHost = '7C7F3E949180BDD80CBA7927F2AD3360E10E29B13F6102C8781299BC7DC09377'
        Webview = 'DC3EDFB8DE9DA4F54F991F4B43F0A0FBB8E1B7EAE78510E5C68DE36F1269D4CE'
    }
    4371 = @{
        Original = '51CAB95D3B1654037425FF5E08DAF706F14D0DFE9504F4F29581020720AE9615'
        Patched = '8C66353EFE2E3B246DDA6B336CF3DC8956742BB7B740A20D32D9CFEDFB2C0AE8'
        OriginalHost = '7FF580A6A7812E2A09433A2C51317AB44CE30E94BA3E169C9927CEDA6F43F6B2'
        PatchedHost = 'E4EEF8A1DC8465878E578090EE488F8014DDDDE02F8A6790B175788BBB63FA44'
        Webview = 'E0F9CEF95E44DF62EE91C41CFE5B78B6FBD17BA1945DA8918BCB6EA2B2276DB9'
    }
    5372 = @{
        Original = '83F774A7BC1EB313BE2F8DEC21DE074DB609AB1BC94E135EEE051F835CC5F9C8'
        Patched = '940FB34CB715DC4E035AB21F1BDABD842E5F7001BE617A733BE7BA8D6F7A6465'
        OriginalHost = '0D0CB3591AC6660F577044DF828E2238520F6EF6C2C7DC1632D94835A72360CC'
        PatchedHost = '05E707F82AF603CF1FE965954B27367F5965665EF5AF368FCF453EFA2BFE9733'
        Webview = '6E35AEFC789FD237D673A0595678EF013EF811476694528D4576F9E2FD89DB09'
    }
    8310 = @{
        Original = 'DC2B2342ABA399A470FA426C85CF12861462B25530C8968215B4D0C11EDB475E'
        Patched = 'E60854B1CA48897C2E6503A813EEA4E168BC62D491E7AE10FDAA445031459FCA'
        OriginalHost = 'E71E4988A625308CE6DCCEA7C1B0CBF5124FDEC08AD6D79E2A63638C180BADBE'
        PatchedHost = 'AD2A808DC5F477709DB7C2C6F54E652C9E180A536A9CF22B9A892EFCF06AED7F'
        Webview = '9F6CD9C0F31C900CBEE85DE924855C3113D7A8C804BF78C121C73514B9013F98'
    }
    9514 = @{
        Original = '61FBEBC94DFD83724AC91A9AAAC2363A29162E12AD255CE414B1B157D34DE975'
        Patched = '782792ED386B76BAF8D0C6467D452F2F078371908D4DF4515FC223DD14BF4536'
        OriginalHost = 'F9F0CA4503A321279D516F7133EB0FCCF67B63C257C8613B06D8FACDA8A98B4A'
        PatchedHost = '1E05D7C7CAD9CA2D17E891B068EE47FC3F1BA3B0CB02B37F5491F660B9CEDC4F'
        Webview = '611305BBB9402D61FFFBFFD84A6E64D353C020867790235244CD1B88268B878F'
    }
    5643 = @{
        Original = '5D7779E69967ED7FCF49D9E276F945C6D4C3707A2F72F22C2717679D0FABE3A7'
        Patched = '837D919FA8397E1C159E091CD3F911971FE7BB032FE159B8D418E8714573EB52'
        OriginalHost = '3978AACC26C7746733AB57E823A90B71052679B8591133DB7B4FB721D8B37BB2'
        PatchedHost = 'F7925D4D44EC508962C1C7D7044AB629813DA1CAEB97B5962FAF2229287A75AE'
        Webview = '8C10B61CA4D181733D771F47C04F1880D4659AE285E549046A252BE86E689FB2'
    }
    6710 = @{
        Original = '989C8E9108B1CC6C60E794D6AB3269371A77A18E3CD2DE274294219B9E2B3475'
        Patched = '17B13EDBB39046ED7B2E6AD11EBFD420503A5ABCD13DD507443FE2CDDD6E703D'
        OriginalHost = '213E9F9D4ED7AEF6BE06B202E2744950180B738FC3E5D5F1F0E463C344FBC008'
        PatchedHost = '18A9B63A88E54E24AAA932970487B223A623EFA809C5D23F4546D09A75398259'
        Webview = '8E54ADC3B708EADDA820E26873107B793E1C56575CD3CF5752722A67459699F0'
    }
    14179 = @{
        Original = '677CC6970DC57DE4BED3A65E5575E51945ACDCD93D44B5B0C82CCC04815C8880'
        Patched = '80549EFD87E1AFC619B3D9A6CB57718C27C7DD494A978228D599362CCFBA7386'
        OriginalHost = '9429026A913953932E3446741FBA7FF0EA4337C401EDA795699EF2996E349474'
        PatchedHost = '29372CACD565C2C9BA3565DACAAF599214F0379E4961A74AB5FDDFE117D544ED'
        Webview = 'D2F1D9B34F3B5F0D0F7463EE11B25487E52189289D75E54E91E90D9201E8A6F4'
    }
    20922 = @{
        Original = '9BCC2C2CFB61FCAAEC56DBC03D9C3D207DBA807875E0C45130FBAC8D7DC6B462'
        Patched = 'F274F9E6CC5CE22AF20E359314535EC29AD4158C7FE7F8ACB854402DE66684D8'
        OriginalHost = '757BEB88F079AF5BC623E3BEC15A4B435625E40CE3054A520F60F28DFCFCAEF8'
        PatchedHost = '9405184CA7E4523087CBCA12C7FC0CE31A04BDB45DFB1847F41DC596E9B0B8E4'
        Webview = '7741697D6F7669FD21A4862B1CF9892A2EDA35635954E88990716E537F5334BB'
    }
}
function Get-FileHash($LiteralPath, $Algorithm, $ErrorAction) {
    if (-not $case.split) { return @{Hash='legacy'} }
    if ($Algorithm -ne 'SHA256') { throw 'Expected SHA256' }
    if ($case.build -and $script:splitFixtures.ContainsKey($case.build)) {
        $fixture = $script:splitFixtures[$case.build]
        $file = Split-Path -Leaf $LiteralPath
        if ($file -eq 'webview.asar' -and $case.drift -ne 'mixed-webview') {
            return @{Hash=$fixture.Webview}
        }
        if ($file -eq 'ChatGPT.exe' -and $case.drift -ne 'mixed-host') {
            if ($case.already -or $case.drift -eq 'wrong-state') {
                return @{Hash=$fixture.PatchedHost}
            }
            return @{Hash=$fixture.OriginalHost}
        }
        if ($file -eq 'app.asar' -and ($LiteralPath -eq $asar -or $case.drift -ne 'mixed-output')) {
            if ($case.already -or $LiteralPath -ne $asar) {
                return @{Hash=$fixture.Patched}
            }
            return @{Hash=$fixture.Original}
        }
        # Mixed fixtures deliberately supply the corresponding 2770 file below.
    }
    $hash = switch (Split-Path -Leaf $LiteralPath) {
        'webview.asar' { '6DBC1C26CDF43AB72D04519807F1935386AB509BDDED4FA2F56B72831CCD03EE' }
        'ChatGPT.exe' {
            if ($case.already) { '4C12A802DA4391873414E731B5798CCDDF6B77F3C1481D6AEC035E87F11D3D50' }
            else { '8A058C401098C4C0300F2B9B35D43052038C39EDE51071517F78B16984F14624' }
        }
        'app.asar' {
            if ($case.already -or $LiteralPath -ne $asar) { 'EA6ACE016247E7C9725C0965C6896BA0A1D943EBC72D069E6EE5CB3D87EB080B' }
            else { '69C846B9720DB5BACFEC65E7A2E85171AC2B972BFEC9977C1FC5CCF693EC69F6' }
        }
        default { throw 'Unexpected hash target' }
    }
    if ($case.drift -eq (Split-Path -Leaf $LiteralPath) -or
        ($case.drift -eq 'output' -and $LiteralPath -eq (Join-Path $dir 'app.asar'))) { $hash = 'drift' }
    return @{Hash=$hash}
}
function Write-PatcherFiles([string]$Dir) { @{ ComputerUseSurface = 'surface-test-double' } }
function Find-ComputerUseSurfaceTarget([string]$Dir) {
    if ($script:rejectSurface) { throw 'unsupported surface fixture' }
    Join-Path $Dir '.vite\build\surface.js'
}
function Invoke-NodePatcher($Node, $Patcher, $Files) {
    if ($Patcher -eq 'surface-test-double') {
        $script:surfaceCalls++
        return $script:surfaceResult
    }
    if ((Split-Path -Leaf $Patcher) -eq 'repack-project-archive-asar.cjs') {
        if (-not $OnlyNodeReplProxyEnv -or $Files.Count -ne 4 -or $Files[3] -ne '--all' -or
            [IO.File]::ReadAllText($Files[0]) -ne 'original fixture' -or
            -not (Test-Path -LiteralPath (Join-Path $Files[1] $entry))) {
            throw 'Unexpected preserving repack arguments'
        }
        $script:packCalls++
        [IO.File]::WriteAllText($Files[2], 'packed fixture')
        $changed = @($entry)
        if ($script:extraChange) { $changed += '.vite/build/unrelated.js' }
        return (@{changed=$changed;unpacked=1} | ConvertTo-Json -Compress)
    }
    $output = & $Node $Patcher @Files
    if ($LASTEXITCODE) { throw 'proxy patcher failed' }
    return $output
}
function Invoke-NpxAsar($Mode, $Source, $Destination) {
    if ($Mode -eq 'pack') {
        if ($OnlyNodeReplProxyEnv) { throw 'Proxy-only mode lost native ASAR layout' }
        $script:packCalls++
        [IO.File]::WriteAllText($Destination, 'packed fixture')
        return
    }
    $build = Join-Path $Destination '.vite\build'
    New-Item -ItemType Directory -Force -Path $build | Out-Null
    [IO.File]::WriteAllText((Join-Path $build 'surface.js'), 'const surface = true;')
    for ($i = 0; $i -lt $script:proxyCount; $i++) {
        $target = if ($i -eq 0) { Join-Path $Destination $entry } else { Join-Path $build "proxy-$i.js" }
        [IO.File]::WriteAllText($target, $script:proxyFixture)
        if ($script:proxyAlready) {
            & node $script:sourceProxyPatcher $target | Out-Null
            if ($LASTEXITCODE) { throw 'fixture patch failed' }
        }
    }
}
$cases = @(
    foreach ($build in $script:splitFixtures.Keys) {
        @{ name="$build-change"; build=$build; split=$true; count=1; packs=1 }
        @{ name="$build-dry-run"; build=$build; split=$true; dry=$true; count=1; packs=1 }
        @{ name="$build-idempotent"; build=$build; split=$true; already=$true; count=1; packs=0 }
        @{ name="$build-mixed-webview"; build=$build; split=$true; drift='mixed-webview'; packs=0; error='webview or integrity host mismatch' }
        @{ name="$build-mixed-host"; build=$build; split=$true; already=$true; drift='mixed-host'; packs=0; error='webview or integrity host mismatch' }
        @{ name="$build-wrong-state"; build=$build; split=$true; drift='wrong-state'; packs=0; error='webview or integrity host mismatch' }
        @{ name="$build-missing"; build=$build; split=$true; drift='missing'; packs=0; error='Missing split proxy webview' }
        @{ name="$build-mixed-output"; build=$build; split=$true; drift='mixed-output'; count=1; packs=1; error='output hash mismatch' }
    }
    @{ name='split-change'; split=$true; count=1; packs=1 },
    @{ name='split-dry-run'; split=$true; dry=$true; count=1; packs=1 },
    @{ name='split-idempotent'; split=$true; already=$true; count=1; packs=0 },
    @{ name='split-app'; split=$true; drift='app.asar'; packs=0; error='Unsupported split proxy' },
    @{ name='split-webview'; split=$true; drift='webview.asar'; packs=0; error='webview or integrity host mismatch' },
    @{ name='split-host'; split=$true; drift='ChatGPT.exe'; packs=0; error='webview or integrity host mismatch' },
    @{ name='split-missing'; split=$true; drift='missing'; packs=0; error='Missing split proxy webview' },
    @{ name='split-output'; split=$true; drift='output'; count=1; packs=1; error='output hash mismatch' },
    @{ name='split-target'; split=$true; drift='target'; count=1; packs=0; error='Unexpected split proxy target' },
    @{ name='proxy-change'; combined=$false; already=$false; surface='already-patched'; dry=$false; count=1; packs=1 },
    @{ name='proxy-idempotent'; combined=$false; already=$true; surface='already-patched'; dry=$false; count=1; packs=0 },
    @{ name='proxy-dry-run'; combined=$false; already=$false; surface='patched'; dry=$true; count=1; packs=0 },
    @{ name='proxy-extra-change'; combined=$false; already=$false; surface='already-patched'; dry=$false; count=1; packs=1; error='must change exactly' },
    @{ name='combined-both-change'; combined=$true; already=$false; surface='patched'; dry=$false; count=1; packs=1 },
    @{ name='combined-proxy-only-change'; combined=$true; already=$false; surface='already-patched'; dry=$false; count=1; packs=1 },
    @{ name='combined-surface-only-change'; combined=$true; already=$true; surface='patched'; dry=$false; count=1; packs=1 },
    @{ name='combined-idempotent'; combined=$true; already=$true; surface='already-patched'; dry=$false; count=1; packs=0 },
    @{ name='combined-dry-run'; combined=$true; already=$false; surface='patched'; dry=$true; count=1; packs=0 },
    @{ name='missing-proxy'; combined=$true; already=$false; surface='patched'; dry=$false; count=0; packs=0; error='expected exactly one' },
    @{ name='ambiguous-proxy'; combined=$true; already=$false; surface='patched'; dry=$false; count=2; packs=0; error='expected exactly one' },
    @{ name='missing-surface'; combined=$true; already=$false; surface='patched'; dry=$false; count=1; packs=0; error='unsupported surface' }
)
try {
    $originalFixture = $script:proxyFixture
    foreach ($quote in @('`', '"', "'")) {
    $script:proxyFixture = $originalFixture.Replace('`CODEX_WINDOWS_REGISTERED_CORE`', ($quote + 'CODEX_WINDOWS_REGISTERED_CORE' + $quote))
    foreach ($case in $cases) {
        $OnlyNodeReplProxyEnv = -not $case.combined
        $OnlyComputerUseSurfaceAndProxyEnv = $case.combined
        $DryRun = $case.dry
        $script:proxyAlready = $case.already
        $script:surfaceResult = $case.surface
        $script:proxyCount = $case.count
        $script:rejectSurface = $case.name -eq 'missing-surface'
        $script:extraChange = $case.name -eq 'proxy-extra-change'
        $script:packCalls = 0
        $script:surfaceCalls = 0
        $dir = Join-Path $testRoot (([int][char]$quote).ToString() + '-' + $case.name)
        $app = Join-Path $dir 'app'
        New-Item -ItemType Directory -Force -Path (Join-Path $app 'resources') | Out-Null
        $asar = Join-Path $app 'resources\app.asar'
        [IO.File]::WriteAllText($asar, 'original fixture')
        $entry = if ($case.split -and $case.drift -ne 'target') { '.vite/build/early-bootstrap.js' } else { '.vite/build/proxy-0.js' }
        $webview = Join-Path $app 'resources\webview.asar'
        if ($case.split -and $case.drift -ne 'missing') { [IO.File]::WriteAllText($webview, 'webview fixture') }
        $failure = $null
        try { $changed = Invoke-PatchAppAsar $app $app $dir } catch { $failure = $_.Exception.Message }
        if ($case.error) {
            if ($failure -notlike "*$($case.error)*") { throw "Expected failure for $($case.name): $failure" }
        } else {
            if ($failure) { throw $failure }
            if ($changed -ne ($case.packs -eq 1 -and -not $case.dry)) { throw "Wrong changed result: $($case.name)" }
            if ($script:surfaceCalls -ne [int]$case.combined) { throw "Wrong surface scope: $($case.name)" }
        }
        if ($script:packCalls -ne $case.packs) { throw "Wrong repack count: $($case.name)" }
        $expected = if ($case.packs -and -not $case.error -and -not $case.dry) { 'packed fixture' } else { 'original fixture' }
        if ($case.split -and $case.drift -ne 'missing' -and [IO.File]::ReadAllText($webview) -ne 'webview fixture') { throw 'Webview changed' }
        if ([IO.File]::ReadAllText($asar) -ne $expected) { throw "Unexpected ASAR write: $($case.name)" }
    }
    Write-Output "PROXY_ORCHESTRATION_PASSED cases=$($cases.Count)"
    }
} finally {
    if (Test-Path -LiteralPath $testRoot) {
        $resolved = (Resolve-Path -LiteralPath $testRoot).Path
        if ($resolved -ne $testRoot -or (Split-Path -Leaf $resolved) -notlike 'proxy-mode-*') { throw 'Unexpected fixture root' }
        Remove-Item -LiteralPath $resolved -Recurse -Force
    }
}
