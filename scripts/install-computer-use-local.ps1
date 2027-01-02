[CmdletBinding()]
param(
  [string]$CodexHome = (Join-Path $env:USERPROFILE '.codex'),
  [string]$PluginVersion = '0.1.0-local',
  [switch]$VerifyOnly,
  [switch]$StrictVerifyOnly,
  [switch]$OnlyRuntimeProxy,
  [switch]$OnlyExecutorRuntime,
  [switch]$VerifyAllBundledPluginsAvailable,
  [switch]$SkipUserEnvironment
)

$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'lib\windows-cua-runtime.ps1')
. (Join-Path $PSScriptRoot 'lib\registered-desktop-runtime.ps1')
. (Join-Path $PSScriptRoot 'lib\toml-config.ps1')
$LogPrefix = '[codex-computer-use-local]'
$script:ConfigBackupBeforeOverwrite = @{}

function Write-Log {
  param([string]$Message)
  Write-Host "$LogPrefix $Message"
}

function Write-Utf8NoBom {
  param(
    [string]$Path,
    [string]$Content
  )
  New-Item -ItemType Directory -Force -Path (Split-Path -Parent $Path) | Out-Null
  $encoding = [System.Text.UTF8Encoding]::new($false)
  [System.IO.File]::WriteAllText($Path, $Content, $encoding)
}

function Backup-ConfigBeforeOverwrite {
  param(
    [string]$ConfigPath,
    [string]$Reason = 'config-write'
  )

  if ([string]::IsNullOrWhiteSpace($ConfigPath) -or -not (Test-Path -LiteralPath $ConfigPath -PathType Leaf)) {
    return
  }

  $fullPath = [System.IO.Path]::GetFullPath($ConfigPath)
  if ($script:ConfigBackupBeforeOverwrite.ContainsKey($fullPath)) {
    return
  }

  $configDir = Split-Path -Parent $fullPath
  $backupRoot = Join-Path $configDir 'backups\config'
  New-Item -ItemType Directory -Force -Path $backupRoot | Out-Null

  $safeReason = ([string]$Reason -replace '[^A-Za-z0-9_.-]', '-').Trim('-')
  if ([string]::IsNullOrWhiteSpace($safeReason)) {
    $safeReason = 'config-write'
  }

  $stamp = Get-Date -Format 'yyyyMMdd-HHmmss-fff'
  $backupPath = Join-Path $backupRoot "config.toml.$stamp.$safeReason.bak"
  Copy-Item -LiteralPath $ConfigPath -Destination $backupPath -Force
  $script:ConfigBackupBeforeOverwrite[$fullPath] = $backupPath
  Write-Log "config.toml backup before overwrite: $backupPath"
}

function ConvertTo-JsonFile {
  param(
    [string]$Path,
    [object]$Value
  )
  Write-Utf8NoBom $Path (($Value | ConvertTo-Json -Depth 30) + "`n")
}

function Resolve-OrCreateDirectory {
  param([string]$Path)
  New-Item -ItemType Directory -Force -Path $Path | Out-Null
  return (Resolve-Path -LiteralPath $Path).Path
}

function Resolve-ExistingDirectory {
  param([string]$Path)
  if (-not (Test-Path -LiteralPath $Path -PathType Container)) {
    throw "missing required directory: $Path"
  }
  return (Resolve-Path -LiteralPath $Path).Path
}

function Assert-UnderPath {
  param(
    [string]$Path,
    [string]$Parent
  )
  $full = [System.IO.Path]::GetFullPath($Path)
  $root = [System.IO.Path]::GetFullPath($Parent).TrimEnd('\') + '\'
  if (-not $full.StartsWith($root, [System.StringComparison]::OrdinalIgnoreCase)) {
    throw "refusing to modify path outside expected root: $full"
  }
}

function Remove-ReparsePointOrDirectory {
  param([string]$Path)

  if (-not (Test-Path -LiteralPath $Path)) {
    return
  }

  $item = Get-Item -LiteralPath $Path -Force
  if (($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) {
    [System.IO.Directory]::Delete($item.FullName)
    return
  }

  Remove-Item -LiteralPath $item.FullName -Recurse -Force
}

function Test-TransientCopyRace {
  param([System.Exception]$Exception)

  $current = $Exception
  while ($current) {
    if ($current -is [System.IO.FileNotFoundException] -or $current -is [System.IO.DirectoryNotFoundException]) {
      return $true
    }
    $current = $current.InnerException
  }
  return $false
}

function Copy-DirectoryDataOnly {
  param(
    [string]$Source,
    [string]$Destination
  )

  if (-not (Test-Path -LiteralPath $Source -PathType Container)) {
    throw "copy source directory not found: $Source"
  }

  $maxAttempts = 3
  for ($attempt = 1; $attempt -le $maxAttempts; $attempt++) {
    try {
      if (Test-Path -LiteralPath $Destination) {
        Remove-ReparsePointOrDirectory $Destination
      }

      $sourceRoot = (Resolve-Path -LiteralPath $Source).ProviderPath
      Resolve-OrCreateDirectory $Destination | Out-Null

      foreach ($dir in Get-ChildItem -LiteralPath $sourceRoot -Recurse -Directory -Force) {
        $relative = $dir.FullName.Substring($sourceRoot.Length).TrimStart('\')
        Resolve-OrCreateDirectory (Join-Path $Destination $relative) | Out-Null
      }

      foreach ($file in Get-ChildItem -LiteralPath $sourceRoot -Recurse -File -Force) {
        $relative = $file.FullName.Substring($sourceRoot.Length).TrimStart('\')
        $target = Join-Path $Destination $relative
        $targetParent = Split-Path -Parent $target
        Resolve-OrCreateDirectory $targetParent | Out-Null
        [System.IO.Directory]::CreateDirectory($targetParent) | Out-Null
        [System.IO.File]::WriteAllBytes($target, [System.IO.File]::ReadAllBytes($file.FullName))
        [System.IO.File]::SetLastWriteTime($target, $file.LastWriteTime)
      }
      return
    } catch {
      if ($attempt -ge $maxAttempts -or -not (Test-TransientCopyRace $_.Exception)) {
        throw
      }
      Write-Log "warning: source tree changed during copy; retrying $attempt/${maxAttempts}: $Source"
      Start-Sleep -Seconds 1
    }
  }
}

function Set-TomlTable {
  param(
    [string]$ConfigPath,
    [string]$Header,
    [hashtable]$Values
  )

  $content = ''
  if (Test-Path -LiteralPath $ConfigPath) {
    $content = [System.IO.File]::ReadAllText($ConfigPath, [System.Text.UTF8Encoding]::new($false))
  }

  $lines = foreach ($key in ($Values.Keys | Sort-Object)) {
    $value = $Values[$key]
    if ($value -is [bool]) {
      "$key = $($value.ToString().ToLowerInvariant())"
    } else {
      "$key = $(ConvertTo-CodexTomlString ([string]$value))"
    }
  }
  $body = ($lines -join "`r`n") + "`r`n"
  $escapedHeader = Get-CodexTomlHeaderPattern $Header
  $pattern = "(?ms)^$escapedHeader\s*\r?\n(?:(?!^\[).)*"
  $replacement = "$Header`r`n$body"

  if ([regex]::IsMatch($content, $pattern)) {
    $content = [regex]::Replace($content, $pattern, { $replacement }, 1)
  } else {
    if ($content.Length -gt 0 -and -not $content.EndsWith("`n")) {
      $content += "`r`n"
    }
    if ($content.Length -gt 0 -and -not $content.EndsWith("`r`n`r`n")) {
      $content += "`r`n"
    }
    $content += $replacement
  }

  Test-CodexTomlContent $content
  Backup-ConfigBeforeOverwrite $ConfigPath "set-$Header"
  Write-Utf8NoBom $ConfigPath $content
}

function Set-TomlTableKey {
  param(
    [string]$ConfigPath,
    [string]$Header,
    [string]$Key,
    [object]$Value,
    [string]$Reason = 'set-table-key'
  )

  $content = ''
  if (Test-Path -LiteralPath $ConfigPath) {
    $content = [System.IO.File]::ReadAllText($ConfigPath, [System.Text.UTF8Encoding]::new($false))
  }
  $escapedHeader = Get-CodexTomlHeaderPattern $Header
  $tablePattern = "(?ms)^(?<header>$escapedHeader)\s*\r?\n(?<body>(?:(?!^\[).)*)"
  $tableMatch = [regex]::Match($content, $tablePattern)
  $serializedValue = if ($Value -is [bool]) { $Value.ToString().ToLowerInvariant() } else { ConvertTo-CodexTomlString ([string]$Value) }
  $line = "$Key = $serializedValue"
  if ($tableMatch.Success) {
    $body = $tableMatch.Groups['body'].Value
    $escapedKey = Get-CodexTomlKeyPattern $Key
    $keyPattern = "(?m)^[ \t]*$escapedKey[ \t]*=[^\r\n]*"
    if ([regex]::IsMatch($body, $keyPattern)) {
      $body = [regex]::Replace($body, $keyPattern, { $line }, 1)
    } else {
      $body = $line + "`r`n" + $body
    }
    $replacement = $tableMatch.Groups['header'].Value + "`r`n" + $body
    $content = $content.Substring(0, $tableMatch.Index) + $replacement + $content.Substring($tableMatch.Index + $tableMatch.Length)
  } else {
    if ($content.Length -gt 0 -and -not $content.EndsWith("`n")) {
      $content += "`r`n"
    }
    if ($content.Length -gt 0 -and -not $content.EndsWith("`r`n`r`n")) {
      $content += "`r`n"
    }
    $content += "$Header`r`n$line`r`n"
  }

  Test-CodexTomlContent $content
  Backup-ConfigBeforeOverwrite $ConfigPath $Reason
  Write-Utf8NoBom $ConfigPath $content
}

function Remove-TomlTableKeys {
  param(
    [string]$ConfigPath,
    [string]$Header,
    [string[]]$Keys,
    [string]$Reason = 'remove-table-keys'
  )

  if (-not (Test-Path -LiteralPath $ConfigPath -PathType Leaf) -or $Keys.Count -eq 0) {
    return
  }

  $content = [System.IO.File]::ReadAllText($ConfigPath, [System.Text.UTF8Encoding]::new($false))
  $escapedHeader = Get-CodexTomlHeaderPattern $Header
  $pattern = "(?ms)^$escapedHeader\s*\r?\n(?:(?!^\[).)*"
  $match = [regex]::Match($content, $pattern)
  if (-not $match.Success) {
    return
  }

  $keyPattern = '^\s*(?:' + (($Keys | ForEach-Object { Get-CodexTomlKeyPattern $_ }) -join '|') + ')\s*='
  $lines = $match.Value -split "(\r?\n)"
  $rebuilt = New-Object System.Text.StringBuilder
  $changed = $false
  for ($i = 0; $i -lt $lines.Count; $i += 2) {
    $line = $lines[$i]
    $newline = if ($i + 1 -lt $lines.Count) { $lines[$i + 1] } else { '' }
    if ($line -match $keyPattern) {
      $changed = $true
      continue
    }
    [void]$rebuilt.Append($line)
    [void]$rebuilt.Append($newline)
  }

  if (-not $changed) {
    return
  }

  Backup-ConfigBeforeOverwrite $ConfigPath $Reason
  $updated = $content.Remove($match.Index, $match.Length).Insert($match.Index, $rebuilt.ToString())
  Write-Utf8NoBom $ConfigPath $updated
}

function Get-ChromeUserDataDirectoryOverride {
  $candidates = @()
  $userOverride = [Environment]::GetEnvironmentVariable('CODEX_CHROME_USER_DATA_DIR', 'User')
  if (-not [string]::IsNullOrWhiteSpace($userOverride)) {
    $candidates += [Environment]::ExpandEnvironmentVariables($userOverride.Trim().Trim('"'))
  }

  if (-not [string]::IsNullOrWhiteSpace($env:LOCALAPPDATA)) {
    $candidates += (Join-Path $env:LOCALAPPDATA 'Google\Chrome\User Data')
  }

  $chromeAppPathKeys = @(
    'Registry::HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\App Paths\chrome.exe',
    'Registry::HKEY_LOCAL_MACHINE\SOFTWARE\Microsoft\Windows\CurrentVersion\App Paths\chrome.exe',
    'Registry::HKEY_LOCAL_MACHINE\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\App Paths\chrome.exe'
  )
  foreach ($registryPath in $chromeAppPathKeys) {
    try {
      $chromeExe = [string](Get-Item -LiteralPath $registryPath -ErrorAction Stop).GetValue('')
    } catch {
      continue
    }
    if ([string]::IsNullOrWhiteSpace($chromeExe)) {
      continue
    }

    $chromeExe = [Environment]::ExpandEnvironmentVariables($chromeExe.Trim().Trim('"'))
    if (-not (Test-Path -LiteralPath $chromeExe -PathType Leaf)) {
      continue
    }

    $appDirectory = Split-Path -Parent $chromeExe
    if ((Split-Path -Leaf $appDirectory) -ieq 'App') {
      $candidates += (Join-Path (Split-Path -Parent $appDirectory) 'Data')
    }
  }

  $seen = @{}
  foreach ($candidate in $candidates) {
    try {
      $resolved = (Resolve-Path -LiteralPath $candidate -ErrorAction Stop).Path
    } catch {
      continue
    }
    $key = $resolved.TrimEnd('\').ToLowerInvariant()
    if ($seen.ContainsKey($key)) {
      continue
    }
    $seen[$key] = $true

    if (-not (Test-Path -LiteralPath (Join-Path $resolved 'Local State') -PathType Leaf)) {
      continue
    }
    foreach ($profile in @(Get-ChildItem -LiteralPath $resolved -Directory -Force -ErrorAction SilentlyContinue)) {
      if (Test-Path -LiteralPath (Join-Path $profile.FullName 'Preferences') -PathType Leaf) {
        return $resolved
      }
    }
  }

  return $null
}

function Get-DesktopChromeUserDataDirectory {
  $localAppData = $env:LOCALAPPDATA
  if ([string]::IsNullOrWhiteSpace($localAppData)) {
    $localAppData = Join-Path $env:USERPROFILE 'AppData\Local'
  }
  return [System.IO.Path]::GetFullPath((Join-Path $localAppData 'Google\Chrome\User Data'))
}

function Sync-DesktopVisibleChromeProfileRoot {
  param([string]$ChromeUserDataDirectory)

  if ([string]::IsNullOrWhiteSpace($ChromeUserDataDirectory) -or
      -not (Test-Path -LiteralPath $ChromeUserDataDirectory -PathType Container)) {
    throw "Chrome user data directory is unavailable for Desktop visibility repair: $ChromeUserDataDirectory"
  }

  $sourceRoot = (Resolve-Path -LiteralPath $ChromeUserDataDirectory).ProviderPath.TrimEnd('\')
  $desktopRoot = (Get-DesktopChromeUserDataDirectory).TrimEnd('\')
  if ($sourceRoot -ieq $desktopRoot) {
    Write-Log "Chrome profile root is already visible to Desktop: $desktopRoot"
    return $desktopRoot
  }

  if (Test-Path -LiteralPath $desktopRoot) {
    if (-not (Test-Path -LiteralPath $desktopRoot -PathType Container)) {
      throw "Desktop Chrome profile root exists but is not a directory: $desktopRoot"
    }

    $item = Get-Item -LiteralPath $desktopRoot -Force
    if (($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -eq 0) {
      Write-Log "preserving existing real Desktop Chrome profile root: $desktopRoot"
      return $desktopRoot
    }

    $targets = @($item.Target)
    if ($targets.Count -ne 1 -or [string]::IsNullOrWhiteSpace([string]$targets[0])) {
      throw "Desktop Chrome profile root has an unreadable reparse target: $desktopRoot"
    }
    $target = [Environment]::ExpandEnvironmentVariables([string]$targets[0])
    if (-not [System.IO.Path]::IsPathRooted($target)) {
      $target = Join-Path (Split-Path -Parent $desktopRoot) $target
    }
    try {
      $resolvedTarget = (Resolve-Path -LiteralPath $target -ErrorAction Stop).ProviderPath.TrimEnd('\')
    } catch {
      throw "Desktop Chrome profile root has a missing reparse target: $desktopRoot -> $target"
    }
    if ($resolvedTarget -ine $sourceRoot) {
      throw "Desktop Chrome profile root points at a different directory and was not changed: $desktopRoot -> $resolvedTarget"
    }

    Write-Log "Desktop Chrome profile root mapping is current: $desktopRoot -> $sourceRoot"
    return $desktopRoot
  }

  New-Item -ItemType Directory -Force -Path (Split-Path -Parent $desktopRoot) | Out-Null
  New-Item -ItemType Junction -Path $desktopRoot -Target $sourceRoot | Out-Null
  Write-Log "created Desktop-visible Chrome profile root: $desktopRoot -> $sourceRoot"
  return $desktopRoot
}

function Enable-UserEnvironment {
  param([string]$MarketplaceRoot)

  if ($SkipUserEnvironment) {
    Write-Log 'skipping user environment update'
    return
  }

  [Environment]::SetEnvironmentVariable('CODEX_ELECTRON_ENABLE_WINDOWS_COMPUTER_USE', '1', 'User')
  $env:CODEX_ELECTRON_ENABLE_WINDOWS_COMPUTER_USE = '1'

  $trustedRoots = @(Get-NodeReplTrustedRoots $MarketplaceRoot)
  if ($trustedRoots.Count -gt 0) {
    $trustedCodePaths = $trustedRoots -join ';'
    [Environment]::SetEnvironmentVariable('NODE_REPL_TRUSTED_CODE_PATHS', $trustedCodePaths, 'User')
    $env:NODE_REPL_TRUSTED_CODE_PATHS = $trustedCodePaths
  }

  $chromeUserDataDirectory = Get-ChromeUserDataDirectoryOverride
  $desktopChromeUserDataDirectory = $null
  if ($chromeUserDataDirectory) {
    [Environment]::SetEnvironmentVariable('CODEX_CHROME_USER_DATA_DIR', $chromeUserDataDirectory, 'User')
    $env:CODEX_CHROME_USER_DATA_DIR = $chromeUserDataDirectory

    # Desktop's own extension detector never reads CODEX_CHROME_USER_DATA_DIR.
    # It only scans %LOCALAPPDATA%/%APPDATA% + Google\Chrome\User Data, so a
    # custom Chrome data directory makes Desktop believe the extension is
    # uninstalled and delete the native host registration on every launch.
    $desktopChromeUserDataDirectory = Sync-DesktopVisibleChromeProfileRoot $chromeUserDataDirectory
  } else {
    Write-Log 'warning: Chrome user data directory was not detected; CODEX_CHROME_USER_DATA_DIR was not changed'
  }

  try {
    $signature = @'
using System;
using System.Runtime.InteropServices;
public static class CodexEnvBroadcast {
  [DllImport("user32.dll", SetLastError=true, CharSet=CharSet.Auto)]
  public static extern IntPtr SendMessageTimeout(IntPtr hWnd, uint Msg, UIntPtr wParam, string lParam, uint fuFlags, uint uTimeout, out UIntPtr lpdwResult);
}
'@
    if (-not ('CodexEnvBroadcast' -as [type])) {
      Add-Type -TypeDefinition $signature
    }
    $result = [UIntPtr]::Zero
    [CodexEnvBroadcast]::SendMessageTimeout([IntPtr]0xffff, 0x001A, [UIntPtr]::Zero, 'Environment', 0x0002, 5000, [ref]$result) | Out-Null
  } catch {
    Write-Log "warning: environment broadcast failed: $($_.Exception.Message)"
  }

  Write-Log 'enabled CODEX_ELECTRON_ENABLE_WINDOWS_COMPUTER_USE=1 for this process and the current user'
  if ($trustedRoots.Count -gt 0) {
    Write-Log "enabled NODE_REPL_TRUSTED_CODE_PATHS=$trustedCodePaths for this process and the current user"
  }
  if ($chromeUserDataDirectory) {
    Write-Log "enabled CODEX_CHROME_USER_DATA_DIR=$chromeUserDataDirectory for this process and the current user"
  }
  if ($desktopChromeUserDataDirectory) {
    Write-Log "Desktop-visible Chrome profile root ready: $desktopChromeUserDataDirectory"
  }
}

function Get-PluginJson {
  return [ordered]@{
    name = 'computer-use'
    version = $PluginVersion
    description = 'Local Windows Computer Use compatibility helper for Codex Desktop.'
    author = [ordered]@{
      name = 'Local'
    }
    homepage = 'https://openai.com/'
    repository = 'https://openai.com/'
    license = 'Proprietary'
    keywords = @('computer-use', 'windows', 'desktop')
    skills = './skills/'
    interface = [ordered]@{
      displayName = 'Computer Use'
      shortDescription = 'Control this Windows desktop from Codex'
      longDescription = 'Local compatibility plugin that provides the Windows helper paths expected by Codex Desktop Computer Use.'
      developerName = 'Local'
      category = 'Productivity'
      capabilities = @('Interactive', 'Read', 'Write')
      websiteURL = 'https://openai.com/'
      privacyPolicyURL = 'https://openai.com/policies/row-privacy-policy/'
      termsOfServiceURL = 'https://openai.com/policies/row-terms-of-use/'
      defaultPrompt = @('Look at my screen and help me navigate')
      brandColor = '#10A37F'
      screenshots = @()
    }
  }
}

function Get-SkillMarkdown {
  return @'
---
name: computer-use
description: Local Windows Computer Use compatibility helper for Codex Desktop. Provides the @oai/sky paths that the Desktop app expects when CODEX_ELECTRON_ENABLE_WINDOWS_COMPUTER_USE=1.
---

# Computer Use

This local compatibility plugin is installed by the codex-windows-fast-patch skill. It supplies the Windows helper transport paths that Codex Desktop resolves for Computer Use.

The Desktop app must be launched with `CODEX_ELECTRON_ENABLE_WINDOWS_COMPUTER_USE=1`. The installer writes that as a user environment variable, so restart Codex after installation.
'@
}

function Get-ComputerUseSkillDocumentationProfile {
  param([string]$SkyRoot)

  $packagePath = Join-Path $SkyRoot 'package.json'
  $clientTypePath = Join-Path $SkyRoot 'dist\project\cua\sky_js\src\targets\windows\internal\computer_use_client_base.d.ts'
  if (-not (Test-Path -LiteralPath $packagePath -PathType Leaf) -or
      -not (Test-Path -LiteralPath $clientTypePath -PathType Leaf)) {
    return $null
  }

  try {
    $package = Get-Content -Raw -Encoding UTF8 -LiteralPath $packagePath | ConvertFrom-Json
  } catch {
    return $null
  }
  if ([string]$package.version -ne '0.6.2') {
    return $null
  }

  $clientTypes = [System.IO.File]::ReadAllText($clientTypePath, [System.Text.UTF8Encoding]::new($false))
  $requiredSignatures = @(
    'activate_window: ({ window }: T.Window2.ActivateWindow.Input)',
    'get_window_state: ({ include_screenshot, include_text, window, }: T.Window2.GetWindowState.Input)',
    'list_windows: () => Promise<T.Window2.Window[]>;'
  )
  foreach ($signature in $requiredSignatures) {
    if (-not $clientTypes.Contains($signature)) {
      return $null
    }
  }

  return [pscustomobject]@{
    Name = 'sky-0.6.2-window2-api'
    Marker = '<!-- codex-windows-fast-patch: sky-0.6.2-window2-api -->'
  }
}

function Get-ComputerUseSkillCompatibilityMarkdown {
  return @'
---
name: computer-use
description: Control Windows apps from ChatGPT
---

# Computer Use

<!-- codex-windows-fast-patch: sky-0.6.2-window2-api -->

Use this skill to automate Windows apps through the bundled `@oai/sky` runtime. This local compatibility overlay applies only to the recognized `@oai/sky` 0.6.2 Window2 API profile.

The runtime exposes `sky` with `list_windows`, `get_window`, `get_window_state`, `activate_window`, and interaction methods. It does not provide an in-process documentation method in this profile. Use the concrete calls below rather than probing undocumented method names.

## Initialize

Run this once in a fresh `node_repl` JavaScript session:

```js
if (!globalThis.sky) {
  const { sky } = await import("@oai/sky");
  globalThis.sky = sky;
}
```

## Read A Window

Start with the current targetable windows, then pass the returned `Window` object, not just its numeric id, to state and action methods:

```js
const windows = await sky.list_windows();
const target = windows.find((window) => window.title);
if (!target) throw new Error("No targetable window is available");

const state = await sky.get_window_state({
  window: target,
  include_screenshot: true,
  include_text: true,
});
```

`get_window_state` returns `window`, `screenshots`, and `accessibility`. To refresh a retained target after the UI changes, call `sky.get_window({ id: target.id, app: target.app })` or list the windows again before acting.

## Interact Safely

Use the same window object with object-shaped inputs, for example `await sky.activate_window({ window: target })` or `await sky.click({ window: target, element_index })`. Re-read state after navigation, dialog changes, or focus changes. Immediately before a capture, revalidate and activate the intended window, then inspect the returned image content rather than treating a screenshot record or PNG alone as success.
'@
}

function Patch-ComputerUseSkillDocumentation {
  param(
    [string]$SkillPath,
    [string]$RuntimeSkyRoot
  )

  $profile = Get-ComputerUseSkillDocumentationProfile $RuntimeSkyRoot
  if (-not $profile) {
    return
  }

  $content = if (Test-Path -LiteralPath $SkillPath -PathType Leaf) {
    [System.IO.File]::ReadAllText($SkillPath, [System.Text.UTF8Encoding]::new($false))
  } else {
    ''
  }
  if ($content.Contains($profile.Marker)) {
    return
  }

  # Preserve a future upstream skill unless it still contains the known stale API prompt.
  $knownStalePrompt = $content.Contains('sky.documentation(') -or
    $content.Contains('sky.document_info(')
  if ($content.Length -gt 0 -and -not $knownStalePrompt) {
    Write-Log "Computer Use skill has no known stale runtime-doc prompt; leaving it unchanged: $SkillPath"
    return
  }

  Write-Utf8NoBom $SkillPath ((Get-ComputerUseSkillCompatibilityMarkdown) + "`n")
  Write-Log "applied Computer Use Sky API documentation overlay: $SkillPath"
}

function Test-ComputerUseSkillDocumentation {
  param(
    [string]$SkillPath,
    [string]$RuntimeSkyRoot
  )

  $profile = Get-ComputerUseSkillDocumentationProfile $RuntimeSkyRoot
  if (-not $profile) {
    return
  }
  if (-not (Test-Path -LiteralPath $SkillPath -PathType Leaf)) {
    throw "Computer Use skill documentation is missing: $SkillPath"
  }

  $content = [System.IO.File]::ReadAllText($SkillPath, [System.Text.UTF8Encoding]::new($false))
  foreach ($stalePrompt in @('sky.documentation(', 'sky.document_info(')) {
    if ($content.Contains($stalePrompt)) {
      throw "Computer Use skill documentation still calls a missing Sky documentation API: $SkillPath"
    }
  }
  foreach ($requiredApi in @('sky.list_windows()', 'sky.get_window_state({', 'sky.activate_window({ window: target })')) {
    if (-not $content.Contains($requiredApi)) {
      throw "Computer Use skill documentation is missing its current Sky API workflow ($requiredApi): $SkillPath"
    }
  }
  $source = if ($content.Contains($profile.Marker)) { 'local-overlay' } else { 'upstream-current-api' }
  Write-Log "Computer Use Sky API documentation verification ok: source=$source path=$SkillPath"
}

function Get-HelperTransportJs {
  return @'
import { execFile } from "node:child_process";
import { appendFile, mkdir } from "node:fs/promises";
import { dirname, join } from "node:path";
import { promisify } from "node:util";

const execFileAsync = promisify(execFile);
const logPath = join(
  process.env.LOCALAPPDATA || process.env.TEMP || ".",
  "OpenAI",
  "Codex",
  "computer-use-local-helper.log",
);

async function log(entry) {
  try {
    await mkdir(dirname(logPath), { recursive: true });
    await appendFile(logPath, `${new Date().toISOString()} ${JSON.stringify(entry)}\n`, "utf8");
  } catch {
    // Logging must never break Computer Use requests.
  }
}

function encodePowerShell(script) {
  return Buffer.from(script, "utf16le").toString("base64");
}

async function runPowerShell(script, timeout = 30000) {
  const { stdout } = await execFileAsync(
    "powershell.exe",
    ["-NoProfile", "-NonInteractive", "-ExecutionPolicy", "Bypass", "-EncodedCommand", encodePowerShell(script)],
    {
      encoding: "utf8",
      env: process.env,
      timeout,
      windowsHide: true,
      maxBuffer: 64 * 1024 * 1024,
    },
  );
  const text = stdout.trim();
  return text.length === 0 ? null : JSON.parse(text);
}

function numberFrom(params, names, fallback = 0) {
  for (const name of names) {
    const value = params?.[name];
    if (typeof value === "number" && Number.isFinite(value)) return value;
    if (typeof value === "string" && value.trim() !== "" && Number.isFinite(Number(value))) return Number(value);
  }
  return fallback;
}

function buttonFrom(params) {
  const raw = String(params?.button || params?.mouseButton || "left").toLowerCase();
  if (raw.includes("right")) return "right";
  if (raw.includes("middle")) return "middle";
  return "left";
}

function keyFrom(params) {
  return String(params?.key || params?.keys || params?.text || params?.value || "");
}

function textFrom(params) {
  return String(params?.text ?? params?.value ?? params?.input ?? "");
}

const user32Script = `
Add-Type -TypeDefinition @"
using System;
using System.Runtime.InteropServices;
public static class CodexUser32 {
  [DllImport("user32.dll")] public static extern bool SetCursorPos(int X, int Y);
  [DllImport("user32.dll")] public static extern void mouse_event(uint dwFlags, uint dx, uint dy, int dwData, UIntPtr dwExtraInfo);
}
"@
`;

function mouseFlags(button, action) {
  if (button === "right") return action === "down" ? "0x0008" : "0x0010";
  if (button === "middle") return action === "down" ? "0x0020" : "0x0040";
  return action === "down" ? "0x0002" : "0x0004";
}

async function screenshot() {
  return await runPowerShell(`
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
$bounds = [System.Windows.Forms.SystemInformation]::VirtualScreen
$bitmap = New-Object System.Drawing.Bitmap $bounds.Width, $bounds.Height
$graphics = [System.Drawing.Graphics]::FromImage($bitmap)
$graphics.CopyFromScreen($bounds.Left, $bounds.Top, 0, 0, $bounds.Size)
$stream = New-Object System.IO.MemoryStream
$bitmap.Save($stream, [System.Drawing.Imaging.ImageFormat]::Png)
$graphics.Dispose()
$bitmap.Dispose()
$bytes = $stream.ToArray()
$stream.Dispose()
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
[Console]::Write((ConvertTo-Json -Compress @{
  mimeType = "image/png"
  data = [Convert]::ToBase64String($bytes)
  width = $bounds.Width
  height = $bounds.Height
  left = $bounds.Left
  top = $bounds.Top
}))
`, 30000);
}

async function screenInfo() {
  return await runPowerShell(`
Add-Type -AssemblyName System.Windows.Forms
$bounds = [System.Windows.Forms.SystemInformation]::VirtualScreen
[Console]::OutputEncoding = [System.Text.Encoding]::UTF8
[Console]::Write((ConvertTo-Json -Compress @{
  width = $bounds.Width
  height = $bounds.Height
  left = $bounds.Left
  top = $bounds.Top
}))
`);
}

async function moveMouse(params) {
  const x = Math.round(numberFrom(params, ["x", "X", "left"]));
  const y = Math.round(numberFrom(params, ["y", "Y", "top"]));
  return await runPowerShell(`
${user32Script}
[CodexUser32]::SetCursorPos(${x}, ${y}) | Out-Null
[Console]::Write('{"ok":true}')
`);
}

async function clickMouse(params, count = 1) {
  const x = Math.round(numberFrom(params, ["x", "X", "left"], Number.NaN));
  const y = Math.round(numberFrom(params, ["y", "Y", "top"], Number.NaN));
  const button = buttonFrom(params);
  const down = mouseFlags(button, "down");
  const up = mouseFlags(button, "up");
  const maybeMove = Number.isFinite(x) && Number.isFinite(y) ? `[CodexUser32]::SetCursorPos(${x}, ${y}) | Out-Null` : "";
  return await runPowerShell(`
${user32Script}
${maybeMove}
for ($i = 0; $i -lt ${count}; $i++) {
  [CodexUser32]::mouse_event(${down}, 0, 0, 0, [UIntPtr]::Zero)
  Start-Sleep -Milliseconds 35
  [CodexUser32]::mouse_event(${up}, 0, 0, 0, [UIntPtr]::Zero)
  Start-Sleep -Milliseconds 70
}
[Console]::Write('{"ok":true}')
`);
}

async function dragMouse(params) {
  const fromX = Math.round(numberFrom(params, ["fromX", "startX", "x1", "x"]));
  const fromY = Math.round(numberFrom(params, ["fromY", "startY", "y1", "y"]));
  const toX = Math.round(numberFrom(params, ["toX", "endX", "x2"]));
  const toY = Math.round(numberFrom(params, ["toY", "endY", "y2"]));
  return await runPowerShell(`
${user32Script}
[CodexUser32]::SetCursorPos(${fromX}, ${fromY}) | Out-Null
Start-Sleep -Milliseconds 80
[CodexUser32]::mouse_event(0x0002, 0, 0, 0, [UIntPtr]::Zero)
Start-Sleep -Milliseconds 120
[CodexUser32]::SetCursorPos(${toX}, ${toY}) | Out-Null
Start-Sleep -Milliseconds 120
[CodexUser32]::mouse_event(0x0004, 0, 0, 0, [UIntPtr]::Zero)
[Console]::Write('{"ok":true}')
`);
}

async function scrollMouse(params) {
  const delta = Math.round(numberFrom(params, ["delta", "wheelDelta"], 0) || -120 * numberFrom(params, ["amount", "clicks"], 1));
  return await runPowerShell(`
${user32Script}
[CodexUser32]::mouse_event(0x0800, 0, 0, ${delta}, [UIntPtr]::Zero)
[Console]::Write('{"ok":true}')
`);
}

function sendKeysLiteral(text) {
  return text
    .replaceAll("{", "{{}")
    .replaceAll("}", "{}}")
    .replaceAll("+", "{+}")
    .replaceAll("^", "{^}")
    .replaceAll("%", "{%}")
    .replaceAll("~", "{~}")
    .replaceAll("(", "{(}")
    .replaceAll(")", "{)}")
    .replaceAll("[", "{[}")
    .replaceAll("]", "{]}")
    .replaceAll("\n", "{ENTER}");
}

function normalizeKey(key) {
  const value = String(key).trim();
  const upper = value.toUpperCase();
  const aliases = {
    ENTER: "{ENTER}",
    RETURN: "{ENTER}",
    ESC: "{ESC}",
    ESCAPE: "{ESC}",
    TAB: "{TAB}",
    BACKSPACE: "{BACKSPACE}",
    DELETE: "{DELETE}",
    DEL: "{DELETE}",
    SPACE: " ",
    UP: "{UP}",
    DOWN: "{DOWN}",
    LEFT: "{LEFT}",
    RIGHT: "{RIGHT}",
    HOME: "{HOME}",
    END: "{END}",
    PAGEUP: "{PGUP}",
    PAGEDOWN: "{PGDN}",
  };
  if (aliases[upper]) return aliases[upper];
  if (/^F([1-9]|1[0-2])$/.test(upper)) return `{${upper}}`;
  return sendKeysLiteral(value);
}

async function sendKeys(keys) {
  const encoded = Buffer.from(keys, "utf8").toString("base64");
  return await runPowerShell(`
Add-Type -AssemblyName System.Windows.Forms
$keys = [System.Text.Encoding]::UTF8.GetString([Convert]::FromBase64String("${encoded}"))
[System.Windows.Forms.SendKeys]::SendWait($keys)
[Console]::Write('{"ok":true}')
`);
}

async function typeText(params) {
  return await sendKeys(sendKeysLiteral(textFrom(params)));
}

async function keypress(params) {
  return await sendKeys(normalizeKey(keyFrom(params)));
}

export class WindowsHelperTransport {
  constructor({ helperArgs = [], helperCommand = null } = {}) {
    this.helperArgs = helperArgs;
    this.helperCommand = helperCommand;
    log({ event: "transport-created", helperCommand, helperArgs }).catch(() => {});
  }

  async request(method, params = {}, options = {}) {
    await log({ event: "request", method, params, hasTurnMetadata: !!options?.codexTurnMetadata });
    const name = String(method || "").replace(/[-_]/g, "").toLowerCase();
    if (name === "ping") return "pong";
    if (["screenshot", "takescreenshot", "capture", "captureimage", "capturescreen", "screencapture"].includes(name)) return await screenshot(params);
    if (["screeninfo", "getscreeninfo", "displays", "getdisplays", "screenstate"].includes(name)) return await screenInfo(params);
    if (["movemouse", "mousemove", "move"].includes(name)) return await moveMouse(params);
    if (["click", "mouseclick", "clickmouse"].includes(name)) return await clickMouse(params, 1);
    if (["doubleclick", "mousedoubleclick"].includes(name)) return await clickMouse(params, 2);
    if (["drag", "mousedrag", "dragmouse"].includes(name)) return await dragMouse(params);
    if (["scroll", "mousescroll", "scrollmouse"].includes(name)) return await scrollMouse(params);
    if (["type", "typetext", "text"].includes(name)) return await typeText(params);
    if (["keypress", "presskey", "key", "sendkey"].includes(name)) return await keypress(params);
    if (["close", "shutdown"].includes(name)) return { ok: true };
    await log({ event: "unknown-method", method, params });
    throw new Error(`Unsupported local Computer Use helper method: ${method}`);
  }

  async close() {
    await log({ event: "transport-closed" });
  }
}
'@
}

function Patch-ComputerUseClientScript {
  param([string]$ClientPath)

  if (-not (Test-Path -LiteralPath $ClientPath -PathType Leaf)) {
    throw "Computer Use client script not found: $ClientPath"
  }

  $content = [System.IO.File]::ReadAllText($ClientPath)
  $marker = 'computer_use_client_base_file_url_patch'
  if ($content.Contains($marker)) {
    return
  }

  $oldImport = 'import { WindowsComputerUseClientBase } from "@oai/sky/dist/project/cua/sky_js/src/targets/windows/internal/computer_use_client_base.js";'
  if (-not $content.Contains($oldImport)) {
    Write-Log "Computer Use client import anchor not found; leaving client script unchanged: $ClientPath"
    return
  }

  $replacement = @'
import { createRequire } from "node:module";
import { join, sep } from "node:path";
import { pathToFileURL } from "node:url";

const require = createRequire(import.meta.url);
const skyIndexPath = require.resolve("@oai/sky");
const skyDistNeedle = `${sep}dist${sep}`;
const skyDistIndex = skyIndexPath.indexOf(skyDistNeedle);
if (skyDistIndex === -1) {
  throw new Error(`Unable to locate @oai/sky package root from ${skyIndexPath}`);
}
const skyPackageRoot = skyIndexPath.slice(0, skyDistIndex);
const { WindowsComputerUseClientBase } = await import(
  pathToFileURL(
    join(
      skyPackageRoot,
      "dist/project/cua/sky_js/src/targets/windows/internal/computer_use_client_base.js",
    ),
  ).href,
);
// computer_use_client_base_file_url_patch
'@

  Write-Utf8NoBom $ClientPath ($content.Replace($oldImport, $replacement))
}

function Write-PluginTree {
  param([string]$Root)

  $pluginJsonPath = Join-Path $Root '.codex-plugin\plugin.json'
  $skillPath = Join-Path $Root 'skills\computer-use\SKILL.md'
  $clientPath = Join-Path $Root 'scripts\computer-use-client.mjs'
  $packagePath = Join-Path $Root 'node_modules\@oai\sky\package.json'
  $skyRoot = Split-Path -Parent $packagePath
  $distPath = Join-Path $skyRoot 'dist'
  $helperExePath = Join-Path $Root 'node_modules\@oai\sky\bin\windows\codex-computer-use.exe'
  $helperTransportPath = Join-Path $Root 'node_modules\@oai\sky\dist\project\cua\sky_js\src\targets\windows\internal\helper_transport.js'
  $runtimeSkyRoot = Get-CuaSkyRuntimeRoot
  $runtimeDistPath = Join-Path $runtimeSkyRoot 'dist'
  $runtimePackagePath = Join-Path $runtimeSkyRoot 'package.json'
  $runtimePackage = Get-Content -Raw -LiteralPath $runtimePackagePath | ConvertFrom-Json
  $runtimeVersion = [string]$runtimePackage.version
  if ([string]::IsNullOrWhiteSpace($runtimeVersion)) {
    $runtimeVersion = $PluginVersion
  }

  if (-not (Test-Path -LiteralPath $pluginJsonPath -PathType Leaf)) {
    ConvertTo-JsonFile $pluginJsonPath (Get-PluginJson)
  }
  if (-not (Test-Path -LiteralPath $skillPath -PathType Leaf)) {
    Write-Utf8NoBom $skillPath ((Get-SkillMarkdown) + "`n")
  }
  Patch-ComputerUseSkillDocumentation $skillPath $runtimeSkyRoot
  if (-not (Test-Path -LiteralPath $clientPath -PathType Leaf)) {
    Write-Log "descriptor-only Computer Use plugin uses the independent cua_node runtime: $Root"
    return
  }
  Patch-ComputerUseClientScript $clientPath

  Resolve-OrCreateDirectory $skyRoot | Out-Null
  if (Test-Path -LiteralPath $distPath) {
    Remove-ReparsePointOrDirectory $distPath
  }
  Copy-DirectoryDataOnly $runtimeDistPath $distPath

  ConvertTo-JsonFile $packagePath ([ordered]@{
    name = '@oai/sky'
    version = $runtimeVersion
    type = 'module'
    private = $true
    main = 'dist/project/cua/sky_js/src/index.js'
  })
  Write-Utf8NoBom $helperExePath "# Placeholder executable path for Codex Desktop Windows Computer Use resolution.`r`n# The local helper transport module implements the actual request handling.`r`n"
  Write-Utf8NoBom $helperTransportPath ((Get-HelperTransportJs) + "`n")
  Write-Log "overlayed Computer Use @oai/sky runtime files: $runtimeSkyRoot -> $skyRoot"
}

function Update-BundledMarketplaceManifest {
  param([string]$MarketplaceRoot)

  $manifestPath = Join-Path $MarketplaceRoot '.agents\plugins\marketplace.json'
  if (Test-Path -LiteralPath $manifestPath) {
    $json = Get-Content -Raw -Encoding UTF8 -LiteralPath $manifestPath | ConvertFrom-Json
  } else {
    $json = [pscustomobject]@{
      name = 'openai-bundled'
      interface = [pscustomobject]@{ displayName = 'OpenAI Bundled' }
      plugins = @()
    }
  }

  if (-not $json.name) {
    $json | Add-Member -NotePropertyName name -NotePropertyValue 'openai-bundled'
  }
  if (-not $json.interface) {
    $json | Add-Member -NotePropertyName interface -NotePropertyValue ([pscustomobject]@{ displayName = 'OpenAI Bundled' })
  }

  $entry = [pscustomobject]@{
    name = 'computer-use'
    source = [pscustomobject]@{
      source = 'local'
      path = './plugins/computer-use'
    }
    policy = [pscustomobject]@{
      installation = 'INSTALLED_BY_DEFAULT'
      authentication = 'ON_INSTALL'
    }
    category = 'Productivity'
  }

  $plugins = @($json.plugins | Where-Object { $_.name -ne 'computer-use' })
  $pluginNames = @{}
  foreach ($plugin in $plugins) {
    $pluginNames[[string]$plugin.name] = $true
  }

  $sourceRoot = Get-InstalledBundledMarketplaceRoot
  $sourceManifestPath = Join-Path $sourceRoot '.agents\plugins\marketplace.json'
  $sourceManifest = Get-Content -Raw -Encoding UTF8 -LiteralPath $sourceManifestPath | ConvertFrom-Json
  foreach ($sourcePlugin in @($sourceManifest.plugins)) {
    $name = [string]$sourcePlugin.name
    if ($name -ne 'computer-use' -and -not $pluginNames.ContainsKey($name)) {
      $plugins += $sourcePlugin
      $pluginNames[$name] = $true
      Write-Log "restored bundled marketplace entry from installed package: $name"
    }
  }

  $json.plugins = @($entry) + $plugins
  ConvertTo-JsonFile $manifestPath $json
}

function Get-StableBundledMarketplaceRoot {
  param([string]$CodexHomeResolved)

  $tmpRoot = Join-Path $CodexHomeResolved '.tmp'
  if (Test-Path -LiteralPath $tmpRoot -PathType Container) {
    $tmpItem = Get-Item -LiteralPath $tmpRoot -Force
    if (($tmpItem.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -ne 0) {
      $target = [string](@($tmpItem.Target) | Select-Object -First 1)
      if (-not [string]::IsNullOrWhiteSpace($target)) {
        if (-not [System.IO.Path]::IsPathRooted($target)) {
          $target = Join-Path (Split-Path -Parent $tmpRoot) $target
        }
        $target = [System.IO.Path]::GetFullPath($target)
        return Join-Path (Split-Path -Parent $target) 'openai-bundled-marketplace'
      }
    }
  }

  return Join-Path $CodexHomeResolved 'marketplaces\openai-bundled-local'
}

function Get-NodeReplTrustedRoots {
  param([string]$MarketplaceRoot)

  return @($MarketplaceRoot, (Join-Path (Split-Path -Parent $MarketplaceRoot) 'openai-bundled-cache')) |
    Where-Object { Test-Path -LiteralPath $_ -PathType Container } |
    ForEach-Object { (Resolve-Path -LiteralPath $_).Path } |
    Select-Object -Unique
}

function Get-ReservedBundledMarketplaceRoot {
  param([string]$CodexHomeResolved)

  return Join-Path $CodexHomeResolved '.tmp\bundled-marketplaces\openai-bundled'
}

function Test-BundledMarketplaceRootUsable {
  param([string]$Root)

  if ([string]::IsNullOrWhiteSpace($Root)) {
    return $false
  }
  $manifest = Join-Path $Root '.agents\plugins\marketplace.json'
  if (-not (Test-Path -LiteralPath $manifest -PathType Leaf)) {
    return $false
  }
  try {
    $json = [System.IO.File]::ReadAllText($manifest, [System.Text.UTF8Encoding]::new($false)) | ConvertFrom-Json
  } catch {
    return $false
  }
  return ([string]$json.name -eq 'openai-bundled')
}

function Test-BundledMarketplaceLoadedWithCodexCli {
  $codexPath = $null
  try {
    $codexPath = Get-UsableCodexCliPath 'inspect loaded marketplaces'
  } catch {
    return $null
  }
  $output = @(& $codexPath plugin marketplace list --json 2>&1)
  if ($LASTEXITCODE -ne 0) {
    return $null
  }
  try {
    $json = (($output | ForEach-Object { [string]$_ }) -join [Environment]::NewLine) | ConvertFrom-Json -ErrorAction Stop
  } catch {
    return $null
  }
  return [bool](@($json.marketplaces) | Where-Object { [string]$_.name -eq 'openai-bundled' })
}

function Get-ConfiguredBundledMarketplaceRoot {
  param([string]$StableMarketplaceRoot)

  # codex-cli 0.149 made `openai-bundled` a reserved marketplace name that is
  # only loaded from the Desktop-materialized root. Older CLIs load the stable
  # local copy. Probe the loaded marketplaces instead of guessing from a version
  # string: this must run after the stable source has been written, so a `false`
  # result means the CLI silently dropped that source and the reserved root is
  # the only one it will load.
  $reservedRoot = Get-ReservedBundledMarketplaceRoot (Resolve-OrCreateDirectory $CodexHome)
  if (-not (Test-BundledMarketplaceRootUsable $reservedRoot)) {
    return $StableMarketplaceRoot
  }
  if ([System.IO.Path]::GetFullPath($StableMarketplaceRoot) -eq [System.IO.Path]::GetFullPath($reservedRoot)) {
    return $StableMarketplaceRoot
  }
  if ((Test-BundledMarketplaceLoadedWithCodexCli) -eq $false) {
    return $reservedRoot
  }
  return $StableMarketplaceRoot
}

function Get-PreferredBundledMarketplaceRoot {
  param(
    [string]$ConfigPath,
    [string]$StableMarketplaceRoot
  )

  # Prefer whatever root the previous run settled on, so a machine that already
  # needs the reserved root does not get rewritten to the stable copy and back
  # on every call.
  $reservedRoot = Get-ReservedBundledMarketplaceRoot (Resolve-OrCreateDirectory $CodexHome)
  if (-not (Test-BundledMarketplaceRootUsable $reservedRoot)) {
    return $StableMarketplaceRoot
  }
  if (-not (Test-Path -LiteralPath $ConfigPath -PathType Leaf)) {
    return $StableMarketplaceRoot
  }
  $content = [System.IO.File]::ReadAllText($ConfigPath, [System.Text.UTF8Encoding]::new($false))
  $headerPattern = Get-CodexTomlHeaderPattern '[marketplaces.openai-bundled]'
  $keyPattern = Get-CodexTomlKeyPattern 'source'
  $match = [regex]::Match($content, "(?ms)^$headerPattern\s*\r?\n(?:(?!^\[).)*?^\s*$keyPattern\s*=\s*['`"](?<value>[^'`"]+)['`"]\s*$")
  if (-not $match.Success) {
    return $StableMarketplaceRoot
  }
  $current = $match.Groups['value'].Value
  if ($current.StartsWith('\\?\')) {
    $current = $current.Substring(4)
  }
  try {
    $current = [System.IO.Path]::GetFullPath($current)
  } catch {
    return $StableMarketplaceRoot
  }
  if ($current -eq [System.IO.Path]::GetFullPath($reservedRoot)) {
    return $reservedRoot
  }
  return $StableMarketplaceRoot
}

function Get-ComputerUsePipeConfigState {
  param([string]$ConfigPath)

  if (-not (Test-Path -LiteralPath $ConfigPath -PathType Leaf)) {
    return [pscustomobject]@{ Present = $false; Active = $false; PipePath = '' }
  }

  $content = [System.IO.File]::ReadAllText($ConfigPath, [System.Text.UTF8Encoding]::new($false))
  $present = $content -match '(?m)^\s*SKY_CUA_NATIVE_PIPE(?:_DIRECTORY)?\s*='
  if (-not $present) {
    return [pscustomobject]@{ Present = $false; Active = $false; PipePath = '' }
  }

  $enabledMatch = [regex]::Match($content, '(?m)^\s*SKY_CUA_NATIVE_PIPE\s*=\s*["''](?<value>[^"'']+)["'']\s*$')
  $directoryMatch = [regex]::Match($content, '(?m)^\s*SKY_CUA_NATIVE_PIPE_DIRECTORY\s*=\s*["''](?<value>[^"'']+)["'']\s*$')
  $pipePath = if ($directoryMatch.Success) { $directoryMatch.Groups['value'].Value } else { '' }
  $active = (
    $enabledMatch.Success -and
    $enabledMatch.Groups['value'].Value -eq '1' -and
    $directoryMatch.Success -and
    $pipePath.StartsWith('\\.\pipe\codex-computer-use-', [StringComparison]::OrdinalIgnoreCase) -and
    (Test-Path -LiteralPath $pipePath)
  )

  return [pscustomobject]@{ Present = $true; Active = $active; PipePath = $pipePath }
}

function Sync-ReservedBundledMarketplaceVersions {
  param([string]$InstalledMarketplaceRoot)

  $reservedRoot = Get-ReservedBundledMarketplaceRoot (Resolve-OrCreateDirectory $CodexHome)
  if (-not (Test-BundledMarketplaceRootUsable $reservedRoot)) { return }
  $manifest = Get-Content -Raw -LiteralPath (Join-Path $reservedRoot '.agents\plugins\marketplace.json') | ConvertFrom-Json
  $packagedNames = @(Get-BundledMarketplacePluginNames $InstalledMarketplaceRoot)
  foreach ($entry in $manifest.plugins) {
    $name = [string]$entry.name
    if ($name -notmatch '^[A-Za-z0-9][A-Za-z0-9._-]*$' -or $packagedNames -notcontains $name) { continue }
    if (-not (Test-BundledMarketplacePluginPublishable $InstalledMarketplaceRoot $name)) { continue }
    $source = Join-Path $InstalledMarketplaceRoot "plugins\$name"
    $target = Join-Path $reservedRoot "plugins\$name"
    Assert-UnderPath $target $reservedRoot
    $expectedVersion = Get-PluginVersion $source
    $currentVersion = ''
    if (Test-Path -LiteralPath (Join-Path $target '.codex-plugin\plugin.json') -PathType Leaf) {
      $currentVersion = Get-PluginVersion $target
    }
    if ($currentVersion -eq $expectedVersion) { continue }
    if (Test-Path -LiteralPath $target) {
      $backupRoot = Join-Path $CodexHome ('backups\bundled-marketplace-drift\' + (Get-Date -Format 'yyyyMMdd-HHmmss-fff') + '-' + [guid]::NewGuid().ToString('N'))
      Copy-DirectoryDataOnly $target (Join-Path $backupRoot $name)
      Write-Log "reserved bundled plugin backup: $backupRoot"
    }
    # Refresh only entries Desktop already published. Do not introduce optional
    # or INTERNAL_ONLY descriptors, and source bytes from the installed package.
    Copy-DirectoryDataOnly $source $target
    if ($name -eq 'computer-use') { Write-PluginTree $target }
    Write-Log "refreshed reserved bundled plugin: $name $currentVersion -> $expectedVersion"
  }
}

function Sync-InstalledBundledPluginVersions {
  param([string]$InstalledMarketplaceRoot)

  $before = Get-BundledMarketplacePluginListWithCodexCli
  $packagedNames = @(Get-BundledMarketplacePluginNames $InstalledMarketplaceRoot)
  foreach ($entry in @($before.installed)) {
    $name = [string]$entry.name
    if (-not [bool]$entry.installed -or $name -notmatch '^[A-Za-z0-9][A-Za-z0-9._-]*$' -or
        [string]$entry.pluginId -ne "$name@openai-bundled" -or $packagedNames -notcontains $name) { continue }
    if (-not (Test-BundledMarketplacePluginPublishable $InstalledMarketplaceRoot $name)) { continue }
    $expectedVersion = Get-PluginVersion (Join-Path $InstalledMarketplaceRoot "plugins\$name")
    if ([string]$entry.version -eq $expectedVersion) { continue }
    $wasEnabled = [bool]$entry.enabled
    $configPath = Join-Path $CodexHome 'config.toml'
    Backup-ConfigBeforeOverwrite $configPath 'refresh-installed-bundled-plugin'
    Stop-OpenAiBundledExtensionHosts @((Join-Path $CodexHome "plugins\cache\openai-bundled\$name"))
    try {
      Install-BundledMarketplacePluginWithCodexCli $name
    } finally {
      # `plugin add` enables the upgraded entry; preserve a user's disabled
      # optional plugin even when registration or subsequent validation fails.
      if (-not $wasEnabled) {
        Set-TomlTableKey $configPath ('[plugins."' + $name + '@openai-bundled"]') 'enabled' $false 'preserve-disabled-bundled-plugin'
      }
    }
    $after = Get-BundledMarketplacePluginListWithCodexCli
    $matches = @($after.installed | Where-Object { [string]$_.pluginId -eq "$name@openai-bundled" -and [bool]$_.installed })
    if ($matches.Count -ne 1 -or [string]$matches[0].version -ne $expectedVersion -or [bool]$matches[0].enabled -ne $wasEnabled) {
      throw "bundled plugin upgrade did not preserve version and enablement: $name@openai-bundled"
    }
    Write-Log "upgraded existing bundled plugin: $name@$expectedVersion enabled=$wasEnabled"
  }
}

function Test-InstalledBundledPluginVersions {
  param([string]$InstalledMarketplaceRoot, [string]$CliPath)

  $plugins = Get-BundledMarketplacePluginListWithCodexCli -CliPath $CliPath
  $packagedNames = @(Get-BundledMarketplacePluginNames $InstalledMarketplaceRoot)
  foreach ($entry in @($plugins.installed)) {
    $name = [string]$entry.name
    if (-not [bool]$entry.installed -or $name -notmatch '^[A-Za-z0-9][A-Za-z0-9._-]*$' -or
        [string]$entry.pluginId -ne "$name@openai-bundled" -or $packagedNames -notcontains $name) { continue }
    if (-not (Test-BundledMarketplacePluginPublishable $InstalledMarketplaceRoot $name)) { continue }
    $expectedVersion = Get-PluginVersion (Join-Path $InstalledMarketplaceRoot "plugins\$name")
    if ([string]$entry.version -ne $expectedVersion) {
      throw "installed bundled plugin version drift: $name@openai-bundled package=$expectedVersion cli=$($entry.version)"
    }
  }
}

function Update-CodexConfig {
  param([string]$MarketplaceRoot)

  $configPath = Join-Path $CodexHome 'config.toml'
  $preferredRoot = Get-PreferredBundledMarketplaceRoot $configPath $MarketplaceRoot
  Set-TomlTable $configPath '[marketplaces.openai-bundled]' @{
    last_updated = [DateTime]::UtcNow.ToString('yyyy-MM-ddTHH:mm:ssZ')
    source = '\\?\' + $preferredRoot
    source_type = 'local'
  }
  $effectiveRoot = Get-ConfiguredBundledMarketplaceRoot $preferredRoot
  if ([System.IO.Path]::GetFullPath($effectiveRoot) -ne [System.IO.Path]::GetFullPath($preferredRoot)) {
    Write-Log "codex-cli refused the local bundled marketplace source; repointing marketplaces.openai-bundled at the reserved root: $effectiveRoot"
    Set-TomlTable $configPath '[marketplaces.openai-bundled]' @{
      last_updated = [DateTime]::UtcNow.ToString('yyyy-MM-ddTHH:mm:ssZ')
      source = '\\?\' + $effectiveRoot
      source_type = 'local'
    }
  }
  Set-TomlTable $configPath '[plugins."computer-use@openai-bundled"]' @{
    enabled = $true
  }
  Set-TomlTable $configPath '[plugins."browser@openai-bundled"]' @{
    enabled = $true
  }
  Set-TomlTable $configPath '[plugins."chrome@openai-bundled"]' @{
    enabled = $true
  }
  Set-TomlTable $configPath '[windows]' @{
    sandbox = 'unelevated'
  }
  $trustedRoots = @(Get-NodeReplTrustedRoots $MarketplaceRoot)
  if ($trustedRoots.Count -gt 0) {
    Set-TomlTableKey $configPath '[mcp_servers.node_repl.env]' 'NODE_REPL_TRUSTED_CODE_PATHS' ($trustedRoots -join ';') 'set-node-repl-trusted-code-paths'
  }
  $browserPluginRoot = Join-Path $MarketplaceRoot 'plugins\browser'
  if (Test-Path -LiteralPath $browserPluginRoot -PathType Container) {
    $browserVersion = Get-PluginVersion $browserPluginRoot
    $browserServicePath = Join-Path (Split-Path -Parent $MarketplaceRoot) "openai-bundled-cache\browser\$browserVersion\scripts\browser-service.mjs"
    if (Test-Path -LiteralPath $browserServicePath -PathType Leaf) {
      $trustedServices = '{"browser":"' + ($browserServicePath -replace '\\', '/') + '","sky":"@oai/sky/service"}'
      Set-TomlTableKey $configPath '[mcp_servers.node_repl.env]' 'NODE_REPL_TRUSTED_SERVICES' $trustedServices 'set-node-repl-trusted-services'
    }
  }
  $pipeState = Get-ComputerUsePipeConfigState $configPath
  if ($pipeState.Present -and $pipeState.Active) {
    Write-Log "preserving active Computer Use pipe config: $($pipeState.PipePath)"
  } else {
    Remove-TomlTableKeys $configPath '[mcp_servers.node_repl.env]' @(
      'SKY_CUA_NATIVE_PIPE',
      'SKY_CUA_NATIVE_PIPE_DIRECTORY'
    ) 'remove-stale-computer-use-pipe-env'
  }
}

function Test-TomlSyntax {
  param([string]$ConfigPath)

  $python = Get-Command python -ErrorAction SilentlyContinue | Select-Object -First 1
  if (-not $python) {
    Write-Log 'warning: python not found; skipping tomllib syntax validation'
    return
  }

  $script = @'
import pathlib
import sys
import tomllib

path = pathlib.Path(sys.argv[1])
tomllib.loads(path.read_text(encoding="utf-8"))
'@
  $temp = Join-Path $env:TEMP ('codex-toml-validate-' + [guid]::NewGuid().ToString('N') + '.py')
  try {
    Write-Utf8NoBom $temp $script
    & $python.Source $temp $ConfigPath
    if ($LASTEXITCODE -ne 0) {
      throw "tomllib validation failed for $ConfigPath"
    }
  } finally {
    Remove-Item -LiteralPath $temp -Force -ErrorAction SilentlyContinue
  }
}

function Get-CuaSkyRuntimeRoot {
  $runtimeRoot = Join-Path $env:LOCALAPPDATA 'OpenAI\Codex\runtimes\cua_node'
  $candidates = @()

  if (Test-Path -LiteralPath $runtimeRoot -PathType Container) {
    $candidates += foreach ($runtime in (Get-ChildItem -LiteralPath $runtimeRoot -Directory -ErrorAction SilentlyContinue)) {
      $skyRoot = Join-Path $runtime.FullName 'bin\node_modules\@oai\sky'
      $basePath = Join-Path $skyRoot 'dist\project\cua\sky_js\src\targets\windows\internal\computer_use_client_base.js'
      $packagePath = Join-Path $skyRoot 'package.json'
      if ((Test-Path -LiteralPath $basePath -PathType Leaf) -and (Test-Path -LiteralPath $packagePath -PathType Leaf)) {
        $packageItem = Get-Item -LiteralPath $packagePath
        [pscustomobject]@{
          Path = $skyRoot
          LastWriteTime = $packageItem.LastWriteTime
          Priority = 0
        }
      }
    }
  }

  $pkg = Get-AppxPackage -Name OpenAI.Codex -ErrorAction SilentlyContinue |
    Sort-Object Version -Descending |
    Select-Object -First 1
  if ($pkg) {
    $packageSkyRoot = Join-Path $pkg.InstallLocation 'app\resources\cua_node\bin\node_modules\@oai\sky'
    $packageBasePath = Join-Path $packageSkyRoot 'dist\project\cua\sky_js\src\targets\windows\internal\computer_use_client_base.js'
    $packagePath = Join-Path $packageSkyRoot 'package.json'
    if ((Test-Path -LiteralPath $packageBasePath -PathType Leaf) -and (Test-Path -LiteralPath $packagePath -PathType Leaf)) {
      $packageItem = Get-Item -LiteralPath $packagePath
      $candidates += [pscustomobject]@{
        Path = $packageSkyRoot
        LastWriteTime = $packageItem.LastWriteTime
        Priority = 1
      }
    }
  }

  # Prefer the extracted per-user runtime. Executables inside WindowsApps can
  # be readable yet fail to spawn with EPERM from an ordinary PowerShell/Node
  # process. The package copy remains a discovery fallback only.
  $selected = @($candidates | Sort-Object Priority, @{ Expression = 'LastWriteTime'; Descending = $true } | Select-Object -First 1)
  if ($selected.Count -eq 0) {
    throw "no usable Codex CUA @oai/sky runtime was found under $runtimeRoot or the installed Codex package"
  }

  return $selected[0].Path
}

function Get-ComputerUseNodeReplContextPatchStatus {
  param([string]$HelperTransportPath)

  $patcher = Join-Path $PSScriptRoot 'patch-computer-use-node-repl-context.ps1'
  if (-not (Test-Path -LiteralPath $patcher -PathType Leaf)) {
    throw "Computer Use node_repl context patcher is missing: $patcher"
  }

  $statusOutput = @(& $patcher -HelperTransportPath $HelperTransportPath -CodexHome $CodexHome -Json)
  $statusJson = [string]($statusOutput | Select-Object -Last 1)
  if ([string]::IsNullOrWhiteSpace($statusJson)) {
    throw "Computer Use node_repl context patcher returned no status: $HelperTransportPath"
  }
  return $statusJson | ConvertFrom-Json
}

function Repair-ComputerUseNodeReplContext {
  $runtimeSkyRoot = Get-CuaSkyRuntimeRoot
  $helperTransportPath = Join-Path $runtimeSkyRoot 'dist\project\cua\sky_js\src\targets\windows\internal\helper_transport.js'
  $status = Get-ComputerUseNodeReplContextPatchStatus $helperTransportPath
  $patcher = Join-Path $PSScriptRoot 'patch-computer-use-node-repl-context.ps1'

  if ($status.State -eq 'patched') {
    Write-Log "Computer Use node_repl request-context patch already installed: $($status.Sha256)"
    return
  }
  if ($status.State -eq 'original-patchable') {
    & $patcher -HelperTransportPath $helperTransportPath -CodexHome $CodexHome -Install
    $verified = Get-ComputerUseNodeReplContextPatchStatus $helperTransportPath
    if ($verified.State -ne 'patched') {
      throw "Computer Use node_repl request-context patch did not reach patched state: $($verified.State)"
    }
    Write-Log "Computer Use node_repl request-context patch installed: $($verified.Sha256)"
    return
  }
  if ($status.State -eq 'unsupported-modified') {
    throw "Computer Use helper transport contains an unrecognized request-context patch: $helperTransportPath / $($status.Sha256)"
  }
  if ($status.State -like 'patched-backup-*') {
    throw "Computer Use helper transport patch does not have its verified original backup: state=$($status.State) path=$($status.BackupPath)"
  }

  Write-Log "Computer Use node_repl request-context patch is not applicable to this runtime: sky=$($status.SkyVersion) sha256=$($status.Sha256)"
}

function Test-ComputerUseNodeReplContextPatch {
  param([string]$HelperTransportPath)

  $status = Get-ComputerUseNodeReplContextPatchStatus $HelperTransportPath
  if ($status.State -eq 'patched') {
    Write-Log "Computer Use node_repl request-context patch verification ok: $($status.Sha256)"
    return
  }
  if ($status.State -eq 'original-patchable') {
    throw "known Computer Use cross-call approval failure is unpatched: $HelperTransportPath / run -VerifyOnly to repair it"
  }
  if ($status.State -eq 'unsupported-modified') {
    throw "Computer Use helper transport has an unrecognized request-context patch: $HelperTransportPath / $($status.Sha256)"
  }
  if ($status.State -like 'patched-backup-*') {
    throw "Computer Use helper transport patch backup is missing or invalid: state=$($status.State) path=$($status.BackupPath)"
  }

  Write-Log "Computer Use node_repl request-context patch profile is not required for this runtime: sky=$($status.SkyVersion) sha256=$($status.Sha256)"
}

function Get-InstalledBundledMarketplaceRoot {
  $pkg = Get-AppxPackage -Name OpenAI.Codex -ErrorAction SilentlyContinue |
    Sort-Object Version -Descending |
    Select-Object -First 1
  if (-not $pkg) {
    throw 'OpenAI.Codex package is not installed; cannot sync openai-bundled marketplace'
  }

  $root = Join-Path $pkg.InstallLocation 'app\resources\plugins\openai-bundled'
  $manifestPath = Join-Path $root '.agents\plugins\marketplace.json'
  if (-not (Test-Path -LiteralPath $manifestPath -PathType Leaf)) {
    throw "installed openai-bundled marketplace manifest not found: $manifestPath"
  }

  return $root
}

function Stop-OpenAiBundledExtensionHosts {
  param([string[]]$Roots)

  $resolvedRoots = @()
  foreach ($rootPath in $Roots) {
    if ([string]::IsNullOrWhiteSpace($rootPath) -or -not (Test-Path -LiteralPath $rootPath)) {
      continue
    }
    $resolvedRoots += (Resolve-Path -LiteralPath $rootPath -ErrorAction Stop).ProviderPath.TrimEnd('\')
  }
  if ($resolvedRoots.Count -eq 0) {
    return
  }

  $timeoutMilliseconds = 15000L
  $quietMilliseconds = 2000L
  $pollMilliseconds = 100
  $stopwatch = [System.Diagnostics.Stopwatch]::StartNew()
  $quietStartedAt = -1L
  $seenIdentities = @{}
  $lastMatches = @()

  while ($stopwatch.ElapsedMilliseconds -lt $timeoutMilliseconds) {
    $matchedCount = 0
    $currentMatches = @()
    foreach ($process in @(Get-Process -Name 'extension-host' -ErrorAction SilentlyContinue)) {
      try {
        $null = $process.Handle
        $processPath = $process.Path
        if ([string]::IsNullOrWhiteSpace($processPath)) {
          throw "unable to inspect extension-host path: pid=$($process.Id)"
        }

        $matchesRoot = $false
        foreach ($rootPath in $resolvedRoots) {
          if ($processPath.StartsWith($rootPath + '\', [StringComparison]::OrdinalIgnoreCase)) {
            $matchesRoot = $true
            break
          }
        }
        if (-not $matchesRoot) {
          continue
        }

        $matchedCount += 1
        $startedTicks = $process.StartTime.ToUniversalTime().Ticks
        $identity = "$($process.Id):$startedTicks"
        $description = "pid=$($process.Id) startedTicks=$startedTicks path=$processPath"
        $currentMatches += $description
        if (-not $seenIdentities.ContainsKey($identity)) {
          $seenIdentities[$identity] = $true
          Write-Log "stopping bundled plugin lock holder: $description"
        }

        try {
          $process.Kill()
        } catch [System.InvalidOperationException] {
          # It exited after enumeration.
        } catch {
          $hasExited = $false
          try {
            $hasExited = $process.HasExited
          } catch {
            $hasExited = $false
          }
          if (-not $hasExited) {
            throw "failed to stop bundled plugin lock holder ${description}: $($_.Exception.Message)"
          }
        }
      } catch [System.InvalidOperationException] {
        # It exited while its handle, path, or start time was being acquired.
      } finally {
        $process.Dispose()
      }
    }

    if ($matchedCount -gt 0) {
      $quietStartedAt = -1L
      $lastMatches = $currentMatches
    } else {
      if ($quietStartedAt -lt 0) {
        $quietStartedAt = $stopwatch.ElapsedMilliseconds
      }
      if (($stopwatch.ElapsedMilliseconds - $quietStartedAt) -ge $quietMilliseconds) {
        return
      }
    }
    Start-Sleep -Milliseconds $pollMilliseconds
  }

  $detail = if ($lastMatches.Count -gt 0) {
    $lastMatches -join '; '
  } else {
    'no process was present in the final scan, but the required quiet window was not established'
  }
  throw "bundled plugin lock holders did not remain stopped for ${quietMilliseconds}ms within ${timeoutMilliseconds}ms: $detail"
}

function Remove-StaleChromeNativeHostEntries {
  $statePath = Join-Path $CodexHome 'chrome-native-hosts.json'
  if (-not (Test-Path -LiteralPath $statePath -PathType Leaf)) {
    return
  }

  try {
    $json = Get-Content -Raw -LiteralPath $statePath | ConvertFrom-Json
  } catch {
    Write-Log "warning: failed to parse chrome-native-hosts.json: $($_.Exception.Message)"
    return
  }

  $entries = @($json.chromeNativeHosts)
  if ($entries.Count -eq 0) {
    return
  }

  $kept = @()
  $removed = 0
  foreach ($entry in $entries) {
    $missingPaths = @()
    foreach ($propertyName in @('extensionHostPath', 'browserClientPath')) {
      $path = [string]$entry.$propertyName
      if (-not [string]::IsNullOrWhiteSpace($path) -and -not (Test-Path -LiteralPath $path)) {
        $missingPaths += "${propertyName}=$path"
      }
    }

    if ($missingPaths.Count -gt 0) {
      Write-Log "removing stale Chrome native-host entry: $($missingPaths -join '; ')"
      $removed += 1
    } else {
      $kept += $entry
    }
  }

  if ($removed -eq 0) {
    return
  }

  $backupPath = "$statePath.stale.bak"
  if (-not (Test-Path -LiteralPath $backupPath)) {
    Copy-Item -LiteralPath $statePath -Destination $backupPath -Force
  }

  $json.chromeNativeHosts = @($kept)
  ConvertTo-JsonFile $statePath $json
}

function Get-PluginVersion {
  param([string]$PluginRoot)

  $pluginJson = Join-Path $PluginRoot '.codex-plugin\plugin.json'
  if (-not (Test-Path -LiteralPath $pluginJson -PathType Leaf)) {
    throw "missing plugin manifest: $pluginJson"
  }

  $plugin = Get-Content -Raw -LiteralPath $pluginJson | ConvertFrom-Json
  $version = [string]$plugin.version
  if ([string]::IsNullOrWhiteSpace($version)) {
    throw "plugin manifest has no version: $pluginJson"
  }

  return $version
}

function Test-BundledMarketplacePluginAvailable {
  param(
    [string]$MarketplaceRoot,
    [string]$PluginName
  )

  $pluginJson = Join-Path $MarketplaceRoot "plugins\$PluginName\.codex-plugin\plugin.json"
  if (-not (Test-Path -LiteralPath $pluginJson -PathType Leaf)) {
    return $false
  }

  $manifestPath = Join-Path $MarketplaceRoot '.agents\plugins\marketplace.json'
  if (-not (Test-Path -LiteralPath $manifestPath -PathType Leaf)) {
    return $false
  }
  try {
    $manifest = Get-Content -Raw -Encoding UTF8 -LiteralPath $manifestPath | ConvertFrom-Json
    return @($manifest.plugins | Where-Object { [string]$_.name -eq $PluginName }).Count -gt 0
  } catch {
    return $false
  }
}

function Get-BundledMarketplacePluginNames {
  param([string]$MarketplaceRoot)

  $manifestPath = Join-Path $MarketplaceRoot '.agents\plugins\marketplace.json'
  if (-not (Test-Path -LiteralPath $manifestPath -PathType Leaf)) {
    throw "missing bundled marketplace manifest: $manifestPath"
  }

  $manifest = Get-Content -Raw -Encoding UTF8 -LiteralPath $manifestPath | ConvertFrom-Json
  $pluginNames = @(
    $manifest.plugins |
      ForEach-Object { [string]$_.name } |
      Where-Object { -not [string]::IsNullOrWhiteSpace($_) } |
      Sort-Object -Unique
  )
  if ($pluginNames.Count -eq 0) {
    throw "bundled marketplace has no plugin descriptors: $MarketplaceRoot"
  }

  $incomplete = @($pluginNames | Where-Object {
    -not (Test-BundledMarketplacePluginAvailable $MarketplaceRoot $_)
  })
  if ($incomplete.Count -gt 0) {
    throw "bundled marketplace has incomplete plugin descriptors: $($incomplete -join ',')"
  }

  return $pluginNames
}

function Get-BundledMarketplacePluginPublicationPolicy {
  param(
    [string]$MarketplaceRoot,
    [string]$PluginName
  )

  # Descriptors marked INTERNAL_ONLY are deliberately withheld from the
  # marketplace mirror Desktop generates, so the CLI can never offer them.
  $descriptorPath = Join-Path $MarketplaceRoot "plugins\$PluginName\.codex-plugin\plugin.json"
  if (-not (Test-Path -LiteralPath $descriptorPath -PathType Leaf)) {
    return ''
  }

  try {
    $descriptor = Get-Content -Raw -Encoding UTF8 -LiteralPath $descriptorPath | ConvertFrom-Json -ErrorAction Stop
  } catch {
    return ''
  }

  return [string]$descriptor.publicationPolicy
}

function Test-BundledMarketplacePluginPublishable {
  param(
    [string]$MarketplaceRoot,
    [string]$PluginName
  )

  $policy = Get-BundledMarketplacePluginPublicationPolicy $MarketplaceRoot $PluginName
  return -not ($policy -and $policy.Trim() -ieq 'INTERNAL_ONLY')
}

function Get-BundledMarketplacePluginVersions {
  param(
    [string]$MarketplaceRoot,
    [string[]]$PluginNames
  )

  if (-not $PluginNames -or $PluginNames.Count -eq 0) {
    $PluginNames = @(Get-BundledMarketplacePluginNames $MarketplaceRoot)
  }

  $versions = @{}
  foreach ($pluginName in $PluginNames) {
    $pluginRoot = Join-Path $MarketplaceRoot "plugins\$pluginName"
    $versions[$pluginName] = Get-PluginVersion $pluginRoot
  }
  return $versions
}

function Get-UsableCodexCliPath {
  param([string]$FailureContext)

  $candidates = @(Get-Command codex -All -ErrorAction SilentlyContinue | Where-Object {
    $_.Source -and $_.Source -notmatch '(?i)\\WindowsApps\\'
  })
  $codex = $candidates | Where-Object { $_.Source.EndsWith('.cmd', [StringComparison]::OrdinalIgnoreCase) } | Select-Object -First 1
  if (-not $codex) {
    $codex = $candidates | Where-Object { $_.Source.EndsWith('.ps1', [StringComparison]::OrdinalIgnoreCase) } | Select-Object -First 1
  }
  if (-not $codex) {
    $codex = $candidates | Where-Object { $_.Source.EndsWith('.exe', [StringComparison]::OrdinalIgnoreCase) } | Select-Object -First 1
  }
  $codexPath = if ($codex) { [string]$codex.Source } else { '' }
  if ([string]::IsNullOrWhiteSpace($codexPath)) {
    $localBinRoot = Join-Path $env:LOCALAPPDATA 'OpenAI\Codex\bin'
    if (Test-Path -LiteralPath $localBinRoot -PathType Container) {
      $codexPath = [string](Get-ChildItem -LiteralPath $localBinRoot -Recurse -Filter 'codex.exe' -File -ErrorAction SilentlyContinue |
        Sort-Object LastWriteTimeUtc -Descending |
        Select-Object -First 1 -ExpandProperty FullName)
      if (-not [string]::IsNullOrWhiteSpace($codexPath)) {
        Write-Log "using user-local Codex CLI: $codexPath"
      }
    }
  }
  if ([string]::IsNullOrWhiteSpace($codexPath)) {
    throw "Codex CLI not found; cannot $FailureContext"
  }
  return $codexPath
}

function Install-BundledMarketplacePluginWithCodexCli {
  param(
    [Parameter(Mandatory = $true)]
    [string]$PluginName
  )

  $selector = "$PluginName@openai-bundled"
  $codexPath = Get-UsableCodexCliPath "register $selector"
  $output = @(& $codexPath plugin add $selector --json 2>&1)
  if ($LASTEXITCODE -ne 0) {
    $detail = ($output | ForEach-Object { [string]$_ }) -join [Environment]::NewLine
    throw "Codex CLI failed to register ${selector}: $detail"
  }

  Write-Log "registered bundled plugin with Codex CLI: $selector"
}

function Assert-BundledMarketplacePluginInstalledWithCodexCli {
  param(
    [Parameter(Mandatory = $true)]
    [string]$PluginName
  )

  # Re-adding an already installed plugin makes the CLI back up its cache entry,
  # which fails while Desktop or an extension host holds those files. The
  # invariant Desktop reads is the installed state itself, so only add when the
  # plugin is actually missing.
  if (Test-BundledMarketplacePluginInstalledWithCodexCli $PluginName) {
    Write-Log "bundled plugin already registered with Codex CLI: $PluginName@openai-bundled"
    return
  }

  Install-BundledMarketplacePluginWithCodexCli $PluginName
  if (-not (Test-BundledMarketplacePluginInstalledWithCodexCli $PluginName)) {
    throw "Codex CLI did not report $PluginName@openai-bundled as installed after registration"
  }
}

function Get-BundledMarketplacePluginListWithCodexCli {
  param([switch]$IncludeAvailable, [string]$CliPath)

  $codexPath = if ($CliPath) { $CliPath } else { Get-UsableCodexCliPath 'inspect bundled plugin availability' }
  $args = @('plugin', 'list', '--marketplace', 'openai-bundled', '--json')
  if ($IncludeAvailable) {
    $args = @('plugin', 'list', '--marketplace', 'openai-bundled', '--available', '--json')
  }
  $output = @(& $codexPath @args 2>&1)
  if ($LASTEXITCODE -ne 0) {
    $detail = ($output | ForEach-Object { [string]$_ }) -join [Environment]::NewLine
    throw "Codex CLI failed to list bundled plugins: $detail"
  }

  $json = ($output | ForEach-Object { [string]$_ }) -join [Environment]::NewLine
  try {
    return $json | ConvertFrom-Json -ErrorAction Stop
  } catch {
    throw "Codex CLI returned invalid bundled plugin JSON: $json"
  }
}

function Test-BundledMarketplacePluginInstalledWithCodexCli {
  param([string]$PluginName)

  $pluginList = Get-BundledMarketplacePluginListWithCodexCli
  $selector = "$PluginName@openai-bundled"
  return @($pluginList.installed | Where-Object {
    [string]$_.pluginId -eq $selector -and [bool]$_.installed
  }).Count -gt 0
}

function Test-AllBundledMarketplacePluginsAvailableWithCodexCli {
  param(
    [string]$MarketplaceRoot,
    [string]$InstalledMarketplaceRoot,
    [string]$CliPath
  )

  if ([string]::IsNullOrWhiteSpace($InstalledMarketplaceRoot)) {
    $InstalledMarketplaceRoot = Get-InstalledBundledMarketplaceRoot
  }
  $pluginNames = @(Get-BundledMarketplacePluginNames $InstalledMarketplaceRoot)
  $stablePluginNames = @(Get-BundledMarketplacePluginNames $MarketplaceRoot)
  $descriptorDrift = @(Compare-Object -ReferenceObject $pluginNames -DifferenceObject $stablePluginNames)
  if ($descriptorDrift.Count -gt 0) {
    $detail = @($descriptorDrift | ForEach-Object { "$($_.InputObject):$($_.SideIndicator)" }) -join ','
    throw "stable bundled marketplace descriptor set does not match the installed package: $detail"
  }

  $installedPluginVersions = Get-BundledMarketplacePluginVersions $InstalledMarketplaceRoot $pluginNames
  $stablePluginVersions = Get-BundledMarketplacePluginVersions $MarketplaceRoot $stablePluginNames
  foreach ($pluginName in $pluginNames) {
    $installedVersion = [string]$installedPluginVersions[$pluginName]
    $stableVersion = [string]$stablePluginVersions[$pluginName]
    if ($stableVersion -ne $installedVersion) {
      throw "stable bundled marketplace descriptor version does not match the installed package for ${pluginName}: installed=$installedVersion stable=$stableVersion"
    }
  }

  # The descriptor-set and version checks above compare two raw copies of the
  # package, so they legitimately cover every descriptor. CLI discovery cannot:
  # Desktop drops INTERNAL_ONLY descriptors when it builds the marketplace
  # mirror the CLI actually reads, so requiring them here fails every build that
  # ships one (26.901.6511.0 ships user-writing 0.1.2 that way).
  $publishableNames = @($pluginNames | Where-Object {
    Test-BundledMarketplacePluginPublishable $InstalledMarketplaceRoot $_
  })
  $withheldNames = @($pluginNames | Where-Object { $publishableNames -notcontains $_ })
  if ($withheldNames.Count -gt 0) {
    Write-Log "bundled plugins withheld from the marketplace mirror (INTERNAL_ONLY): $($withheldNames -join ',')"
  }

  $pluginList = Get-BundledMarketplacePluginListWithCodexCli -IncludeAvailable -CliPath $CliPath
  $entries = @($pluginList.installed) + @($pluginList.available)
  foreach ($pluginName in $publishableNames) {
    $selector = "$pluginName@openai-bundled"
    $availablePlugins = @($entries | Where-Object {
      [string]$_.pluginId -eq $selector
    })
    if ($availablePlugins.Count -eq 0) {
      throw "bundled plugin is not discoverable as installed or available: $selector"
    }

    $installedVersion = [string]$installedPluginVersions[$pluginName]
    foreach ($availablePlugin in $availablePlugins) {
      $cliVersion = [string]$availablePlugin.version
      if ([string]::IsNullOrWhiteSpace($cliVersion)) {
        throw "bundled plugin CLI entry has no version: $selector"
      }
      if ($cliVersion -ne $installedVersion) {
        throw "bundled plugin CLI version does not match the installed package for ${selector}: installed=$installedVersion cli=$cliVersion"
      }
    }

    $sourcePath = [string]$availablePlugins[0].source.path
    $descriptorPath = if ([string]::IsNullOrWhiteSpace($sourcePath)) {
      $null
    } else {
      Join-Path $sourcePath '.codex-plugin\plugin.json'
    }
    if ([string]::IsNullOrWhiteSpace($descriptorPath) -or -not (Test-Path -LiteralPath $descriptorPath -PathType Leaf)) {
      throw "bundled plugin has no installable local source: $selector"
    }
  }
  Write-Log "all publishable bundled marketplace plugins are available without changing install state: $($publishableNames -join ',')"
}

function Sync-OpenAiBundledPluginCache {
  param(
    [string]$MarketplaceRoot,
    [string]$PluginName
  )

  $sourcePluginRoot = Join-Path $MarketplaceRoot "plugins\$PluginName"
  $version = Get-PluginVersion $sourcePluginRoot
  $cacheRoot = Join-Path $CodexHome "plugins\cache\openai-bundled\$PluginName"
  $cacheVersionRoot = Join-Path $cacheRoot $version
  $latestPath = Join-Path $cacheRoot 'latest'

  Resolve-OrCreateDirectory $cacheRoot | Out-Null
  Assert-UnderPath $cacheVersionRoot $cacheRoot
  Assert-UnderPath $latestPath $cacheRoot

  Stop-OpenAiBundledExtensionHosts @($sourcePluginRoot, $cacheRoot)

  Write-Log "syncing bundled plugin cache: $PluginName@$version"
  if (Test-Path -LiteralPath $cacheVersionRoot) {
    Remove-ReparsePointOrDirectory $cacheVersionRoot
  }

  Copy-DirectoryDataOnly $sourcePluginRoot $cacheVersionRoot

  if (Test-Path -LiteralPath $latestPath) {
    Remove-ReparsePointOrDirectory $latestPath
  }
  New-Item -ItemType Junction -Path $latestPath -Target $cacheVersionRoot | Out-Null
  Write-Log "updated bundled plugin latest junction: $latestPath -> $cacheVersionRoot"

  return $cacheVersionRoot
}

function Get-ChromeNativeMessagingSettings {
  param([string]$ChromeCacheRoot)

  $extensionIdsPath = Join-Path $ChromeCacheRoot 'scripts\extension-ids.json'
  if (-not (Test-Path -LiteralPath $extensionIdsPath -PathType Leaf)) {
    throw "missing Chrome extension ID descriptor: $extensionIdsPath"
  }

  try {
    $extensionIdsDocument = Get-Content -Raw -Encoding UTF8 -LiteralPath $extensionIdsPath | ConvertFrom-Json
  } catch {
    throw "failed to parse Chrome extension ID descriptor ${extensionIdsPath}: $($_.Exception.Message)"
  }

  $extensionIds = @($extensionIdsDocument.extensionIds | ForEach-Object { ([string]$_).Trim() })
  if ($extensionIds.Count -eq 0) {
    throw "Chrome extension ID descriptor has no top-level extensionIds: $extensionIdsPath"
  }

  $seenExtensionIds = @{}
  $allowedOrigins = @()
  foreach ($extensionId in $extensionIds) {
    if ($extensionId -cnotmatch '^[a-p]{32}$') {
      throw "Chrome extension ID descriptor contains an invalid extension ID: $extensionId"
    }
    if ($seenExtensionIds.ContainsKey($extensionId)) {
      throw "Chrome extension ID descriptor contains a duplicate extension ID: $extensionId"
    }
    $seenExtensionIds[$extensionId] = $true
    $allowedOrigins += "chrome-extension://$extensionId/"
  }

  $hostName = [string]$extensionIdsDocument.extensionHostName
  $registryRoot = [string]$extensionIdsDocument.windowsNativeMessaging.registryRoot
  if ([string]::IsNullOrWhiteSpace($hostName)) {
    throw "Chrome extension ID descriptor has no extensionHostName: $extensionIdsPath"
  }
  if ([string]::IsNullOrWhiteSpace($registryRoot) -or -not $registryRoot.StartsWith('HKCU\', [System.StringComparison]::OrdinalIgnoreCase)) {
    throw "Chrome extension ID descriptor has an invalid HKCU native messaging registry root: $extensionIdsPath"
  }

  return [pscustomobject]@{
    AllowedOrigins = $allowedOrigins
    BrowserClientPath = (Join-Path $ChromeCacheRoot 'scripts\browser-client.mjs')
    ExtensionIds = $extensionIds
    ExtensionHostConfigPath = (Join-Path $ChromeCacheRoot 'extension-host\windows\x64\extension-host-config.json')
    ExtensionIdsPath = $extensionIdsPath
    HostExecutable = (Join-Path $ChromeCacheRoot 'extension-host\windows\x64\extension-host.exe')
    HostName = $hostName
    InstallManifestPath = (Join-Path $ChromeCacheRoot 'scripts\installManifest.mjs')
    ManifestPath = (Join-Path $env:LOCALAPPDATA "OpenAI\extension\$hostName.json")
    RegistryKey = "$registryRoot\$hostName"
  }
}

function Test-FilesMatchByContent {
  param(
    [string]$CandidatePath,
    [string]$ReferencePath
  )

  if (-not (Test-Path -LiteralPath $CandidatePath -PathType Leaf) -or -not (Test-Path -LiteralPath $ReferencePath -PathType Leaf)) {
    return $false
  }
  if ((Get-Item -LiteralPath $CandidatePath).Length -ne (Get-Item -LiteralPath $ReferencePath).Length) {
    return $false
  }
  return (Get-FileHash -LiteralPath $CandidatePath -Algorithm SHA256).Hash -eq
    (Get-FileHash -LiteralPath $ReferencePath -Algorithm SHA256).Hash
}

function Get-CurrentCodexAppServerRuntimeInventory {
  param(
    [string]$PackageResourcesRoot,
    [string]$LocalCodexRoot = (Join-Path $env:LOCALAPPDATA 'OpenAI\Codex'),
    [string]$CodexHomeRoot = $CodexHome
  )

  $package = $null
  if ([string]::IsNullOrWhiteSpace($PackageResourcesRoot)) {
    $package = Get-RegisteredCodexDesktopPackage
    $PackageResourcesRoot = (Get-RegisteredDesktopRuntimePaths $package).Resources
  }

  $packageCodex = Join-Path $PackageResourcesRoot 'codex.exe'
  $packageCuaBin = Join-Path $PackageResourcesRoot 'cua_node\bin'
  $packageNode = Join-Path $packageCuaBin 'node.exe'
  $packageNodeRepl = Join-Path $packageCuaBin 'node_repl.exe'
  foreach ($requiredPath in @($packageCodex, $packageNode, $packageNodeRepl)) {
    if (-not (Test-Path -LiteralPath $requiredPath -PathType Leaf)) {
      throw "current Codex package runtime is incomplete: $requiredPath"
    }
  }

  $live = if ($package) { Get-RegisteredDesktopRuntimeEvidence $package } else { [pscustomobject]@{ Backends=@(); NodeRepls=@() } }
  if ($live -and ($packageCodex -in $live.Backends -or $packageNodeRepl -in $live.NodeRepls)) {
    if ($live.Backends.Count -ne 1 -or $live.Backends[0] -ine $packageCodex -or
        @($live.NodeRepls | Where-Object { $_ -ine $packageNodeRepl }).Count -gt 0) {
      throw 'Mixed or ambiguous packaged/extracted Desktop runtime; no local runtime repair was attempted.'
    }
    # The materialized CUA entry is checked separately, including when its REPL is still idle.
    return [pscustomobject]@{
      Layout = 'package-backed'; Package = $package; PackageResourcesRoot = $PackageResourcesRoot
      CodexCliPath = $packageCodex; NodePath = $packageNode; NodeReplPath = $packageNodeRepl; CuaBinRoot = $packageCuaBin
      ReferenceCodexCliPath = $packageCodex; ReferenceNodePath = $packageNode; ReferenceNodeReplPath = $packageNodeRepl
      AllowedCodexCliPaths = @($packageCodex); AllowedCuaBinRoots = @($packageCuaBin); LocalCodexRoot = $LocalCodexRoot
    }
  }

  $codexCandidates = @()
  $localBinRoot = Join-Path $LocalCodexRoot 'bin'
  if (Test-Path -LiteralPath $localBinRoot -PathType Container) {
    foreach ($directory in @(Get-ChildItem -LiteralPath $localBinRoot -Directory -ErrorAction SilentlyContinue)) {
      $candidate = Join-Path $directory.FullName 'codex.exe'
      if ($candidate -notmatch '(?i)[\\/]\.plugin-appserver[\\/]' -and (Test-FilesMatchByContent $candidate $packageCodex)) {
        $codexCandidates += [pscustomobject]@{ Path = $candidate; Priority = [int]($candidate -notin $live.Backends); LastWriteTime = (Get-Item $candidate).LastWriteTime }
      }
    }
  }
  $desktopManagedCodexCliPaths = @()
  $codexHomeForAppServer = $CodexHomeRoot
  if ([string]::IsNullOrWhiteSpace($codexHomeForAppServer)) {
    $codexHomeForAppServer = Join-Path $env:USERPROFILE '.codex'
  }
  $desktopManagedCodex = Join-Path $codexHomeForAppServer 'plugins\.plugin-appserver\codex.exe'
  if (Test-FilesMatchByContent $desktopManagedCodex $packageCodex) {
    $desktopManagedCodexCliPaths += [System.IO.Path]::GetFullPath($desktopManagedCodex)
  }
  $cuaCandidates = @()
  $localCuaRoot = Join-Path $LocalCodexRoot 'runtimes\cua_node'
  if (Test-Path -LiteralPath $localCuaRoot -PathType Container) {
    foreach ($directory in @(Get-ChildItem -LiteralPath $localCuaRoot -Directory -ErrorAction SilentlyContinue)) {
      $binRoot = Join-Path $directory.FullName 'bin'
      $node = Join-Path $binRoot 'node.exe'
      $nodeRepl = Join-Path $binRoot 'node_repl.exe'
      if ((Test-FilesMatchByContent $node $packageNode) -and (Test-FilesMatchByContent $nodeRepl $packageNodeRepl)) {
        $cuaCandidates += [pscustomobject]@{ NodePath = $node; NodeReplPath = $nodeRepl; BinRoot = $binRoot; Priority = [int]($nodeRepl -notin $live.NodeRepls); LastWriteTime = (Get-Item $node).LastWriteTime }
      }
    }
  }
  if ($codexCandidates.Count -eq 0) {
    throw "no current user-local Codex CLI matches the installed package under $localBinRoot; launch Codex Desktop once so it can extract the current runtime"
  }
  if ($cuaCandidates.Count -eq 0) {
    throw "no current user-local CUA Node runtime matches the installed package under $localCuaRoot; launch Codex Desktop once so it can extract the current runtime"
  }

  $selectedCodex = @($codexCandidates | Sort-Object Priority, @{ Expression = 'LastWriteTime'; Descending = $true } | Select-Object -First 1)[0]
  $selectedCua = @($cuaCandidates | Sort-Object Priority, @{ Expression = 'LastWriteTime'; Descending = $true } | Select-Object -First 1)[0]
  $nodeVersionOutput = @(& $selectedCua.NodePath --version 2>&1)
  if ($LASTEXITCODE -ne 0 -or $nodeVersionOutput.Count -eq 0) {
    throw "current user-local CUA Node runtime is not executable: $($selectedCua.NodePath)"
  }
  return [pscustomobject]@{
    Layout = 'extracted'
    CodexCliPath = $selectedCodex.Path
    NodePath = $selectedCua.NodePath
    NodeReplPath = $selectedCua.NodeReplPath
    AllowedCodexCliPaths = @($codexCandidates | ForEach-Object { $_.Path })
    DesktopManagedCodexCliPaths = @($desktopManagedCodexCliPaths)
    AllowedCuaBinRoots = @($cuaCandidates | ForEach-Object { $_.BinRoot })
    ReferenceCodexCliPath = $packageCodex
    ReferenceNodePath = $packageNode
    ReferenceNodeReplPath = $packageNodeRepl
    PackageResourcesRoot = $PackageResourcesRoot
    LocalCodexRoot = $LocalCodexRoot
  }
}

function Get-CodexNodeReplCliPin {
  param([string]$ConfigPath)
  if (-not (Test-Path -LiteralPath $ConfigPath -PathType Leaf)) { return $null }
  $content = [IO.File]::ReadAllText($ConfigPath)
  Test-CodexTomlContent $content
  $headerPattern = Get-CodexTomlHeaderPattern '[mcp_servers.node_repl.env]'
  $table = [regex]::Match($content, "(?ms)^$headerPattern[ \t]*\r?\n(?<body>(?:(?!^\[).)*)")
  if (-not $table.Success) { return $null }
  $keyPattern = Get-CodexTomlKeyPattern 'CODEX_CLI_PATH'
  $assignment = [regex]::Match($table.Groups['body'].Value, "(?m)^[ \t]*$keyPattern[ \t]*=[ \t]*(?<value>[^\r\n]*)")
  if (-not $assignment.Success) { return $null }
  $value = [regex]::Match($assignment.Groups['value'].Value, '^\s*(?<string>''[^''\r\n]*''|"(?:\\.|[^"\\\r\n])*")\s*(?:#.*)?$')
  if (-not $value.Success) { throw 'Unsupported node_repl CODEX_CLI_PATH representation; configuration left unchanged.' }
  $quoted = $value.Groups['string'].Value
  if ($quoted.StartsWith("'")) { return $quoted.Substring(1, $quoted.Length - 2) }
  try { return [string]($quoted | ConvertFrom-Json -ErrorAction Stop) }
  catch { throw 'Unsupported node_repl CODEX_CLI_PATH escape; configuration left unchanged.' }
}

function Test-ManagedCodexCliPin {
  param([string]$Path, [string]$LocalCodexRoot)
  if ([string]::IsNullOrWhiteSpace($Path) -or -not [IO.Path]::IsPathRooted($Path)) { return $false }
  $full = [IO.Path]::GetFullPath($Path)
  $directory = Split-Path -Parent $full
  $binRoot = [IO.Path]::GetFullPath((Join-Path $LocalCodexRoot 'bin')).TrimEnd('\')
  if ((Split-Path -Leaf $full) -ine 'codex.exe' -or
      (Split-Path -Parent $directory) -ine $binRoot -or
      (Split-Path -Leaf $directory) -notmatch '^[0-9a-fA-F]{16}$') { return $false }
  # Cache pins can be retired, but existing junctions/custom runtimes are not ours.
  foreach ($itemPath in @($binRoot, $directory, $full)) {
    if ((Test-Path -LiteralPath $itemPath) -and
        ((Get-Item -LiteralPath $itemPath -Force).Attributes -band [IO.FileAttributes]::ReparsePoint)) { return $false }
  }
  return $true
}

function Send-CodexExecutorEnvironmentChange {
  if (-not ('CodexEnvBroadcast' -as [type])) {
    Add-Type -TypeDefinition @'
using System;
using System.Runtime.InteropServices;
public static class CodexEnvBroadcast {
  [DllImport("user32.dll", SetLastError=true, CharSet=CharSet.Auto)]
  public static extern IntPtr SendMessageTimeout(IntPtr hWnd, uint Msg, UIntPtr wParam, string lParam, uint flags, uint timeout, out UIntPtr result);
}
'@
  }
  $result = [UIntPtr]::Zero
  $null = [CodexEnvBroadcast]::SendMessageTimeout([IntPtr]0xffff, 0x001A, [UIntPtr]::Zero, 'Environment', 0x0002, 5000, [ref]$result)
}

function Repair-CodexExecutorRuntime {
  param(
    [object]$RuntimeInventory,
    [string]$CodexHomeRoot = $CodexHome,
    [switch]$VerifyOnly,
    [switch]$SkipEnvironment
  )

  $localRoot = $RuntimeInventory.LocalCodexRoot
  if (-not $localRoot) { $localRoot = Join-Path $env:LOCALAPPDATA 'OpenAI\Codex' }
  $currentCli = [IO.Path]::GetFullPath($RuntimeInventory.CodexCliPath)
  if ($RuntimeInventory.Layout -eq 'package-backed') {
    $configPin = Get-CodexNodeReplCliPin (Join-Path $CodexHomeRoot 'config.toml')
    $userPin = if (-not $SkipEnvironment) { [Environment]::GetEnvironmentVariable('CODEX_CLI_PATH', 'User') }
    if (@(@($configPin, $userPin) | Where-Object { $_ -and $_ -ine $currentCli }).Count) {
      throw 'A persisted CLI pin differs from the active package-backed backend; no pin or runtime was changed.'
    }
    Write-Log 'package-backed executor verified; WindowsApps files and CLI pins left unchanged'
    return [pscustomobject]@{ State = 'verified'; CliPath = $currentCli; RestartRequired = $false; BackupPath = $null }
  }
  if (-not (Test-ManagedCodexCliPin $currentCli $localRoot) -or
      -not (Test-FilesMatchByContent $currentCli $RuntimeInventory.ReferenceCodexCliPath)) {
    throw 'Executor repair requires an ordinary user-local CLI matching the installed package.'
  }
  $configPath = Join-Path $CodexHomeRoot 'config.toml'
  $configPin = Get-CodexNodeReplCliPin $configPath
  $userPin = [Environment]::GetEnvironmentVariable('CODEX_CLI_PATH', 'User')
  $changes = @()
  foreach ($pin in @([pscustomobject]@{ Scope = 'node_repl'; Path = $configPin },
      [pscustomobject]@{ Scope = 'User'; Path = $userPin })) {
    if ($pin.Scope -eq 'User' -and $SkipEnvironment) { continue }
    if ([string]::IsNullOrWhiteSpace($pin.Path) -or $pin.Path -ieq $currentCli) { continue }
    if (-not (Test-ManagedCodexCliPin $pin.Path $localRoot)) {
      throw "Non-current custom CODEX_CLI_PATH ($($pin.Scope)); left unchanged: $($pin.Path)"
    }
    if ($VerifyOnly) { throw "Stale CODEX_CLI_PATH ($($pin.Scope)); restart would select the retired CLI: $($pin.Path)" }
    $changes += $pin
  }

  $missing = @()
  foreach ($name in @('codex-code-mode-host.exe', 'codex-command-runner.exe', 'codex-windows-sandbox-setup.exe')) {
    $reference = Join-Path $RuntimeInventory.PackageResourcesRoot $name
    if (-not (Test-Path -LiteralPath $reference -PathType Leaf)) { continue }
    foreach ($cliPath in @($RuntimeInventory.AllowedCodexCliPaths)) {
      if (-not (Test-ManagedCodexCliPin $cliPath $localRoot) -or
          -not (Test-FilesMatchByContent $cliPath $RuntimeInventory.ReferenceCodexCliPath)) {
        throw "Executor companion target is not a verified user-local runtime: $cliPath"
      }
      $target = Join-Path (Split-Path -Parent $cliPath) $name
      if (Test-Path -LiteralPath $target) {
        if ((Get-Item -LiteralPath $target -Force).Attributes -band [IO.FileAttributes]::ReparsePoint) {
          throw "Executor companion is a reparse point; left unchanged: $target"
        }
        if (-not (Test-FilesMatchByContent $target $reference)) {
          throw "Executor companion differs from its package; left unchanged: $target"
        }
      } elseif ($VerifyOnly) {
        throw "Missing package-matched executor companion: $target"
      } else { $missing += [pscustomobject]@{ Source = $reference; Target = $target } }
    }
  }
  if ($VerifyOnly) {
    Write-Log 'executor runtime and persisted CLI pins verified'
    $processPin = [Environment]::GetEnvironmentVariable('CODEX_CLI_PATH', 'Process')
    $restart = -not [string]::IsNullOrWhiteSpace($processPin) -and $processPin -ine $currentCli
    return [pscustomobject]@{ State = 'verified'; CliPath = $currentCli; RestartRequired = $restart; BackupPath = $null }
  }

  $backupPath = $null
  if ($changes.Count -gt 0) {
    Backup-ConfigBeforeOverwrite $configPath 'executor-runtime'
    $backupRoot = Join-Path $CodexHomeRoot 'backups\executor-runtime'
    New-Item -ItemType Directory -Force -Path $backupRoot | Out-Null
    $backupPath = Join-Path $backupRoot ((Get-Date -Format 'yyyyMMdd-HHmmss-fff') + '.json')
    ConvertTo-JsonFile $backupPath ([ordered]@{ UserCliPath = $userPin; NodeReplCliPath = $configPin;
      ConfigBackupPath = $script:ConfigBackupBeforeOverwrite[[IO.Path]::GetFullPath($configPath)]; CurrentCliPath = $currentCli })
  }
  foreach ($file in $missing) {
    Copy-Item -LiteralPath $file.Source -Destination $file.Target
    if (-not (Test-FilesMatchByContent $file.Target $file.Source)) { throw "Executor companion copy verification failed: $($file.Target)" }
  }
  foreach ($pin in $changes) {
    if ($pin.Scope -eq 'node_repl') {
      Set-TomlTableKey $configPath '[mcp_servers.node_repl.env]' 'CODEX_CLI_PATH' $currentCli 'executor-runtime'
    } else {
      [Environment]::SetEnvironmentVariable('CODEX_CLI_PATH', $currentCli, 'User')
      Send-CodexExecutorEnvironmentChange
    }
  }
  $null = Repair-CodexExecutorRuntime $RuntimeInventory $CodexHomeRoot -VerifyOnly -SkipEnvironment:$SkipEnvironment
  $processPin = [Environment]::GetEnvironmentVariable('CODEX_CLI_PATH', 'Process')
  $restart = $changes.Count -gt 0 -or (-not [string]::IsNullOrWhiteSpace($processPin) -and $processPin -ine $currentCli)
  if ($restart) { Write-Log 'Restart Codex Desktop with the verified CLI; existing app-server processes and retired runtimes were preserved.' }
  return [pscustomobject]@{ State = 'repaired'; CliPath = $currentCli; RestartRequired = $restart; BackupPath = $backupPath }
}

function Resolve-ExistingFileProviderPath {
  param([string]$Path)
  if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
    throw "required file does not exist: $Path"
  }
  return (Resolve-Path -LiteralPath $Path).ProviderPath
}

function Get-FinalFileIdentityPath {
  param([string]$Path, [switch]$Directory)

  $providerPath = if ($Directory) { Resolve-ExistingDirectory $Path } else { Resolve-ExistingFileProviderPath $Path }
  if (-not ('CodexFinalPathResolver' -as [type])) {
    Add-Type -TypeDefinition @'
using System;
using System.ComponentModel;
using System.IO;
using System.Runtime.InteropServices;
using System.Text;
using Microsoft.Win32.SafeHandles;

public static class CodexFinalPathResolver {
  [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
  private static extern SafeFileHandle CreateFile(
    string fileName,
    uint desiredAccess,
    FileShare shareMode,
    IntPtr securityAttributes,
    FileMode creationDisposition,
    uint flagsAndAttributes,
    IntPtr templateFile
  );

  [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
  private static extern uint GetFinalPathNameByHandle(
    SafeFileHandle file,
    [Out] StringBuilder filePath,
    uint filePathSize,
    uint flags
  );

  public static string Resolve(string path) {
    const uint FILE_FLAG_BACKUP_SEMANTICS = 0x02000000;
    using (SafeFileHandle handle = CreateFile(
      path,
      0,
      FileShare.ReadWrite | FileShare.Delete,
      IntPtr.Zero,
      FileMode.Open,
      FILE_FLAG_BACKUP_SEMANTICS,
      IntPtr.Zero
    )) {
      if (handle.IsInvalid) {
        throw new Win32Exception(Marshal.GetLastWin32Error(), "Unable to open path: " + path);
      }
      StringBuilder buffer = new StringBuilder(32768);
      uint length = GetFinalPathNameByHandle(handle, buffer, (uint)buffer.Capacity, 0);
      if (length == 0 || length >= buffer.Capacity) {
        throw new Win32Exception(Marshal.GetLastWin32Error(), "Unable to resolve final path: " + path);
      }
      string result = buffer.ToString();
      if (result.StartsWith(@"\\?\UNC\", StringComparison.OrdinalIgnoreCase)) {
        result = @"\\" + result.Substring(8);
      } else if (result.StartsWith(@"\\?\", StringComparison.OrdinalIgnoreCase)) {
        result = result.Substring(4);
      }
      return Path.GetFullPath(result);
    }
  }
}
'@
  }
  return [CodexFinalPathResolver]::Resolve($providerPath)
}

function Test-PathMatchesAnyCurrentFile {
  param(
    [string]$ActualPath,
    [string[]]$ExpectedPaths
  )

  if (-not (Test-Path -LiteralPath $ActualPath -PathType Leaf)) {
    return $false
  }
  $actualResolved = Get-FinalFileIdentityPath $ActualPath
  foreach ($expectedPath in @($ExpectedPaths)) {
    if (-not (Test-Path -LiteralPath $expectedPath -PathType Leaf)) {
      continue
    }
    $expectedResolved = Get-FinalFileIdentityPath $expectedPath
    if ($actualResolved -ieq $expectedResolved) {
      return $true
    }
  }
  return $false
}

function Get-CurrentChromeManifestRoots {
  param([string]$ChromeCacheRoot)

  $version = Get-PluginVersion $ChromeCacheRoot
  $candidates = @($ChromeCacheRoot, (Join-Path (Split-Path -Parent $ChromeCacheRoot) 'latest'))
  try {
    $stableMarketplaceRoot = Get-StableBundledMarketplaceRoot (Resolve-OrCreateDirectory $CodexHome)
    $stableDataRoot = Split-Path -Parent $stableMarketplaceRoot
    $stableCacheRoot = Join-Path $stableDataRoot 'openai-bundled-cache\chrome'
    $candidates += (Join-Path $stableCacheRoot $version), (Join-Path $stableCacheRoot 'latest')
  } catch {
    Write-Log "warning: unable to discover secondary stable Chrome cache root: $($_.Exception.Message)"
  }

  $roots = @()
  $seen = @{}
  foreach ($candidate in $candidates) {
    $descriptor = Join-Path $candidate '.codex-plugin\plugin.json'
    if (-not (Test-Path -LiteralPath $descriptor -PathType Leaf)) {
      continue
    }
    try {
      if ((Get-PluginVersion $candidate) -ne $version) {
        continue
      }
    } catch {
      continue
    }
    $key = [System.IO.Path]::GetFullPath($candidate).TrimEnd('\').ToLowerInvariant()
    if (-not $seen.ContainsKey($key)) {
      $seen[$key] = $true
      $roots += $candidate
    }
  }
  return $roots
}

function Get-ChromeNativeHostLayout {
  param([string]$ChromeCacheRoot, [object]$RuntimeInventory)

  if ([string]::IsNullOrWhiteSpace($RuntimeInventory.PackageResourcesRoot)) { return 'legacy-v2' }
  $packagedRoot = Join-Path $RuntimeInventory.PackageResourcesRoot 'plugins\openai-bundled\plugins\chrome'
  $installer = Join-Path $packagedRoot 'scripts\installManifest.mjs'
  if (-not (Test-Path -LiteralPath $installer -PathType Leaf)) { return 'legacy-v2' }
  $hostHashes = @{
    '26.1123.92249' = 'E56779986FB4284D878E5FA4516B74121D7D6CDB66C03A8E7C856A074217A535'
    '26.1123.101703' = '8A156C07C5A5DEF4C73A522A6C47603EB106B1787E16C01573C8389A62CB7AB2'
    '26.1201.41126' = '2C0A183255759A2C72E3776578B2708D995CF799A0B33958B0FAEAADA844933D'
    '26.1209.21633' = '2F44B758F486FBC748A7C01295C0BF1E9CA3758C87AEEB072249ACFA8964C83F'
    '26.1209.22210' = '685B731B7B18691FD088B1518DF228EE5B73F587D7046C7E0CD24A823E20AD1F'
    '26.1209.41427' = 'C21F5E2D6F1DF81FAEBF6B226BCCAFC069F2928A32E4321E84130496DC902003'
    '26.1212.21740' = 'D4BE687BEADF7D0212DFE77ED8AAAA6229F5812734B767AF56EAAEE361FA944E'
    '26.1212.32238' = '151AF5036DE4F9C229980FBEC985C32F96FA35ADE6DF9E37BBC4AD015315D86C'
    '26.1212.42035' = '5A7C921C411E7B8E4925A5729FAA5243CE0F6FB2B5C20925421A746D9D88FC67'
    '26.1215.40051' = '69B6CCCD2E226907AE52D7B74E0ACE9F1666B53290A7D56A9A904FEE3BAB107E'
    '26.1215.41732' = 'A748990235776929EA51C379D7AEBEEE78D23FFAC559AC6BADE1A6D43CBB7457'
    '26.1215.61830' = 'E2E48407051670D1EFA2AF68A152A2989DE59F34C17A6675D2EA66FA9188C1EC'
    '26.1215.71434' = '9B90567BFD709427E12C280F0E4DBF40638086BF34D285A92806CBCCF76C207E'
    '26.1215.22330' = '207C8DC48A2DF4326C2B1E89C2DDB454397608F75FFE729DC351FC3732EE29DF'
    '26.1218.42203' = 'A8DCE5F663809C97242381345A6955FCC6118B84EE7D5BB58437328ECBAEED69'
    '26.1218.51550' = '87C9758F4C15F6B144795DAD181267DA0D8BBA158EE4918169002C5B452DD0D1'
    '26.1218.102019' = 'E94A0A3D1D85B9DE8ABF4B3B5B2898C1DA5FC853C5885DF507110C7DAA292840'
    '26.1218.151242' = 'B7481FBC995F0BBBC7EB2F574EC385C38A37EF55DCA90D2C67DFBC85ECE3DF3E'
  }
  $installerHashes = @{
    '26.1123.92249' = '12BF0600D5EFD75E168FF8E1FDCB435F57813BAAD46BB8AC22C11207A7384988'
    '26.1123.101703' = '12BF0600D5EFD75E168FF8E1FDCB435F57813BAAD46BB8AC22C11207A7384988'
    '26.1201.41126' = 'D0686F4C734B46E52445D95067D4CA2D71FA70155B9DDFC83F78FDCAC7CC06F7'
    '26.1209.21633' = 'C2D49DC2F5691781672056EDB1AA7F56A3E1E96E624235708D0E235894FD55C1'
    '26.1209.22210' = 'C2D49DC2F5691781672056EDB1AA7F56A3E1E96E624235708D0E235894FD55C1'
    '26.1209.41427' = 'C2D49DC2F5691781672056EDB1AA7F56A3E1E96E624235708D0E235894FD55C1'
    '26.1212.21740' = 'CD13339618720179E32844221EF47C72B51C863267512089CFE926E0EF1DD3CF'
    '26.1212.32238' = 'CD13339618720179E32844221EF47C72B51C863267512089CFE926E0EF1DD3CF'
    '26.1212.42035' = 'CD13339618720179E32844221EF47C72B51C863267512089CFE926E0EF1DD3CF'
    '26.1215.40051' = 'CD13339618720179E32844221EF47C72B51C863267512089CFE926E0EF1DD3CF'
    '26.1215.41732' = 'CD13339618720179E32844221EF47C72B51C863267512089CFE926E0EF1DD3CF'
    '26.1215.61830' = 'CD13339618720179E32844221EF47C72B51C863267512089CFE926E0EF1DD3CF'
    '26.1215.71434' = 'CD13339618720179E32844221EF47C72B51C863267512089CFE926E0EF1DD3CF'
    '26.1215.22330' = 'CD13339618720179E32844221EF47C72B51C863267512089CFE926E0EF1DD3CF'
    '26.1218.42203' = 'CD13339618720179E32844221EF47C72B51C863267512089CFE926E0EF1DD3CF'
    '26.1218.51550' = 'CD13339618720179E32844221EF47C72B51C863267512089CFE926E0EF1DD3CF'
    '26.1218.102019' = 'CD13339618720179E32844221EF47C72B51C863267512089CFE926E0EF1DD3CF'
    '26.1218.151242' = 'CD13339618720179E32844221EF47C72B51C863267512089CFE926E0EF1DD3CF'
  }
  $version = Get-PluginVersion $packagedRoot
  if (-not $hostHashes.ContainsKey($version) -or
      (Get-FileHash -LiteralPath $installer -Algorithm SHA256).Hash -ine $installerHashes[$version]) {
    return 'legacy-v2'
  }
  # This shipped installer/lifecycle registers only the native manifest. The
  # live Desktop broker supplies browser access; no sidecar config or v2 file.
  $hostRelative = 'extension-host\windows\x64\extension-host.exe'
  $packagedHost = Join-Path $packagedRoot $hostRelative
  if (-not (Test-Path -LiteralPath $packagedHost -PathType Leaf) -or
      (Get-FileHash -LiteralPath $packagedHost -Algorithm SHA256).Hash -ine $hostHashes[$version]) {
    throw 'Pinned manifest-only Chrome host differs from the supported package.'
  }
  $requiredFiles = @('scripts\installManifest.mjs', $hostRelative, 'scripts\browser-client.mjs', 'scripts\extension-ids.json')
  # This exact release supplies the service through the CUA runtime.
  foreach ($root in @($packagedRoot, $ChromeCacheRoot)) {
    if (Test-Path -LiteralPath (Join-Path $root 'scripts\browser-service.mjs')) {
      throw 'Unexpected plugin-local browser service in pinned runtime-service Chrome layout.'
    }
  }
  foreach ($relative in $requiredFiles) {
    if (-not (Test-FilesMatchByContent (Join-Path $ChromeCacheRoot $relative) (Join-Path $packagedRoot $relative))) {
      throw "Manifest-only Chrome cache differs from its package: $relative"
    }
  }
  if ((Get-PluginVersion $ChromeCacheRoot) -cne $version) {
    throw 'Manifest-only Chrome cache version differs from its package.'
  }
  return 'manifest-only'
}

function Invoke-ChromeOfficialManifestInstall {
  param(
    [string]$ChromeCacheRoot,
    [object]$RuntimeInventory
  )

  $installManifestPath = Join-Path $ChromeCacheRoot 'scripts\installManifest.mjs'
  if (-not (Test-Path -LiteralPath $installManifestPath -PathType Leaf)) {
    throw "missing official Chrome manifest installer: $installManifestPath"
  }
  $driver = @'
import { pathToFileURL } from "node:url";
const installer = await import(pathToFileURL(process.argv[2]).href);
const appServerRuntimePaths = {
  codexCliPath: process.argv[3],
  nodePath: process.argv[4],
  nodeReplPath: process.argv[5],
  proxyHost: "127.0.0.1",
  proxyPort: 0,
};
await installer.install({ appServerRuntimePaths });
'@
  $driverPath = Join-Path $env:TEMP ('codex-chrome-install-manifest-' + [guid]::NewGuid().ToString('N') + '.mjs')
  try {
    Write-Utf8NoBom $driverPath $driver
    $output = @(& $RuntimeInventory.NodePath $driverPath $installManifestPath $RuntimeInventory.CodexCliPath $RuntimeInventory.NodePath $RuntimeInventory.NodeReplPath 2>&1)
    if ($LASTEXITCODE -ne 0) {
      throw "official Chrome manifest installer failed: $($output -join [Environment]::NewLine)"
    }
    Write-Log "official Chrome native-host installer completed: codex=$($RuntimeInventory.CodexCliPath) node=$($RuntimeInventory.NodePath)"
  } finally {
    Remove-Item -LiteralPath $driverPath -Force -ErrorAction SilentlyContinue
  }
}

function Get-ChromeNativeHostV2StatePaths {
  param([string]$CodexHomeResolved)

  $localAppData = $env:LOCALAPPDATA
  if ([string]::IsNullOrWhiteSpace($localAppData)) {
    $localAppData = Join-Path $env:USERPROFILE 'AppData\Local'
  }
  $candidates = @(
    (Join-Path $localAppData 'OpenAI\Codex\chrome-native-hosts-v2.json'),
    (Join-Path $CodexHomeResolved 'chrome-native-hosts-v2.json')
  )
  $seen = @{}
  $paths = @()
  foreach ($candidate in $candidates) {
    $fullPath = [System.IO.Path]::GetFullPath($candidate)
    $key = $fullPath.ToLowerInvariant()
    if (-not $seen.ContainsKey($key)) {
      $seen[$key] = $true
      $paths += $fullPath
    }
  }
  return $paths
}

function Get-ChromeNativeHostV2Identity {
  param(
    [string]$Prefix,
    [string[]]$Values
  )

  $payload = (($Values | ForEach-Object { [string]$_ }) -join ([char]0)) + [char]0
  $bytes = [System.Text.Encoding]::UTF8.GetBytes($payload)
  $sha256 = [System.Security.Cryptography.SHA256]::Create()
  try {
    $hash = ([System.BitConverter]::ToString($sha256.ComputeHash($bytes))).Replace('-', '').ToLowerInvariant()
  } finally {
    $sha256.Dispose()
  }
  return $Prefix + $hash.Substring(0, 32)
}

function Get-ChromeNativeHostV2ExpectedResource {
  param(
    [string]$ChromeCacheRoot,
    [pscustomobject]$RuntimeInventory,
    [string]$CodexHomeResolved,
    [string]$CodexCliPathOverride,
    [string]$ChromeResourceRootOverride
  )

  $settings = Get-ChromeNativeMessagingSettings $ChromeCacheRoot
  if (-not (Test-Path -LiteralPath $settings.ManifestPath -PathType Leaf)) {
    throw "Chrome native messaging manifest is missing before v2 registration: $($settings.ManifestPath)"
  }
  try {
    $manifest = Get-Content -Raw -Encoding UTF8 -LiteralPath $settings.ManifestPath | ConvertFrom-Json
  } catch {
    throw "failed to parse Chrome native messaging manifest before v2 registration $($settings.ManifestPath): $($_.Exception.Message)"
  }
  $extensionHostPath = [string]$manifest.path
  $hostConfigPath = Join-Path (Split-Path -Parent $extensionHostPath) 'extension-host-config.json'
  if (-not (Test-Path -LiteralPath $hostConfigPath -PathType Leaf)) {
    throw "Chrome app-server host config is missing before v2 registration: $hostConfigPath"
  }
  try {
    $hostConfig = Get-Content -Raw -Encoding UTF8 -LiteralPath $hostConfigPath | ConvertFrom-Json
  } catch {
    throw "failed to parse Chrome app-server host config before v2 registration ${hostConfigPath}: $($_.Exception.Message)"
  }

  $pluginVersion = Get-PluginVersion $ChromeCacheRoot
  if ($pluginVersion -cnotmatch '^\d+\.\d+\.\d+(?:-[A-Za-z0-9.-]+)?$') {
    throw "Chrome plugin version is not valid for the v2 native-host manifest: $pluginVersion"
  }
  $nodeModuleRoot = Join-Path (Split-Path -Parent $RuntimeInventory.NodePath) 'node_modules'
  $browserClientPath = [string]$hostConfig.browserClientPath
  $browserServicePath = Join-Path (Split-Path -Parent $browserClientPath) 'browser-service.mjs'
  if (-not [string]::IsNullOrWhiteSpace($ChromeResourceRootOverride)) {
    $aliasPaths = @(
      (Join-Path $ChromeResourceRootOverride 'extension-host\windows\x64\extension-host.exe'),
      (Join-Path $ChromeResourceRootOverride 'scripts\browser-client.mjs'),
      (Join-Path $ChromeResourceRootOverride 'scripts\browser-service.mjs')
    )
    $currentPaths = @($extensionHostPath, $browserClientPath, $browserServicePath)
    for ($index = 0; $index -lt $aliasPaths.Count; $index++) {
      if (-not (Test-PathMatchesAnyCurrentFile $aliasPaths[$index] @($currentPaths[$index]))) {
        throw 'Chrome v2 resource alias does not resolve to the current native-host files.'
      }
    }
    $extensionHostPath = $aliasPaths[0]
    $browserClientPath = $aliasPaths[1]
    $browserServicePath = $aliasPaths[2]
  }
  $appServerCliPath = $RuntimeInventory.CodexCliPath
  if (-not [string]::IsNullOrWhiteSpace($CodexCliPathOverride)) {
    $appServerCliPath = $CodexCliPathOverride
  }
  $requiredFiles = @(
    $extensionHostPath,
    $browserClientPath,
    $browserServicePath,
    $appServerCliPath,
    $RuntimeInventory.NodePath,
    $RuntimeInventory.NodeReplPath
  )
  foreach ($requiredPath in $requiredFiles) {
    if (-not (Test-Path -LiteralPath $requiredPath -PathType Leaf)) {
      throw "Chrome v2 native-host resource has a missing required file: $requiredPath"
    }
  }
  foreach ($requiredDirectory in @($RuntimeInventory.PackageResourcesRoot, $nodeModuleRoot)) {
    if (-not (Test-Path -LiteralPath $requiredDirectory -PathType Container)) {
      throw "Chrome v2 native-host resource has a missing required directory: $requiredDirectory"
    }
  }

  $paths = [ordered]@{
    browserClientPath = $browserClientPath
    browserServicePath = $browserServicePath
    codexCliPath = $appServerCliPath
    codexHome = $CodexHomeResolved
    extensionHostPath = $extensionHostPath
    nodePath = $RuntimeInventory.NodePath
    nodeModuleDirs = @($nodeModuleRoot)
    nodeReplPath = $RuntimeInventory.NodeReplPath
    resourcesPath = $RuntimeInventory.PackageResourcesRoot
  }
  $channel = 'prod'
  $entryIdentityValues = @($settings.HostName) + @($settings.ExtensionIds) + @(
    $channel,
    $pluginVersion,
    $paths.extensionHostPath,
    $paths.codexCliPath,
    $paths.codexHome,
    $paths.resourcesPath
  )
  $entryId = Get-ChromeNativeHostV2Identity -Prefix 'codex-runtime-' -Values $entryIdentityValues
  $installId = Get-ChromeNativeHostV2Identity 'codex-install-' @(
    $settings.HostName,
    $paths.resourcesPath,
    $paths.codexHome
  )
  $now = [DateTime]::UtcNow.ToString('yyyy-MM-ddTHH:mm:ss.fffZ', [Globalization.CultureInfo]::InvariantCulture)
  $startedAt = (Get-Process -Id $PID).StartTime.ToUniversalTime().ToString('yyyy-MM-ddTHH:mm:ss.fffZ', [Globalization.CultureInfo]::InvariantCulture)

  return [pscustomobject][ordered]@{
    schemaVersion = 2
    appServerProtocolVersion = 2
    appVersion = $pluginVersion
    channel = $channel
    cliVersion = $pluginVersion
    entryId = $entryId
    extensionBuildChannels = @($channel)
    extensionIds = @($settings.ExtensionIds)
    installId = $installId
    nativeHostNames = @($settings.HostName)
    nativeHostProtocolVersion = 2
    nativeHostVersion = $pluginVersion
    paths = [pscustomobject]$paths
    presence = [pscustomobject][ordered]@{
      lastSeenAt = $now
      pid = $PID
      startedAt = $startedAt
    }
    proxyHost = '127.0.0.1'
    proxyPort = 0
    updatedAt = $now
  }
}

function Get-ChromeNativeHostV2AcceptableResources {
  param(
    [string]$ChromeCacheRoot,
    [pscustomobject]$RuntimeInventory,
    [string]$CodexHomeResolved
  )

  $resources = @(Get-ChromeNativeHostV2ExpectedResource $ChromeCacheRoot $RuntimeInventory $CodexHomeResolved)
  $cliPaths = @($RuntimeInventory.CodexCliPath)
  foreach ($desktopManagedPath in @($RuntimeInventory.DesktopManagedCodexCliPaths)) {
    if ([string]::IsNullOrWhiteSpace($desktopManagedPath)) {
      continue
    }
    if (Test-PathMatchesAnyCurrentFile $desktopManagedPath @($resources[0].paths.codexCliPath)) {
      continue
    }
    $cliPaths += $desktopManagedPath
    $resources += (Get-ChromeNativeHostV2ExpectedResource `
      $ChromeCacheRoot $RuntimeInventory $CodexHomeResolved -CodexCliPathOverride $desktopManagedPath)
  }
  # Desktop hashes lexical latest/cache aliases, even when they resolve to the
  # same files. Generate their exact identities only after physical-file checks.
  foreach ($root in @(Get-CurrentChromeManifestRoots $ChromeCacheRoot)) {
    $paths = @(
      (Join-Path $root 'extension-host\windows\x64\extension-host.exe'),
      (Join-Path $root 'scripts\browser-client.mjs'),
      (Join-Path $root 'scripts\browser-service.mjs')
    )
    $currentPaths = @($resources[0].paths.extensionHostPath, $resources[0].paths.browserClientPath,
      $resources[0].paths.browserServicePath)
    $sameFiles = $true
    for ($index = 0; $index -lt $paths.Count; $index++) {
      if (-not (Test-PathMatchesAnyCurrentFile $paths[$index] @($currentPaths[$index]))) { $sameFiles = $false; break }
    }
    if (-not $sameFiles) { continue }
    foreach ($cliPath in $cliPaths) {
      $candidate = Get-ChromeNativeHostV2ExpectedResource $ChromeCacheRoot $RuntimeInventory $CodexHomeResolved `
        -CodexCliPathOverride $cliPath -ChromeResourceRootOverride $root
      if (@($resources | Where-Object { Test-ChromeNativeHostV2EntryCoreEqual $_ $candidate }).Count -eq 0) {
        $resources += $candidate
      }
    }
  }
  return @($resources)
}

function Test-ChromeNativeHostV2JsonObject {
  param([object]$Value)

  return $null -ne $Value -and (
    $Value -is [pscustomobject] -or
    $Value -is [System.Collections.IDictionary]
  )
}

function Test-ChromeNativeHostV2JsonInteger {
  param(
    [object]$Value,
    [decimal]$Minimum,
    [decimal]$Maximum
  )

  if ($null -eq $Value) {
    return $false
  }
  $numericTypeCodes = @(
    [System.TypeCode]::Byte,
    [System.TypeCode]::SByte,
    [System.TypeCode]::Int16,
    [System.TypeCode]::UInt16,
    [System.TypeCode]::Int32,
    [System.TypeCode]::UInt32,
    [System.TypeCode]::Int64,
    [System.TypeCode]::UInt64,
    [System.TypeCode]::Single,
    [System.TypeCode]::Double,
    [System.TypeCode]::Decimal
  )
  if ($numericTypeCodes -notcontains [System.Type]::GetTypeCode($Value.GetType())) {
    return $false
  }
  try {
    $number = [decimal]$Value
  } catch {
    return $false
  }
  return [decimal]::Truncate($number) -eq $number -and $number -ge $Minimum -and $number -le $Maximum
}

function Test-ChromeNativeHostV2JsonString {
  param([object]$Value)

  return $Value -is [string] -and -not [string]::IsNullOrWhiteSpace([string]$Value)
}

function Test-ChromeNativeHostV2TimestampValue {
  param([object]$Value)

  if ($Value -is [datetime] -or $Value -is [datetimeoffset]) {
    return $true
  }
  return Test-ChromeNativeHostV2JsonString $Value
}

function Test-ChromeNativeHostV2JsonStringArray {
  param([object]$Value)

  if (-not ($Value -is [System.Array])) {
    return $false
  }
  foreach ($item in $Value) {
    if (-not (Test-ChromeNativeHostV2JsonString $item)) {
      return $false
    }
  }
  return $true
}

function Test-ChromeNativeHostV2DocumentSchema {
  param([object]$Document)

  if (-not (Test-ChromeNativeHostV2JsonObject $Document)) {
    return $false
  }
  $schemaVersionProperty = $Document.PSObject.Properties['schemaVersion']
  $entriesProperty = $Document.PSObject.Properties['entries']
  return $null -ne $schemaVersionProperty -and
    (Test-ChromeNativeHostV2JsonInteger $schemaVersionProperty.Value 2 2) -and
    $null -ne $entriesProperty -and
    $entriesProperty.Value -is [System.Array]
}

function Test-ChromeNativeHostV2EntrySchema {
  param([object]$Entry)

  if (-not (Test-ChromeNativeHostV2JsonObject $Entry)) {
    return $false
  }

  foreach ($specification in @(
    @('schemaVersion', 2, 2),
    @('appServerProtocolVersion', 2, 2),
    @('nativeHostProtocolVersion', 2, 2),
    @('proxyPort', 0, 65535)
  )) {
    $property = $Entry.PSObject.Properties[[string]$specification[0]]
    if ($null -eq $property -or -not (Test-ChromeNativeHostV2JsonInteger $property.Value $specification[1] $specification[2])) {
      return $false
    }
  }

  foreach ($propertyName in @(
    'appVersion',
    'channel',
    'cliVersion',
    'entryId',
    'installId',
    'nativeHostVersion',
    'proxyHost'
  )) {
    $property = $Entry.PSObject.Properties[$propertyName]
    if ($null -eq $property -or -not (Test-ChromeNativeHostV2JsonString $property.Value)) {
      return $false
    }
  }
  $updatedAtProperty = $Entry.PSObject.Properties['updatedAt']
  if ($null -eq $updatedAtProperty -or -not (Test-ChromeNativeHostV2TimestampValue $updatedAtProperty.Value)) {
    return $false
  }
  foreach ($propertyName in @('appVersion', 'cliVersion', 'nativeHostVersion')) {
    if ([string]$Entry.$propertyName -cnotmatch '^\d+\.\d+\.\d+(?:-[A-Za-z0-9.-]+)?$') {
      return $false
    }
  }

  foreach ($propertyName in @('extensionBuildChannels', 'extensionIds', 'nativeHostNames')) {
    $property = $Entry.PSObject.Properties[$propertyName]
    if ($null -eq $property -or -not (Test-ChromeNativeHostV2JsonStringArray $property.Value)) {
      return $false
    }
  }

  $pathsProperty = $Entry.PSObject.Properties['paths']
  if ($null -eq $pathsProperty -or -not (Test-ChromeNativeHostV2JsonObject $pathsProperty.Value)) {
    return $false
  }
  $paths = $pathsProperty.Value
  foreach ($propertyName in @('codexCliPath', 'codexHome', 'extensionHostPath', 'nodePath', 'resourcesPath')) {
    $property = $paths.PSObject.Properties[$propertyName]
    if ($null -eq $property -or -not (Test-ChromeNativeHostV2JsonString $property.Value)) {
      return $false
    }
  }
  foreach ($propertyName in @('browserClientPath', 'browserServicePath', 'nodeReplPath')) {
    $property = $paths.PSObject.Properties[$propertyName]
    if ($null -ne $property -and -not (Test-ChromeNativeHostV2JsonString $property.Value)) {
      return $false
    }
  }
  $nodeModuleDirsProperty = $paths.PSObject.Properties['nodeModuleDirs']
  if ($null -ne $nodeModuleDirsProperty -and -not (Test-ChromeNativeHostV2JsonStringArray $nodeModuleDirsProperty.Value)) {
    return $false
  }

  $presenceProperty = $Entry.PSObject.Properties['presence']
  if ($null -ne $presenceProperty) {
    $presence = $presenceProperty.Value
    if (-not (Test-ChromeNativeHostV2JsonObject $presence)) {
      return $false
    }
    foreach ($propertyName in @('lastSeenAt', 'startedAt')) {
      $property = $presence.PSObject.Properties[$propertyName]
      if ($null -eq $property -or -not (Test-ChromeNativeHostV2TimestampValue $property.Value)) {
        return $false
      }
    }
    $pidProperty = $presence.PSObject.Properties['pid']
    if ($null -eq $pidProperty -or -not (Test-ChromeNativeHostV2JsonInteger $pidProperty.Value 1 ([long]::MaxValue))) {
      return $false
    }
  }
  return $true
}

function Test-ChromeNativeHostV2EntryCoreEqual {
  param(
    [object]$Actual,
    [object]$Expected
  )

  if (-not (Test-ChromeNativeHostV2EntrySchema $Actual) -or -not (Test-ChromeNativeHostV2EntrySchema $Expected)) {
    return $false
  }
  foreach ($propertyName in @('schemaVersion', 'appServerProtocolVersion', 'nativeHostProtocolVersion', 'proxyPort')) {
    if ([decimal]$Actual.$propertyName -ne [decimal]$Expected.$propertyName) {
      return $false
    }
  }
  foreach ($propertyName in @(
    'appVersion',
    'channel',
    'cliVersion',
    'entryId',
    'installId',
    'nativeHostVersion',
    'proxyHost'
  )) {
    if ([string]$Actual.$propertyName -cne [string]$Expected.$propertyName) {
      return $false
    }
  }
  foreach ($propertyName in @('extensionBuildChannels', 'extensionIds', 'nativeHostNames')) {
    if (-not (Test-OrdinalStringArrayEqual -Actual @($Actual.$propertyName) -Expected @($Expected.$propertyName))) {
      return $false
    }
  }
  foreach ($propertyName in @(
    'browserClientPath',
    'browserServicePath',
    'codexCliPath',
    'codexHome',
    'extensionHostPath',
    'nodePath',
    'nodeReplPath',
    'resourcesPath'
  )) {
    if ([string]$Actual.paths.$propertyName -cne [string]$Expected.paths.$propertyName) {
      return $false
    }
  }
  return Test-OrdinalStringArrayEqual -Actual @($Actual.paths.nodeModuleDirs) -Expected @($Expected.paths.nodeModuleDirs)
}

function Test-ChromeNativeHostV2EntryReplacedBy {
  param(
    [object]$Actual,
    [object]$Expected
  )

  $entryIdProperty = if (Test-ChromeNativeHostV2JsonObject $Actual) { $Actual.PSObject.Properties['entryId'] } else { $null }
  if ($null -ne $entryIdProperty -and $entryIdProperty.Value -is [string] -and
      [string]$entryIdProperty.Value -ceq [string]$Expected.entryId) {
    return $true
  }
  if (-not (Test-ChromeNativeHostV2EntrySchema $Actual)) {
    return $false
  }
  if ([string]$Actual.installId -cne [string]$Expected.installId -or [string]$Actual.channel -cne [string]$Expected.channel) {
    return $false
  }
  $extensionOverlap = @($Actual.extensionIds | Where-Object { @($Expected.extensionIds) -ccontains [string]$_ }).Count -gt 0
  $hostOverlap = @($Actual.nativeHostNames | Where-Object { @($Expected.nativeHostNames) -ccontains [string]$_ }).Count -gt 0
  return $extensionOverlap -and $hostOverlap
}

function Write-ChromeNativeHostV2State {
  param(
    [string]$StatePath,
    [pscustomobject]$ExpectedResource,
    [pscustomobject[]]$AcceptableResources
  )

  $acceptable = @($AcceptableResources | Where-Object { $null -ne $_ })
  if ($acceptable.Count -eq 0) {
    $acceptable = @($ExpectedResource)
  }
  $raw = $null
  $entries = @()
  if (Test-Path -LiteralPath $StatePath -PathType Leaf) {
    $raw = [System.IO.File]::ReadAllText($StatePath, [System.Text.UTF8Encoding]::new($false))
    try {
      $document = $raw | ConvertFrom-Json
      if (Test-ChromeNativeHostV2DocumentSchema $document) {
        $entries = @($document.entries)
      } else {
        Write-Log "warning: replacing invalid Chrome native-host v2 state: $StatePath"
      }
    } catch {
      Write-Log "warning: replacing invalid Chrome native-host v2 state: $StatePath"
    }
  }

  $existingCurrent = @($entries | Where-Object {
    $entry = $_
    @($acceptable | Where-Object { Test-ChromeNativeHostV2EntryCoreEqual $entry $_ }).Count -gt 0
  } | Select-Object -First 1)
  $resource = if ($existingCurrent.Count -gt 0) { $existingCurrent[0] } else { $ExpectedResource }
  $nextEntries = @($entries | Where-Object {
    -not (Test-ChromeNativeHostV2EntryReplacedBy $_ $ExpectedResource)
  }) + @($resource)
  $nextEntries = @($nextEntries | Sort-Object {
    $hostName = [string]@($_.nativeHostNames)[0]
    "$hostName`:$($_.channel)`:$($_.entryId)"
  })
  $entriesChanged = $entries.Count -ne $nextEntries.Count
  if (-not $entriesChanged) {
    for ($index = 0; $index -lt $entries.Count; $index++) {
      if (-not [object]::ReferenceEquals($entries[$index], $nextEntries[$index])) {
        $entriesChanged = $true
        break
      }
    }
  }
  if (-not $entriesChanged) {
    return $false
  }
  $nextDocument = [ordered]@{
    schemaVersion = 2
    entries = $nextEntries
  }
  $nextRaw = (($nextDocument | ConvertTo-Json -Depth 30) + "`n")
  if ($null -ne $raw -and $raw -ceq $nextRaw) {
    return $false
  }

  $parent = Split-Path -Parent $StatePath
  New-Item -ItemType Directory -Force -Path $parent | Out-Null
  if ($null -ne $raw) {
    $backupPath = "$StatePath.$(Get-Date -Format 'yyyyMMdd-HHmmss-fff').bak"
    Copy-Item -LiteralPath $StatePath -Destination $backupPath -Force
    Write-Log "Chrome native-host v2 state backup: $backupPath"
  }
  $temporaryPath = "$StatePath.tmp-$([guid]::NewGuid().ToString('N'))"
  $replaceBackupPath = "$StatePath.replace-$([guid]::NewGuid().ToString('N')).bak"
  try {
    Write-Utf8NoBom $temporaryPath $nextRaw
    if (Test-Path -LiteralPath $StatePath -PathType Leaf) {
      [System.IO.File]::Replace($temporaryPath, $StatePath, $replaceBackupPath)
    } else {
      [System.IO.File]::Move($temporaryPath, $StatePath)
    }
  } finally {
    Remove-Item -LiteralPath $temporaryPath -Force -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath $replaceBackupPath -Force -ErrorAction SilentlyContinue
  }
  Write-Log "updated Chrome native-host v2 state: $StatePath entry=$($resource.entryId)"
  return $true
}

function Update-ChromeNativeHostV2State {
  param(
    [string]$ChromeCacheRoot,
    [pscustomobject]$RuntimeInventory,
    [string]$CodexHomeResolved = (Resolve-OrCreateDirectory $CodexHome)
  )

  if ((Get-ChromeNativeHostLayout $ChromeCacheRoot $RuntimeInventory) -eq 'manifest-only') {
    Write-Log 'Chrome manifest-only layout: preserving native Desktop broker; no legacy v2 registration required'
    return
  }
  $acceptable = @(Get-ChromeNativeHostV2AcceptableResources $ChromeCacheRoot $RuntimeInventory $CodexHomeResolved)
  $expected = $acceptable[0]
  foreach ($statePath in @(Get-ChromeNativeHostV2StatePaths $CodexHomeResolved)) {
    Write-ChromeNativeHostV2State $statePath $expected -AcceptableResources $acceptable | Out-Null
  }
}

function Test-ChromeNativeHostV2State {
  param(
    [string]$ChromeCacheRoot,
    [pscustomobject]$RuntimeInventory,
    [string]$CodexHomeResolved = (Resolve-ExistingDirectory $CodexHome)
  )

  if ((Get-ChromeNativeHostLayout $ChromeCacheRoot $RuntimeInventory) -eq 'manifest-only') {
    Write-Log 'Chrome native-host state verification: pinned manifest-only layout; live broker acceptance is separate'
    return
  }
  $acceptable = @(Get-ChromeNativeHostV2AcceptableResources $ChromeCacheRoot $RuntimeInventory $CodexHomeResolved)
  $expected = $acceptable[0]
  $verifiedPaths = @()
  $matchedEntryIds = @()
  foreach ($statePath in @(Get-ChromeNativeHostV2StatePaths $CodexHomeResolved)) {
    if (-not (Test-Path -LiteralPath $statePath -PathType Leaf)) {
      throw "Chrome native-host v2 state is missing: $statePath"
    }
    try {
      $document = Get-Content -Raw -Encoding UTF8 -LiteralPath $statePath | ConvertFrom-Json
    } catch {
      throw "failed to parse Chrome native-host v2 state ${statePath}: $($_.Exception.Message)"
    }
    if (-not (Test-ChromeNativeHostV2DocumentSchema $document)) {
      throw "Chrome native-host v2 state has an invalid schemaVersion or entries array: $statePath"
    }
    $matching = @($document.entries | Where-Object {
      $entry = $_
      @($acceptable | Where-Object { Test-ChromeNativeHostV2EntryCoreEqual $entry $_ }).Count -gt 0
    } | Select-Object -First 1)
    if ($matching.Count -eq 0) {
      throw "Chrome native-host v2 state has no current app-server entry: $statePath expected=$($expected.entryId)"
    }
    $verifiedPaths += $statePath
    $matchedEntryIds += [string]$matching[0].entryId
  }
  $matchedSummary = @($matchedEntryIds | Sort-Object -Unique) -join ','
  Write-Log "Chrome native-host v2 state verification ok: entry=$matchedSummary files=$($verifiedPaths.Count)"
}

function Test-OrdinalStringArrayEqual {
  param(
    [object[]]$Actual,
    [object[]]$Expected
  )

  $actualStrings = @($Actual | ForEach-Object { [string]$_ })
  $expectedStrings = @($Expected | ForEach-Object { [string]$_ })
  if ($actualStrings.Count -ne $expectedStrings.Count) {
    return $false
  }
  for ($index = 0; $index -lt $expectedStrings.Count; $index++) {
    if (-not [string]::Equals($actualStrings[$index], $expectedStrings[$index], [System.StringComparison]::Ordinal)) {
      return $false
    }
  }
  return $true
}

function Convert-ChromeRegistryKeyToProviderPath {
  param([string]$RegistryKey)

  if ($RegistryKey.StartsWith('HKCU\', [System.StringComparison]::OrdinalIgnoreCase)) {
    return 'Registry::HKEY_CURRENT_USER\' + $RegistryKey.Substring(5)
  }
  throw "unsupported Chrome native messaging registry key: $RegistryKey"
}

function Get-ChromeNativeMessagingRegistryManifestPath {
  param([string]$RegistryKey)

  $providerPath = Convert-ChromeRegistryKeyToProviderPath $RegistryKey
  if (-not (Test-Path -LiteralPath $providerPath)) {
    return $null
  }
  $key = Get-Item -LiteralPath $providerPath
  return [string]$key.GetValue('', $null, [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames)
}

function Get-AppExecutionAliasData {
  param([string]$Path)
  if (-not ('CodexAppExecutionAlias' -as [type])) {
    Add-Type -TypeDefinition @'
using System;
using System.ComponentModel;
using System.Runtime.InteropServices;
using Microsoft.Win32.SafeHandles;

public static class CodexAppExecutionAlias {
  [DllImport("kernel32.dll", EntryPoint="CreateFileW", CharSet=CharSet.Unicode, SetLastError=true)]
  static extern SafeFileHandle Open(string path, uint access, uint share, IntPtr security,
    uint disposition, uint flags, IntPtr template);

  [DllImport("kernel32.dll", SetLastError=true)]
  static extern bool DeviceIoControl(SafeFileHandle file, uint code, IntPtr input, uint inputLength,
    byte[] output, uint outputLength, out uint returned, IntPtr overlapped);

  public static string[] Read(string path) {
    using (var file = Open(path, 0, 7, IntPtr.Zero, 3, 0x02200000, IntPtr.Zero)) {
      if (file.IsInvalid) throw new Win32Exception(Marshal.GetLastWin32Error());
      byte[] buffer = new byte[16384];
      uint returned;
      if (!DeviceIoControl(file, 0x900A8, IntPtr.Zero, 0, buffer, (uint)buffer.Length, out returned, IntPtr.Zero))
        throw new Win32Exception(Marshal.GetLastWin32Error());
      int size = BitConverter.ToUInt16(buffer, 4);
      if (returned != 8 + size || size < 12 || (size & 1) != 0 ||
          BitConverter.ToUInt32(buffer, 0) != 0x8000001B || BitConverter.ToUInt32(buffer, 8) != 3)
        throw new InvalidOperationException("Not a supported Windows App Execution Alias.");
      string[] fields = new System.Text.UnicodeEncoding(false, false, true)
        .GetString(buffer, 12, size - 4).Split('\0');
      if (fields.Length != 5 || fields[4].Length != 0)
        throw new InvalidOperationException("Malformed App Execution Alias descriptor.");
      return fields;
    }
  }
}
'@
  }
  return ,([CodexAppExecutionAlias]::Read($Path))
}

function Test-PackageChromeHostAlias {
  param([string]$HostPath, [object]$RuntimeInventory)
  $package = $RuntimeInventory.Package
  $family = [string]$package.PackageFamilyName
  $alias = 'codex-chrome-native-host.exe'
  $aliasRoot = Join-Path $env:LOCALAPPDATA 'Microsoft\WindowsApps'
  if (-not $family -or $HostPath -ine (Join-Path (Join-Path $aliasRoot $family) $alias)) {
    throw 'Chrome manifest does not use the current package family App Execution Alias.'
  }
  $manifest = Get-AppxPackageManifest -Package $package -ErrorAction Stop
  $extensions = @($manifest.SelectNodes("//*[local-name()='Extension' and @Category='windows.appExecutionAlias'][.//*[local-name()='ExecutionAlias' and @Alias='$alias']]"))
  $relativeHost = 'app\resources\plugins\openai-bundled\plugins\chrome\extension-host\windows\x64\extension-host.exe'
  if ($extensions.Count -ne 1 -or $extensions[0].Executable -ine $relativeHost -or
      $extensions[0].EntryPoint -cne 'Windows.FullTrustApplication') {
    throw 'Registered package does not declare the expected Chrome host executable and alias.'
  }
  $application = $extensions[0].SelectSingleNode("ancestor::*[local-name()='Application'][1]")
  if (-not $application -or -not $application.Id) { throw 'Chrome App Execution Alias has no application identity.' }
  $data = Get-AppExecutionAliasData $HostPath
  $expectedHostPath = Join-Path $package.InstallLocation $relativeHost
  if ($data[0] -ine $family -or $data[1] -ine "$family!$($application.Id)" -or
      $data[2] -ine $expectedHostPath -or -not (Test-Path -LiteralPath $expectedHostPath -PathType Leaf)) {
    throw 'Chrome App Execution Alias does not resolve to the host in the current registered package.'
  }
}

function Test-ChromeNativeMessagingManifest {
  param([string]$ChromeCacheRoot, [object]$RuntimeInventory)

  $settings = Get-ChromeNativeMessagingSettings $ChromeCacheRoot
  if (-not (Test-Path -LiteralPath $settings.HostExecutable -PathType Leaf)) {
    throw "missing Chrome extension host executable: $($settings.HostExecutable)"
  }
  if (-not (Test-Path -LiteralPath $settings.ManifestPath -PathType Leaf)) {
    throw "missing Chrome native messaging manifest: $($settings.ManifestPath)"
  }

  try {
    $manifest = Get-Content -Raw -Encoding UTF8 -LiteralPath $settings.ManifestPath | ConvertFrom-Json
  } catch {
    throw "failed to parse Chrome native messaging manifest $($settings.ManifestPath): $($_.Exception.Message)"
  }
  if ([string]$manifest.name -cne $settings.HostName -or [string]$manifest.type -cne 'stdio') {
    throw "Chrome native messaging manifest identity or type is stale: $($settings.ManifestPath)"
  }
  if ($RuntimeInventory.Layout -eq 'package-backed') {
    if ((Get-ChromeNativeHostLayout $ChromeCacheRoot $RuntimeInventory) -cne 'manifest-only') {
      throw 'The package-backed Chrome host does not match a supported manifest-only profile.'
    }
    Test-PackageChromeHostAlias ([string]$manifest.path) $RuntimeInventory
  } else {
    $currentHostPaths = @(Get-CurrentChromeManifestRoots $ChromeCacheRoot | ForEach-Object {
      Join-Path $_ 'extension-host\windows\x64\extension-host.exe'
    })
    if (-not (Test-PathMatchesAnyCurrentFile ([string]$manifest.path) $currentHostPaths)) {
      throw "Chrome native messaging manifest does not point at the current stable cache host: $($settings.ManifestPath)"
    }
  }
  if (-not (Test-OrdinalStringArrayEqual -Actual @($manifest.allowed_origins) -Expected @($settings.AllowedOrigins))) {
    throw "Chrome native messaging manifest allowed_origins do not match $($settings.ExtensionIdsPath): $($settings.ManifestPath)"
  }

  $registeredManifestPath = Get-ChromeNativeMessagingRegistryManifestPath $settings.RegistryKey
  if ([string]::IsNullOrWhiteSpace($registeredManifestPath) -or $registeredManifestPath -ine $settings.ManifestPath) {
    throw "Chrome native messaging registry does not point at the current manifest: $($settings.RegistryKey)"
  }
  Write-Log "Chrome native messaging manifest verification ok: origins=$($settings.AllowedOrigins.Count)"
}

function Test-DesktopChromeNativeHostLifecycle {
  # Desktop reconciles the Chrome native host on every launch, but only for a
  # chrome plugin it already considers installed. When that plugin is missing it
  # takes the opposite branch and removes the manifest, the HKCU key and both
  # v2 state entries, which is exactly what does not survive a Desktop restart.
  if (-not (Test-BundledMarketplacePluginInstalledWithCodexCli 'chrome')) {
    throw 'chrome@openai-bundled is not installed, so Codex Desktop will delete the Chrome native host registration on its next launch'
  }
  Write-Log 'Chrome native-host lifecycle verification ok: chrome@openai-bundled is installed, so Desktop reconciles instead of deleting'
}

function Test-DesktopChromeExtensionVisible {
  param(
    [string]$ChromeCacheRoot,
    [pscustomobject]$RuntimeInventory
  )

  try {
    Test-DesktopBrowserExtensionVisible $ChromeCacheRoot $RuntimeInventory -BrowserFamily chrome
    return
  } catch {
    $chromeFailure = $_.Exception.Message
    if ($chromeFailure -notlike '*Chrome profile root that Codex Desktop scans does not exist*' -and
        $chromeFailure -notlike '*Codex Desktop cannot see the Chrome extension*') { throw }
  }
  # The shipped runtime supports Edge too. An enabled Edge extension is sufficient
  # when Chrome has no usable extension; never map one browser's profile to another.
  try {
    Test-DesktopBrowserExtensionVisible $ChromeCacheRoot $RuntimeInventory -BrowserFamily edge
  } catch {
    throw "$chromeFailure; Edge verification also failed: $($_.Exception.Message)"
  }
}

function Test-DesktopBrowserExtensionVisible {
  param(
    [string]$ChromeCacheRoot,
    [pscustomobject]$RuntimeInventory,
    [ValidateSet('chrome', 'edge')][string]$BrowserFamily
  )

  $browserLabel = if ($BrowserFamily -eq 'edge') { 'Edge' } else { 'Chrome' }
  $checkScript = Join-Path $ChromeCacheRoot 'scripts\check-extension-installed.js'
  if (-not (Test-Path -LiteralPath $checkScript -PathType Leaf)) {
    throw "missing official Chrome extension diagnostic: $checkScript"
  }

  $desktopRoot = if ($BrowserFamily -eq 'chrome') {
    Get-DesktopChromeUserDataDirectory
  } else {
    $localAppData = if ($env:LOCALAPPDATA) { $env:LOCALAPPDATA } else { Join-Path $env:USERPROFILE 'AppData\Local' }
    [IO.Path]::GetFullPath((Join-Path $localAppData 'Microsoft\Edge\User Data'))
  }
  if (-not (Test-Path -LiteralPath $desktopRoot -PathType Container)) {
    throw "$browserLabel profile root that Codex Desktop scans does not exist: $desktopRoot"
  }

  # Desktop resolves the profile root from LOCALAPPDATA/APPDATA only. Clearing
  # both diagnostic overrides makes the official checker use exactly the root
  # Desktop uses, so a green result here is the invariant Desktop evaluates.
  $overrideNames = @('CODEX_CHROMIUM_USER_DATA_DIR', 'CODEX_CHROME_USER_DATA_DIR', 'CODEX_CHROMIUM_PREFERENCES_PATH', 'CODEX_CHROME_PREFERENCES_PATH')
  $previousOverrides = @{}
  foreach ($name in $overrideNames) {
    $previousOverrides[$name] = [Environment]::GetEnvironmentVariable($name, 'Process')
  }
  # The official checker reports failures on stderr, which $ErrorActionPreference
  # 'Stop' would turn into a NativeCommandError before the exit code can be read.
  $previousErrorActionPreference = $ErrorActionPreference
  try {
    $ErrorActionPreference = 'Continue'
    foreach ($name in $overrideNames) {
      [Environment]::SetEnvironmentVariable($name, $null, 'Process')
    }
    $output = @(& $RuntimeInventory.NodePath $checkScript '--browser' $BrowserFamily '--json' 2>&1)
    $exitCode = $LASTEXITCODE
  } finally {
    $ErrorActionPreference = $previousErrorActionPreference
    foreach ($name in $overrideNames) {
      [Environment]::SetEnvironmentVariable($name, $previousOverrides[$name], 'Process')
    }
  }

  $text = ($output | ForEach-Object { [string]$_ }) -join [Environment]::NewLine
  if ($exitCode -ne 0) {
    if ($exitCode -notin @(1, 2)) {
      throw "official $browserLabel extension diagnostic failed (exit=$exitCode): $text"
    }
    throw "Codex Desktop cannot see the $browserLabel extension in $desktopRoot (official diagnostic exit=$exitCode): $text"
  }

  try {
    $status = $text | ConvertFrom-Json -ErrorAction Stop
  } catch {
    throw "official $browserLabel extension diagnostic returned invalid JSON: $text"
  }
  if ([string]$status.browserFamily -cne $BrowserFamily) {
    throw "official $browserLabel extension diagnostic reported a different browser family"
  }
  if (-not [bool]$status.installed -or -not [bool]$status.enabled) {
    throw "official $browserLabel extension diagnostic did not report an installed and enabled extension: $text"
  }

  $reportedRoot = [string]$status.userDataDirectory
  if ([string]::IsNullOrWhiteSpace($reportedRoot) -or
      ([System.IO.Path]::GetFullPath($reportedRoot).TrimEnd('\') -ine $desktopRoot.TrimEnd('\'))) {
    throw "official $browserLabel extension diagnostic did not evaluate the Desktop-visible profile root: $reportedRoot"
  }

  Write-Log "Desktop-visible $browserLabel extension verification ok: root=$desktopRoot extension=$([string]$status.extensionId)"
}

function Test-ChromeAppServerHostConfig {
  param(
    [string]$ChromeCacheRoot,
    [pscustomobject]$ExpectedRuntimePaths
  )

  if (-not $ExpectedRuntimePaths) {
    $ExpectedRuntimePaths = Get-CurrentCodexAppServerRuntimeInventory
  }
  if ($ExpectedRuntimePaths.Layout -eq 'package-backed') {
    Test-ChromeNativeMessagingManifest $ChromeCacheRoot $ExpectedRuntimePaths
    Write-Log 'Chrome App Execution Alias verified; package-backed broker does not use a legacy sidecar'
    return
  }
  $settings = Get-ChromeNativeMessagingSettings $ChromeCacheRoot
  if (-not (Test-Path -LiteralPath $settings.ManifestPath -PathType Leaf)) {
    throw "Chrome native messaging manifest is missing: $($settings.ManifestPath)"
  }
  try {
    $manifest = Get-Content -Raw -Encoding UTF8 -LiteralPath $settings.ManifestPath | ConvertFrom-Json
  } catch {
    throw "failed to parse Chrome native messaging manifest $($settings.ManifestPath): $($_.Exception.Message)"
  }
  $currentChromeRoots = @(Get-CurrentChromeManifestRoots $ChromeCacheRoot)
  $currentHostPaths = @($currentChromeRoots | ForEach-Object {
    Join-Path $_ 'extension-host\windows\x64\extension-host.exe'
  })
  $hostExecutable = [string]$manifest.path
  if (-not (Test-PathMatchesAnyCurrentFile $hostExecutable $currentHostPaths)) {
    throw "Chrome app-server host config is not beside a current stable cache host: $hostExecutable"
  }
  if ((Get-ChromeNativeHostLayout $ChromeCacheRoot $ExpectedRuntimePaths) -eq 'manifest-only') {
    Write-Log 'Chrome host verification ok: pinned native host and browser client match the installed package'
    return
  }
  $configPath = Join-Path (Split-Path -Parent $hostExecutable) 'extension-host-config.json'
  if (-not (Test-Path -LiteralPath $configPath -PathType Leaf)) {
    throw "Chrome app-server host config is missing: $configPath"
  }
  try {
    $config = Get-Content -Raw -Encoding UTF8 -LiteralPath $configPath | ConvertFrom-Json
  } catch {
    throw "failed to parse Chrome app-server host config ${configPath}: $($_.Exception.Message)"
  }
  if ([int]$config.schemaVersion -ne 1) {
    throw "Chrome app-server host config has an unsupported schemaVersion: $configPath"
  }
  if ([string]$config.channel -cne 'prod') {
    throw "Chrome app-server host config has an unexpected channel: $configPath"
  }
  if ([string]$config.proxyHost -cne '127.0.0.1' -or [int]$config.proxyPort -ne 0) {
    throw "Chrome app-server host config has invalid proxy settings: $configPath"
  }

  $browserClientPath = [string]$config.browserClientPath
  $currentBrowserClientPaths = @($currentChromeRoots | ForEach-Object {
    Join-Path $_ 'scripts\browser-client.mjs'
  })
  if ($browserClientPath -match '(?i)\\\.tmp\\bundled-marketplaces\\' -or
      -not (Test-PathMatchesAnyCurrentFile $browserClientPath $currentBrowserClientPaths)) {
    throw "Chrome app-server host config browserClientPath does not point at a current stable cache: $browserClientPath"
  }

  $codexCliPath = [string]$config.codexCliPath
  if ([string]::IsNullOrWhiteSpace($codexCliPath) -or -not (Test-Path -LiteralPath $codexCliPath -PathType Leaf)) {
    throw "Chrome app-server host config is missing required path codexCliPath: $codexCliPath"
  }
  if ($codexCliPath -match '(?i)[\\/]WindowsApps[\\/]' -or $codexCliPath -match '(?i)[\\/]\.plugin-appserver[\\/]') {
    throw "Chrome app-server host config codexCliPath is not a supported user-local runtime: $codexCliPath"
  }
  if (-not (Test-PathMatchesAnyCurrentFile $codexCliPath @($ExpectedRuntimePaths.AllowedCodexCliPaths))) {
    throw "Chrome app-server host config codexCliPath does not match the current Codex runtime: $codexCliPath"
  }

  $nodePath = [string]$config.nodePath
  $nodeReplPath = [string]$config.nodeReplPath
  foreach ($runtimeEntry in @(
    [pscustomobject]@{ Label = 'nodePath'; Path = $nodePath },
    [pscustomobject]@{ Label = 'nodeReplPath'; Path = $nodeReplPath }
  )) {
    if ([string]::IsNullOrWhiteSpace($runtimeEntry.Path) -or -not (Test-Path -LiteralPath $runtimeEntry.Path -PathType Leaf)) {
      throw "Chrome app-server host config is missing required path $($runtimeEntry.Label): $($runtimeEntry.Path)"
    }
    if ($runtimeEntry.Path -match '(?i)[\\/]WindowsApps[\\/]') {
      throw "Chrome app-server host config runtime points at a protected WindowsApps executable: $($runtimeEntry.Path)"
    }
  }
  $matchedCuaRuntime = $false
  foreach ($binRoot in @($ExpectedRuntimePaths.AllowedCuaBinRoots)) {
    if ((Test-PathMatchesAnyCurrentFile $nodePath @((Join-Path $binRoot 'node.exe'))) -and
        (Test-PathMatchesAnyCurrentFile $nodeReplPath @((Join-Path $binRoot 'node_repl.exe')))) {
      $matchedCuaRuntime = $true
      break
    }
  }
  if (-not $matchedCuaRuntime) {
    throw "Chrome app-server host config nodePath and nodeReplPath do not match one current CUA runtime: $configPath"
  }
  Write-Log "Chrome app-server host config verification ok: $configPath"
}

function Sync-BundledMarketplaceFromInstalledApp {
  param(
    [string]$MarketplaceRoot,
    [string]$SourceRoot
  )

  $parent = Split-Path -Parent $MarketplaceRoot
  Resolve-OrCreateDirectory $parent | Out-Null
  Assert-UnderPath $MarketplaceRoot $parent
  Stop-OpenAiBundledExtensionHosts @(
    $MarketplaceRoot,
    (Join-Path $CodexHome 'plugins\cache\openai-bundled'),
    (Join-Path (Split-Path -Parent $MarketplaceRoot) 'openai-bundled-cache')
  )

  Write-Log "syncing installed openai-bundled marketplace: $SourceRoot -> $MarketplaceRoot"
  Copy-DirectoryDataOnly $SourceRoot $MarketplaceRoot
}

function Test-FileContainsAsciiText {
  param(
    [string]$Path,
    [string]$Needle,
    [switch]$BoundedRegex
  )

  if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
    throw "file not found for ASCII search: $Path"
  }
  if ([string]::IsNullOrEmpty($Needle)) {
    return $false
  }

  $encoding = [System.Text.Encoding]::ASCII
  $buffer = New-Object byte[] (4 * 1024 * 1024)
  $carry = ''
  $stream = [System.IO.File]::Open(
    $Path,
    [System.IO.FileMode]::Open,
    [System.IO.FileAccess]::Read,
    [System.IO.FileShare]::ReadWrite
  )
  try {
    while (($read = $stream.Read($buffer, 0, $buffer.Length)) -gt 0) {
      $text = $carry + $encoding.GetString($buffer, 0, $read)
      $found = if ($BoundedRegex) { [regex]::IsMatch($text, $Needle) }
               else { $text.IndexOf($Needle, [System.StringComparison]::OrdinalIgnoreCase) -ge 0 }
      if ($found) {
        return $true
      }
      # BoundedRegex is only used for the short paired registration below.
      $overlap = if ($BoundedRegex) { 4096 } else { $Needle.Length - 1 }
      $carryLength = [Math]::Min($overlap, $text.Length)
      $carry = if ($carryLength -gt 0) { $text.Substring($text.Length - $carryLength) } else { '' }
    }
  } finally {
    $stream.Dispose()
  }
  return $false
}

function Get-ChromeBrowserClientTrustMode {
  param(
    [string]$AppAsarPath,
    [string]$BrowserClientSha256,
    [string]$BrowserClientPath
  )

  if (Test-FileContainsAsciiText $AppAsarPath $BrowserClientSha256) {
    return 'asar-sha256'
  }

  if (-not [string]::IsNullOrWhiteSpace($BrowserClientPath) -and
      (Test-FileContainsAsciiText $AppAsarPath 'NODE_REPL_TRUSTED_SERVICES') -and
      ((Test-FileContainsAsciiText $AppAsarPath 'browserServicePath') -or
       (Test-FileContainsAsciiText $AppAsarPath '/scripts/browser-service.mjs')) -and
      (Test-FileContainsAsciiText $BrowserClientPath 'Browser use requires a trusted Node REPL browser service') -and
      (Test-FileContainsAsciiText $BrowserClientPath 'setupBrowserRuntime')) {
    return 'node-repl-service'
  }

  $nativeHostMarkers = @(
    'browserClientPath',
    'browserServicePath',
    'codex-host-chunked-message-v1'
  )
  foreach ($marker in $nativeHostMarkers) {
    if (-not (Test-FileContainsAsciiText $AppAsarPath $marker)) {
      throw "installed app.asar contains neither the packaged Chrome browser client hash nor the complete native-host path contract: sha256=$BrowserClientSha256 missing=$marker"
    }
  }
  $browserClientHintPresent = (Test-FileContainsAsciiText $AppAsarPath 'Chrome native host did not provide a browser-client path') -or
                              (Test-FileContainsAsciiText $AppAsarPath 'browser-client path discovery or switch to another browser')
  if (-not $browserClientHintPresent) {
    # 26.1029 removes the legacy diagnostic. Require the actual paired path
    # registration (same join function and plugin root) and schema-2 host entry.
    # This only recognizes the shipped contract; packaged/cache byte matching
    # and both native-host state file checks remain mandatory below.
    $pairedPaths = 'browserClientPath:\(0,(?<join>[\w$]{1,64}\.join)\)\((?<root>[\w$]{1,64})\.pluginRoot,"scripts","browser-client\.mjs"\),browserServicePath:\(0,\k<join>\)\(\k<root>\.pluginRoot,"scripts","browser-service\.mjs"\),codexCliPath:'
    $browserClientHintPresent = (Test-FileContainsAsciiText $AppAsarPath $pairedPaths -BoundedRegex) -and
                               (Test-FileContainsAsciiText $AppAsarPath 'schemaVersion:2,appServerProtocolVersion:')
  }
  if (-not $browserClientHintPresent) {
    throw "installed app.asar contains neither the packaged Chrome browser client hash nor the complete native-host path contract: sha256=$BrowserClientSha256 missing=browser-client path hint"
  }

  return 'native-host-paths'
}

function Get-InstalledChromeBrowserClientTrust {
  param([string]$InstalledMarketplaceRoot)

  $sourcePath = Join-Path $InstalledMarketplaceRoot 'plugins\chrome\scripts\browser-client.mjs'
  if (-not (Test-Path -LiteralPath $sourcePath -PathType Leaf)) {
    throw "installed Chrome browser client is missing: $sourcePath"
  }

  $sha256 = (Get-FileHash -LiteralPath $sourcePath -Algorithm SHA256).Hash.ToLowerInvariant()
  $resourcesRoot = Split-Path -Parent (Split-Path -Parent $InstalledMarketplaceRoot)
  $appAsarPath = Join-Path $resourcesRoot 'app.asar'
  $trustMode = Get-ChromeBrowserClientTrustMode $appAsarPath $sha256 $sourcePath
  Write-Log "installed Chrome browser client contract: mode=$trustMode sha256=$sha256"

  return [pscustomobject]@{
    SourcePath = $sourcePath
    Sha256 = $sha256
    AppAsarPath = $appAsarPath
    TrustMode = $trustMode
  }
}

function Assert-ChromeBrowserClientTrustedBytes {
  param(
    [string]$BrowserClientPath,
    [pscustomobject]$TrustedBrowserClient
  )

  if (-not (Test-Path -LiteralPath $BrowserClientPath -PathType Leaf)) {
    throw "Chrome browser client is missing: $BrowserClientPath"
  }
  $actualHash = (Get-FileHash -LiteralPath $BrowserClientPath -Algorithm SHA256).Hash.ToLowerInvariant()
  if ($actualHash -ne $TrustedBrowserClient.Sha256) {
    throw "Chrome browser client differs from the installed trusted bytes: $BrowserClientPath / expected=$($TrustedBrowserClient.Sha256) actual=$actualHash"
  }
}

function Restore-ChromeBrowserClientTrustedBytes {
  param(
    [string]$ChromePluginRoot,
    [pscustomobject]$TrustedBrowserClient
  )

  $browserClientPath = Join-Path $ChromePluginRoot 'scripts\browser-client.mjs'
  if (-not (Test-Path -LiteralPath $browserClientPath -PathType Leaf)) {
    throw "missing Chrome browser client: $browserClientPath"
  }
  $actualHash = (Get-FileHash -LiteralPath $browserClientPath -Algorithm SHA256).Hash.ToLowerInvariant()
  if ($actualHash -ne $TrustedBrowserClient.Sha256) {
    [System.IO.File]::Copy($TrustedBrowserClient.SourcePath, $browserClientPath, $true)
    Write-Log "restored trusted Chrome browser client bytes: $browserClientPath"
  }
  Assert-ChromeBrowserClientTrustedBytes $browserClientPath $TrustedBrowserClient
}

function Patch-ChromeWindowsRegistryParsing {
  param(
    [string]$ChromePluginRoot,
    [pscustomobject]$TrustedBrowserClient
  )

  $genericOld = 'if (match && match[1] === label) return stripRegistryString(match[2]);'
  $genericNew = 'if (match && (valueName == null || match[1] === label)) return stripRegistryString(match[2]);'
  foreach ($relativePath in @('scripts\open-chrome-window.js', 'scripts\installed-browsers.js')) {
    $path = Join-Path $ChromePluginRoot $relativePath
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
      throw "missing Chrome registry helper: $path"
    }
    $content = [System.IO.File]::ReadAllText($path, [System.Text.UTF8Encoding]::new($false))
    if ($content.Contains($genericNew)) {
      continue
    }
    if (-not $content.Contains($genericOld)) {
      throw "Chrome registry parser anchor not found: $path"
    }
    Write-Utf8NoBom $path ($content.Replace($genericOld, $genericNew))
  }

  $nativeHostPath = Join-Path $ChromePluginRoot 'scripts\check-native-host-manifest.js'
  $diagnosticsPath = Join-Path $ChromePluginRoot 'scripts\chromium-browser-diagnostics.mjs'
  $nativeOld = 'if (match && match[1] === valueName) return stripRegistryString(match[2]);'
  $nativeNew = 'if (match && (valueName === "(Default)" || match[1] === valueName)) return stripRegistryString(match[2]);'
  if (-not (Test-Path -LiteralPath $nativeHostPath -PathType Leaf)) {
    throw "missing Chrome native-host registry helper: $nativeHostPath"
  }
  $nativeContent = [System.IO.File]::ReadAllText($nativeHostPath, [System.Text.UTF8Encoding]::new($false))
  $nativeLocalizedSupported = $nativeContent.Contains('parseWindowsNativeHostRegistryPath(output, registryKey)') -and
    (Test-Path -LiteralPath $diagnosticsPath -PathType Leaf) -and
    ([System.IO.File]::ReadAllText($diagnosticsPath, [System.Text.UTF8Encoding]::new($false))).Contains('export function parseWindowsNativeHostRegistryPath(output, registryKey)')
  if (-not $nativeContent.Contains($nativeNew) -and -not $nativeLocalizedSupported) {
    if (-not $nativeContent.Contains($nativeOld)) {
      throw "Chrome native-host registry parser anchor not found: $nativeHostPath"
    }
    Write-Utf8NoBom $nativeHostPath ($nativeContent.Replace($nativeOld, $nativeNew))
  }

  Restore-ChromeBrowserClientTrustedBytes $ChromePluginRoot $TrustedBrowserClient
  Write-Log 'patched Chrome registry parsing and preserved trusted browser client bytes'
}

function Test-BundledMarketplaceMirror {
  param([string]$MarketplaceRoot)

  $sourceRoot = Get-InstalledBundledMarketplaceRoot
  $sourceManifestPath = Join-Path $sourceRoot '.agents\plugins\marketplace.json'
  $localManifestPath = Join-Path $MarketplaceRoot '.agents\plugins\marketplace.json'
  if (-not (Test-Path -LiteralPath $localManifestPath -PathType Leaf)) {
    throw "local openai-bundled marketplace manifest not found: $localManifestPath"
  }

  $sourceManifest = Get-Content -Raw -LiteralPath $sourceManifestPath | ConvertFrom-Json
  $localManifest = Get-Content -Raw -LiteralPath $localManifestPath | ConvertFrom-Json
  $localEntries = @{}
  foreach ($entry in @($localManifest.plugins)) {
    $localEntries[[string]$entry.name] = $entry
  }

  $installedPackage = Get-AppxPackage -Name 'OpenAI.Codex' -ErrorAction SilentlyContinue |
    Sort-Object Version -Descending |
    Select-Object -First 1
  $allowedRuntimeOmissions = @{}
  if ($installedPackage -and [string]$installedPackage.Version -eq '26.707.3748.0') {
    $allowedRuntimeOmissions['deep-research'] = $true
  }

  foreach ($sourceEntry in @($sourceManifest.plugins)) {
    $name = [string]$sourceEntry.name
    if (-not $localEntries.ContainsKey($name)) {
      $sourceRelativePath = ([string]$sourceEntry.source.path) -replace '^[.][\/]', ''
      $sourcePluginJson = Join-Path (Join-Path $sourceRoot $sourceRelativePath) '.codex-plugin\plugin.json'
      $localPluginRoot = Join-Path $MarketplaceRoot $sourceRelativePath
      $sourcePluginComplete = Test-Path -LiteralPath $sourcePluginJson -PathType Leaf
      if ($name -eq 'deep-research' -and $installedPackage -and [string]$installedPackage.Version -eq '26.707.3748.0') {
        $requiredSourceFiles = @(
          '.codex-plugin\plugin.json',
          'assets\deep-research.svg',
          'skills\deep-research\SKILL.md',
          'skills\deep-research\agents\openai.yaml',
          'skills\deep-research\references\report-contract.md',
          'skills\deep-research\references\research-method.md'
        )
        $sourcePluginComplete = @(
          $requiredSourceFiles | Where-Object {
            -not (Test-Path -LiteralPath (Join-Path (Join-Path $sourceRoot $sourceRelativePath) $_) -PathType Leaf)
          }
        ).Count -eq 0
      }
      if (
        $allowedRuntimeOmissions.ContainsKey($name) -and
        $sourcePluginComplete -and
        -not (Test-Path -LiteralPath $localPluginRoot)
      ) {
        Write-Log "warning: installed optional bundled plugin was omitted by Desktop runtime reconciliation: $name"
        continue
      }
      throw "local openai-bundled marketplace is missing installed plugin entry: $name"
    }

    $localPath = [string]$localEntries[$name].source.path
    $relativePath = $localPath -replace '^[.][\\/]', ''
    $pluginJson = Join-Path (Join-Path $MarketplaceRoot $relativePath) '.codex-plugin\plugin.json'
    if (-not (Test-Path -LiteralPath $pluginJson -PathType Leaf)) {
      throw "local openai-bundled plugin files are missing for ${name}: $pluginJson"
    }
  }
}

function Test-CodexConfig {
  param(
    [string]$ConfigPath,
    [string]$MarketplaceRoot
  )

  if (-not (Test-Path -LiteralPath $ConfigPath -PathType Leaf)) {
    throw "missing Codex config: $ConfigPath"
  }

  Test-TomlSyntax $ConfigPath
  $expectedSource = '\\?\' + $MarketplaceRoot
  $reservedRoot = Get-ReservedBundledMarketplaceRoot (Resolve-OrCreateDirectory $CodexHome)
  $reservedSource = if (Test-BundledMarketplaceRootUsable $reservedRoot) { '\\?\' + $reservedRoot } else { $expectedSource }
  $python = Get-Command python -ErrorAction SilentlyContinue | Select-Object -First 1
  if (-not $python) {
    $content = [System.IO.File]::ReadAllText($ConfigPath, [System.Text.UTF8Encoding]::new($false))
    if ($content -notmatch '(?ms)^\[marketplaces\.openai-bundled\]\s*\r?\n(?:(?!^\[).)*source_type\s*=\s*[''"]local[''"]') {
      throw 'config.toml is missing marketplaces.openai-bundled source_type=local'
    }
    if ($content -notmatch '(?ms)^\[plugins\."computer-use@openai-bundled"\]\s*\r?\n(?:(?!^\[).)*enabled\s*=\s*true') {
      throw 'config.toml is missing plugins."computer-use@openai-bundled".enabled=true'
    }
    if ($content -notmatch '(?ms)^\[plugins\."browser@openai-bundled"\]\s*\r?\n(?:(?!^\[).)*enabled\s*=\s*true') {
      throw 'config.toml is missing plugins."browser@openai-bundled".enabled=true'
    }
    if ($content -notmatch '(?ms)^\[plugins\."chrome@openai-bundled"\]\s*\r?\n(?:(?!^\[).)*enabled\s*=\s*true') {
      throw 'config.toml is missing plugins."chrome@openai-bundled".enabled=true'
    }
    if ($content -notmatch '(?ms)^\[windows\]\s*\r?\n(?:(?!^\[).)*sandbox\s*=\s*[''"]unelevated[''"]') {
      throw 'config.toml is missing windows.sandbox=unelevated'
    }
    $pipeState = Get-ComputerUsePipeConfigState $ConfigPath
    if ($pipeState.Present -and -not $pipeState.Active) {
      throw 'config.toml contains stale SKY_CUA_NATIVE_PIPE environment override'
    }
    Write-Log 'warning: python not found; config source path was not semantically validated'
    return
  }

  $script = @'
import pathlib
import sys
import tomllib

config_path = pathlib.Path(sys.argv[1])
expected_sources = [source for source in sys.argv[2:] if source]
data = tomllib.loads(config_path.read_text(encoding="utf-8"))
errors = []

marketplace = data.get("marketplaces", {}).get("openai-bundled")
if not isinstance(marketplace, dict):
    errors.append("missing [marketplaces.openai-bundled]")
else:
    if marketplace.get("source_type") != "local":
        errors.append("marketplaces.openai-bundled.source_type must be local")
    if marketplace.get("source") not in expected_sources:
        errors.append("marketplaces.openai-bundled.source does not point at a loadable local bundled marketplace")

plugins = data.get("plugins", {})
plugin = plugins.get("computer-use@openai-bundled")
if not isinstance(plugin, dict):
    errors.append('missing [plugins."computer-use@openai-bundled"]')
elif plugin.get("enabled") is not True:
    errors.append('plugins."computer-use@openai-bundled".enabled must be true')

required_plugin_ids = ["browser@openai-bundled", "chrome@openai-bundled"]

for plugin_id in required_plugin_ids:
    plugin = plugins.get(plugin_id)
    if not isinstance(plugin, dict):
        errors.append(f'missing [plugins."{plugin_id}"]')
    elif plugin.get("enabled") is not True:
        errors.append(f'plugins."{plugin_id}".enabled must be true')

windows = data.get("windows", {})
if not isinstance(windows, dict):
    errors.append("missing [windows]")
elif windows.get("sandbox") != "unelevated":
    errors.append('windows.sandbox must be "unelevated"')

node_repl_env = data.get("mcp_servers", {}).get("node_repl", {}).get("env", {})
if isinstance(node_repl_env, dict):
    pipe_enabled = node_repl_env.get("SKY_CUA_NATIVE_PIPE")
    pipe_directory = node_repl_env.get("SKY_CUA_NATIVE_PIPE_DIRECTORY")
    if pipe_enabled is not None or pipe_directory is not None:
        if str(pipe_enabled) != "1":
            errors.append("mcp_servers.node_repl.env.SKY_CUA_NATIVE_PIPE must be 1")
        if not isinstance(pipe_directory, str) or not pipe_directory.startswith(r"\\.\pipe\codex-computer-use-"):
            errors.append("mcp_servers.node_repl.env.SKY_CUA_NATIVE_PIPE_DIRECTORY is not a Codex Computer Use pipe")
        elif not pathlib.Path(pipe_directory).exists():
            errors.append("mcp_servers.node_repl.env.SKY_CUA_NATIVE_PIPE_DIRECTORY is stale")

if errors:
    for error in errors:
        print(error, file=sys.stderr)
    raise SystemExit(1)
'@
  $temp = Join-Path $env:TEMP ('codex-config-validate-' + [guid]::NewGuid().ToString('N') + '.py')
  try {
    Write-Utf8NoBom $temp $script
    & $python.Source $temp $ConfigPath $expectedSource $reservedSource
    if ($LASTEXITCODE -ne 0) {
      throw "semantic config validation failed for $ConfigPath"
    }
  } finally {
    Remove-Item -LiteralPath $temp -Force -ErrorAction SilentlyContinue
  }

  # A configured source is not proof the CLI accepts it: codex-cli 0.149 silently
  # drops reserved marketplace names loaded from a non-allowed root.
  if ((Test-BundledMarketplaceLoadedWithCodexCli) -eq $false) {
    throw 'codex-cli does not load the openai-bundled marketplace from the configured source'
  }
}

function Get-NodeReplConfiguredTrustedRoots {
  param([string]$ConfigPath)

  $python = Get-Command python -ErrorAction SilentlyContinue | Select-Object -First 1
  if ($python) {
    $probe = @'
import json, pathlib, sys, tomllib
config = tomllib.loads(pathlib.Path(sys.argv[1]).read_text(encoding='utf-8'))
value = config.get('mcp_servers', {}).get('node_repl', {}).get('env', {}).get('NODE_REPL_TRUSTED_CODE_PATHS')
if not isinstance(value, str):
    sys.exit('config.toml is missing mcp_servers.node_repl.env.NODE_REPL_TRUSTED_CODE_PATHS')
print(json.dumps([part for part in value.split(';') if part.strip()]))
'@
    $output = @(& $python.Source -c $probe $ConfigPath)
    if ($LASTEXITCODE -ne 0) { throw 'Could not read Node REPL trusted paths from TOML' }
    $values = ($output -join [Environment]::NewLine) | ConvertFrom-Json
    foreach ($value in $values) { $value }
    return
  }

  # Preserve the existing literal-path fallback when Python is unavailable.
  $configContent = [System.IO.File]::ReadAllText($ConfigPath, [System.Text.UTF8Encoding]::new($false))
  $configMatch = [regex]::Match($configContent, '(?m)^\s*NODE_REPL_TRUSTED_CODE_PATHS\s*=\s*[''"](?<value>[^''"]*)[''"]\s*$')
  if (-not $configMatch.Success) {
    throw 'config.toml is missing mcp_servers.node_repl.env.NODE_REPL_TRUSTED_CODE_PATHS'
  }
  $configRoots = @($configMatch.Groups['value'].Value -split ';' | Where-Object { -not [string]::IsNullOrWhiteSpace($_) })
  return $configRoots
}

function Test-NodeReplTrustedRootCoverage {
  param([string]$RequiredRoot, [string[]]$TrustedRoots)

  $requiredPrefix = (Get-FinalFileIdentityPath $RequiredRoot -Directory).TrimEnd('\') + '\'
  foreach ($root in @($TrustedRoots)) {
    # Match the runtime's absolute, existing, canonical directory roots.
    if ([string]::IsNullOrWhiteSpace($root) -or $root -notmatch '^(?:[A-Za-z]:[\\/]|[\\/]{2})') {
      continue
    }
    try {
      $trustedPrefix = (Get-FinalFileIdentityPath $root -Directory).TrimEnd('\') + '\'
    } catch {
      continue
    }
    if ($requiredPrefix.StartsWith($trustedPrefix, [StringComparison]::OrdinalIgnoreCase)) {
      return $true
    }
  }
  return $false
}

function Test-NodeReplTrustedPathRepair {
  param(
    [string]$ConfigPath,
    [string]$MarketplaceRoot,
    [string]$InstalledMarketplaceRoot,
    [string]$CodexHomeResolved
  )

  $trustedRoots = @(Get-NodeReplTrustedRoots $MarketplaceRoot)
  if ($trustedRoots.Count -eq 0) {
    return
  }

  $configRoots = @(Get-NodeReplConfiguredTrustedRoots $ConfigPath)
  $userRoots = @(([Environment]::GetEnvironmentVariable('NODE_REPL_TRUSTED_CODE_PATHS', 'User')) -split ';' |
    Where-Object { -not [string]::IsNullOrWhiteSpace($_) })

  foreach ($root in $trustedRoots) {
    if (-not (Test-NodeReplTrustedRootCoverage $root $configRoots)) {
      throw "config.toml Node REPL trusted paths do not include the stable physical root: $root"
    }
    if (-not (Test-NodeReplTrustedRootCoverage $root $userRoots)) {
      throw "user NODE_REPL_TRUSTED_CODE_PATHS does not include the stable physical root: $root"
    }
  }

  $codexHomePrefix = (Get-FinalFileIdentityPath $CodexHomeResolved -Directory).TrimEnd('\') + '\'
  $externalRoots = @($trustedRoots | Where-Object {
      -not ((Get-FinalFileIdentityPath $_ -Directory).TrimEnd('\') + '\').StartsWith(
        $codexHomePrefix,
        [System.StringComparison]::OrdinalIgnoreCase
      )
    })
  if ($externalRoots.Count -gt 0) {
    $resourcesRoot = Split-Path -Parent (Split-Path -Parent $InstalledMarketplaceRoot)
    $asarPath = Join-Path $resourcesRoot 'app.asar'
    if (-not (Test-Path -LiteralPath $asarPath -PathType Leaf)) {
      throw "installed app.asar is missing: $asarPath"
    }
    if (-not (Test-FileContainsAsciiText $asarPath 'CODEX_NODE_REPL_TRUSTED_PATHS_V1')) {
      throw 'installed app.asar does not preserve external NODE_REPL_TRUSTED_CODE_PATHS across Desktop config regeneration'
    }
  }

  Write-Log "Node REPL trusted physical roots verification ok: $($trustedRoots -join ';')"
}

function Test-HelperTransport {
  param(
    [string]$HelperTransportPath,
    [string]$HelperCommandPath
  )

  $node = Get-Command node.exe -ErrorAction SilentlyContinue | Select-Object -First 1
  if (-not $node) {
    throw 'node.exe not found; cannot verify local Computer Use helper transport'
  }

  $script = @'
import { pathToFileURL } from "node:url";

const modulePath = process.argv[2];
const mod = await import(pathToFileURL(modulePath).href);
if (typeof mod.WindowsHelperTransport !== "function") {
  throw new Error("WindowsHelperTransport export is missing");
}

const helperCommand = process.argv[3];
const transport = helperCommand
  ? new mod.WindowsHelperTransport({ helperCommand })
  : new mod.WindowsHelperTransport();
try {
  let result;
  let method;
  try {
    method = "list_windows";
    result = await transport.request(method, {});
  } catch (error) {
    if (!/unsupported.*method/i.test(String(error?.message ?? error))) {
      throw error;
    }
    method = "screenInfo";
    result = await transport.request(method, {});
  }
  if (result == null || typeof result !== "object") {
    throw new Error(`invalid ${method} response: ${JSON.stringify(result)}`);
  }
  console.log(JSON.stringify({ ok: true, method, resultType: Array.isArray(result) ? "array" : "object" }));
} finally {
  if (typeof transport.close === "function") {
    await transport.close();
  }
}
'@
  $temp = Join-Path $env:TEMP ('codex-computer-use-verify-' + [guid]::NewGuid().ToString('N') + '.mjs')
  try {
    Write-Utf8NoBom $temp $script
    $output = & $node.Source $temp $HelperTransportPath $HelperCommandPath
    if ($LASTEXITCODE -ne 0) {
      throw "Computer Use helper transport verification failed for $HelperTransportPath"
    }
    if ($output) {
      Write-Log "helper transport ok: $output"
    }
  } finally {
    Remove-Item -LiteralPath $temp -Force -ErrorAction SilentlyContinue
  }
}

function Test-ComputerUseClientImport {
  param([string]$ClientPath)

  $node = Get-Command node.exe -ErrorAction SilentlyContinue | Select-Object -First 1
  if (-not $node) {
    throw 'node.exe not found; cannot verify Computer Use client import'
  }

  $clientRoot = Split-Path -Parent (Split-Path -Parent $ClientPath)
  $runtimeNodeModules = Join-Path $clientRoot 'node_modules'
  if (-not (Test-Path -LiteralPath $runtimeNodeModules -PathType Container)) {
    $runtimeSkyRoot = Get-CuaSkyRuntimeRoot
    $runtimeNodeModules = Split-Path -Parent (Split-Path -Parent $runtimeSkyRoot)
    if (-not (Test-Path -LiteralPath $runtimeNodeModules -PathType Container)) {
      throw "Unable to locate CUA runtime node_modules for import verification: $runtimeNodeModules"
    }
  }

  $script = @'
import { pathToFileURL } from "node:url";

globalThis.nodeRepl = {
  config: {},
  nativePipe: {},
  env: {
    NODE_REPL_NODE_MODULE_DIRS:
      process.env.NODE_REPL_NODE_MODULE_DIRS ?? process.env.NODE_PATH ?? "",
  },
};

const mod = await import(pathToFileURL(process.argv[2]).href);
if (typeof mod.setupComputerUseRuntime !== "function") {
  throw new Error("setupComputerUseRuntime export is missing");
}
console.log(JSON.stringify({ ok: true, exports: Object.keys(mod).sort() }));
'@
  $temp = Join-Path $env:TEMP ('codex-computer-use-client-import-' + [guid]::NewGuid().ToString('N') + '.mjs')
  $tempClient = Join-Path $env:TEMP ('codex-computer-use-client-copy-' + [guid]::NewGuid().ToString('N') + '.mjs')
  $oldNodePath = [Environment]::GetEnvironmentVariable('NODE_PATH', 'Process')
  $oldNodeReplNodeModuleDirs = [Environment]::GetEnvironmentVariable('NODE_REPL_NODE_MODULE_DIRS', 'Process')
  try {
    Write-Utf8NoBom $temp $script
    Copy-Item -LiteralPath $ClientPath -Destination $tempClient -Force

    # The Codex Node REPL resolves bare packages from runtime search roots, not
    # from the imported plugin file's local node_modules. Verify that shape.
    [Environment]::SetEnvironmentVariable('NODE_PATH', $runtimeNodeModules, 'Process')
    [Environment]::SetEnvironmentVariable('NODE_REPL_NODE_MODULE_DIRS', $runtimeNodeModules, 'Process')
    $output = & $node.Source $temp $tempClient
    if ($LASTEXITCODE -ne 0) {
      throw "Computer Use client import verification failed for $ClientPath"
    }
    if ($output) {
      Write-Log "client import ok: $output"
    }
  } finally {
    if ($null -eq $oldNodePath) {
      Remove-Item Env:\NODE_PATH -ErrorAction SilentlyContinue
    } else {
      [Environment]::SetEnvironmentVariable('NODE_PATH', $oldNodePath, 'Process')
    }
    if ($null -eq $oldNodeReplNodeModuleDirs) {
      Remove-Item Env:\NODE_REPL_NODE_MODULE_DIRS -ErrorAction SilentlyContinue
    } else {
      [Environment]::SetEnvironmentVariable('NODE_REPL_NODE_MODULE_DIRS', $oldNodeReplNodeModuleDirs, 'Process')
    }
    Remove-Item -LiteralPath $temp -Force -ErrorAction SilentlyContinue
    Remove-Item -LiteralPath $tempClient -Force -ErrorAction SilentlyContinue
  }
}

function Test-ComputerUseRuntimeImport {
  param(
    [string]$SkyRoot,
    [string]$CodexCliPath,
    [string]$NodePath
  )

  if (-not $NodePath) {
    $NodePath = (Get-Command node.exe -ErrorAction SilentlyContinue | Select-Object -First 1).Source
  }
  if (-not $NodePath) {
    throw 'node.exe not found; cannot verify the independent Computer Use runtime import'
  }

  $entryPath = Join-Path $SkyRoot 'dist\project\cua\sky_js\src\index.js'
  if (-not (Test-Path -LiteralPath $entryPath -PathType Leaf)) {
    throw "independent Computer Use runtime entry is missing: $entryPath"
  }

  # Do not define globalThis.nodeRepl here. sky >= 0.6.24 branches three ways on
  # it: undefined falls back to the standalone create_client(load_options()),
  # which is exactly what an independent runtime import should exercise; defined
  # with an rpc function routes every call over that RPC channel; defined without
  # one throws "sky requires node_repl; configure NODE_REPL_TRUSTED_SERVICES" as
  # soon as a method is touched. The stub removed here was that third shape, so
  # this verification could never pass on 0.6.24. It only mirrored process.env
  # values back, so it carried no information the standalone loader cannot read
  # itself.
  $script = @'
const mod = await import(process.argv[2]);
if (typeof mod.sky !== "object" || mod.sky === null) {
  throw new Error("sky export is missing");
}
if (typeof mod.sky.list_windows !== "function") {
  throw new Error("sky.list_windows export is missing");
}
const windows = await mod.sky.list_windows();
if (!Array.isArray(windows)) {
  throw new Error(`sky.list_windows returned ${typeof windows}`);
}
console.log(JSON.stringify({
  ok: true,
  exports: Object.keys(mod).sort(),
  method: "list_windows",
  resultType: "array",
  count: windows.length,
}));
'@
  $entryUri = ([Uri]$entryPath).AbsoluteUri
  $temp = Join-Path $env:TEMP ('codex-computer-use-runtime-import-' + [guid]::NewGuid().ToString('N') + '.mjs')
  $oldCodexCliPath = [Environment]::GetEnvironmentVariable('CODEX_CLI_PATH', 'Process')
  try {
    Write-Utf8NoBom $temp $script
    # sky >= 0.6.26 spawns the bundled codex-computer-use.exe helper for
    # list_windows, and that helper launches `<CODEX_CLI_PATH> app-server`.
    # Without this env var the helper fails with `failed to launch codex
    # app-server: program not found` even though the runtime import is healthy.
    if (-not [string]::IsNullOrWhiteSpace($CodexCliPath)) {
      [Environment]::SetEnvironmentVariable('CODEX_CLI_PATH', $CodexCliPath, 'Process')
    }
    $output = & $NodePath $temp $entryUri
    if ($LASTEXITCODE -ne 0) {
      throw "independent Computer Use runtime import verification failed for $entryPath"
    }
    if ($output) {
      Write-Log "runtime import ok: $output"
    }
  } finally {
    if ($null -eq $oldCodexCliPath) {
      Remove-Item Env:\CODEX_CLI_PATH -ErrorAction SilentlyContinue
    } else {
      [Environment]::SetEnvironmentVariable('CODEX_CLI_PATH', $oldCodexCliPath, 'Process')
    }
    Remove-Item -LiteralPath $temp -Force -ErrorAction SilentlyContinue
  }
}

function Test-ComputerUseSkillManagedByCua {
  param(
    [string]$CodexHomeResolved,
    [string]$RuntimeSkyRoot
  )

  # Desktop removes the legacy skill only when unified CUA owns this surface.
  $plugins = Get-BundledMarketplacePluginListWithCodexCli
  $matches = @($plugins.installed | Where-Object {
    $_.pluginId -eq 'unified-computer-use@openai-bundled' -and
      $_.installed -eq $true -and $_.enabled -eq $true
  })
  if ($matches.Count -ne 1) { return $false }
  $version = [string]$matches[0].version
  if ($version -notmatch '^[A-Za-z0-9][A-Za-z0-9._-]*$') { return $false }
  $root = Join-Path $CodexHomeResolved "plugins\cache\openai-bundled\unified-computer-use\$version"
  try {
    $descriptor = Get-Content -Raw -Encoding UTF8 -LiteralPath (Join-Path $root '.codex-plugin\plugin.json') | ConvertFrom-Json
    if ($descriptor.name -ne 'unified-computer-use' -or $descriptor.version -ne $version) { return $false }
    $manifest = Get-Content -Raw -Encoding UTF8 -LiteralPath (Join-Path $root '.mcp.json') | ConvertFrom-Json
    $server = $manifest.mcpServers.cua_repl
    $surfaces = @(([string]$server.env.CUA_REPL_ENABLED_SURFACES -split ',') | ForEach-Object { $_.Trim() })
    if ($server.enabled -ne $true -or @($server.enabled_tools) -notcontains 'js' -or
        @($server.disabled_tools) -contains 'js' -or $surfaces -notcontains 'computer') { return $false }
    $services = $server.env.NODE_REPL_TRUSTED_SERVICES | ConvertFrom-Json
    if ($services.sky -ne '@oai/sky/service') { return $false }

    $modules = Split-Path -Parent (Split-Path -Parent $RuntimeSkyRoot)
    $bin = Split-Path -Parent $modules
    $node = Join-Path $bin 'node.exe'
    $nodeRepl = Join-Path $bin 'node_repl.exe'
    $launcher = Join-Path $modules '@oai\cua-repl\bin\cua-repl.mjs'
    if ([IO.Path]::GetFullPath([string]$server.command) -ine $node -or
        (Get-CuaNodeEntryPath @($server.args)) -ine $launcher -or
        [IO.Path]::GetFullPath([string]$server.env.CUA_REPL_NODE_REPL_PATH) -ine $nodeRepl -or
        [IO.Path]::GetFullPath([string]$server.env.NODE_REPL_NODE_MODULE_DIRS) -ine $modules) { return $false }
    foreach ($path in @($node, $nodeRepl, $launcher)) {
      if (-not (Test-Path -LiteralPath $path -PathType Leaf)) { return $false }
    }
  } catch {
    return $false
  }
  return $true
}

function Test-OfficialComputerUseCache {
  param(
    [string]$CodexHomeResolved,
    [string]$InstalledMarketplaceRoot,
    [string]$CodexCliPath
  )

  $sourceRoot = Join-Path $InstalledMarketplaceRoot 'plugins\computer-use'
  $version = Get-PluginVersion $sourceRoot
  $cacheVersionRoot = Join-Path $CodexHomeResolved "plugins\cache\openai-bundled\computer-use\$version"
  $runtimeSkyRoot = Get-CuaSkyRuntimeRoot
  $skillDocumentationProfile = Get-ComputerUseSkillDocumentationProfile $runtimeSkyRoot
  $legacySkillDirectory = Join-Path $cacheVersionRoot 'skills\computer-use'
  $managedSkill = $false
  if (-not (Test-Path -LiteralPath $legacySkillDirectory)) {
    $managedSkill = Test-ComputerUseSkillManagedByCua $CodexHomeResolved $runtimeSkyRoot
  }
  $sourceClientPath = Join-Path $sourceRoot 'scripts\computer-use-client.mjs'
  $cachedClientPath = Join-Path $cacheVersionRoot 'scripts\computer-use-client.mjs'
  $requiredCachePaths = @(
    (Join-Path $cacheVersionRoot '.codex-plugin\plugin.json')
  )
  if (Test-Path -LiteralPath $sourceClientPath -PathType Leaf) {
    $requiredCachePaths += $cachedClientPath
  }
  foreach ($path in $requiredCachePaths) {
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
      throw "official Computer Use cache is incomplete: $path"
    }
  }

  $mismatches = @()
  foreach ($sourceFile in @(Get-ChildItem -LiteralPath $sourceRoot -Recurse -File)) {
    $relativePath = $sourceFile.FullName.Substring($sourceRoot.Length).TrimStart('\')
    if ($skillDocumentationProfile -and $relativePath -ieq 'skills\computer-use\SKILL.md') {
      # The local cache deliberately overlays this one stale upstream document.
      continue
    }
    $cacheFile = Join-Path $cacheVersionRoot $relativePath
    if ($managedSkill -and $relativePath -ieq 'skills\computer-use\SKILL.md') {
      Write-Log 'legacy Computer Use skill is managed by the enabled unified CUA computer surface'
      continue
    }
    if (-not (Test-Path -LiteralPath $cacheFile -PathType Leaf)) {
      $mismatches += "missing:$relativePath"
      continue
    }
    $sourceHash = (Get-FileHash -LiteralPath $sourceFile.FullName -Algorithm SHA256).Hash
    $cacheHash = (Get-FileHash -LiteralPath $cacheFile -Algorithm SHA256).Hash
    if ($sourceHash -ne $cacheHash) {
      $mismatches += "changed:$relativePath"
    }
  }
  if ($mismatches.Count -gt 0) {
    throw "official Computer Use cache differs from the installed package: $($mismatches -join ', ')"
  }

  $runtimeHelperTransportPath = Join-Path $runtimeSkyRoot 'dist\project\cua\sky_js\src\targets\windows\internal\helper_transport.js'
  $runtimeRequired = @(
    (Join-Path $runtimeSkyRoot 'package.json'),
    (Join-Path $runtimeSkyRoot 'dist\project\cua\sky_js\src\index.js'),
    $runtimeHelperTransportPath
  )
  if (Test-Path -LiteralPath $sourceClientPath -PathType Leaf) {
    $runtimeRequired += @(
      (Join-Path $runtimeSkyRoot 'bin\windows\codex-computer-use.exe'),
      (Join-Path $runtimeSkyRoot 'dist\project\cua\sky_js\src\targets\windows\internal\computer_use_client_base.js'),
      (Join-Path $runtimeSkyRoot 'dist\project\cua\sky_js\src\targets\windows\internal\helper_transport.js')
    )
  }
  foreach ($path in $runtimeRequired) {
    if (-not (Test-Path -LiteralPath $path -PathType Leaf)) {
      throw "official Computer Use runtime is incomplete: $path"
    }
  }

  Test-ComputerUseNodeReplContextPatch $runtimeHelperTransportPath

  if (Test-Path -LiteralPath $sourceClientPath -PathType Leaf) {
    $helperCommandPath = Join-Path $runtimeSkyRoot 'bin\windows\codex-computer-use.exe'
    $helperTransportPath = Join-Path $runtimeSkyRoot 'dist\project\cua\sky_js\src\targets\windows\internal\helper_transport.js'
    Test-ComputerUseClientImport $cachedClientPath
    Test-HelperTransport $helperTransportPath $helperCommandPath
  } else {
    Test-ComputerUseRuntimeImport $runtimeSkyRoot $CodexCliPath
  }

  $stableMarketplaceRoot = Get-StableBundledMarketplaceRoot $codexHomeResolved
  Test-ComputerUseSkillDocumentation (Join-Path $stableMarketplaceRoot 'plugins\computer-use\skills\computer-use\SKILL.md') $runtimeSkyRoot
  Test-ComputerUseSkillDocumentation (Join-Path $cacheVersionRoot 'skills\computer-use\SKILL.md') $runtimeSkyRoot
  $installedChromeRoot = Join-Path $InstalledMarketplaceRoot 'plugins\chrome'
  $chromeVersion = Get-PluginVersion $installedChromeRoot
  $trustedChromeBrowserClient = Get-InstalledChromeBrowserClientTrust $InstalledMarketplaceRoot
  $chromeBrowserClientPaths = @(
    (Join-Path $stableMarketplaceRoot 'plugins\chrome\scripts\browser-client.mjs'),
    (Join-Path $codexHomeResolved "plugins\cache\openai-bundled\chrome\$chromeVersion\scripts\browser-client.mjs")
  )
  foreach ($browserClientPath in $chromeBrowserClientPaths) {
    Assert-ChromeBrowserClientTrustedBytes $browserClientPath $trustedChromeBrowserClient
  }
  Write-Log "official lightweight cache verification ok: computer-use@$version / runtime=$runtimeSkyRoot / chrome-browser-client=$($trustedChromeBrowserClient.Sha256) / trust=$($trustedChromeBrowserClient.TrustMode)"
}

function Get-CuaBrowserHeaderCompatibilityServicePaths {
  param(
    [Parameter(Mandatory = $true)][object]$RuntimeInventory,
    [Parameter(Mandatory = $true)][string]$NodePath,
    [Parameter(Mandatory = $true)][string]$PatcherPath
  )
  $relativeRoot = 'node_modules\@oai\browser-desktop'
  $sourceRoot = Join-Path (Split-Path -Parent $RuntimeInventory.ReferenceNodePath) $relativeRoot
  $source = Join-Path $sourceRoot 'scripts\browser-service.mjs'
  $descriptor = Join-Path $sourceRoot 'package.json'
  if (-not (Test-Path -LiteralPath $sourceRoot -PathType Container)) { return @() }
  if (-not (Test-Path -LiteralPath $source -PathType Leaf) -or -not (Test-Path -LiteralPath $descriptor -PathType Leaf)) {
    throw "packaged browser-desktop runtime is incomplete: $sourceRoot"
  }
  $package = Get-Content -LiteralPath $descriptor -Raw | ConvertFrom-Json
  if ($package.name -cne '@oai/browser-desktop' -or $package.exports.'./service' -cne './scripts/browser-service.mjs') {
    throw "unrecognized packaged browser-desktop service export: $descriptor"
  }
  $oldPreference = $ErrorActionPreference
  try {
    $ErrorActionPreference = 'Continue'
    $output = @(& $NodePath $PatcherPath '--input' $source '--probe-source' 2>&1)
    $exitCode = $LASTEXITCODE
  } finally { $ErrorActionPreference = $oldPreference }
  $detail = ($output | ForEach-Object { [string]$_ }) -join [Environment]::NewLine
  if ($exitCode -ne 0) { throw "packaged browser-desktop compatibility probe failed: ${source}: $detail" }
  $supported = $detail | ConvertFrom-Json -ErrorAction Stop
  if ($supported.state -eq 'unsupported') {
    Write-Log "Chrome header compatibility not covered: browser-desktop@$($package.version) sha256=$($supported.sha256); skipping only this overlay, not claiming CUA browser auth repair"
    return @()
  }
  if ($supported.state -ne 'original') { throw "packaged browser-desktop is not an unmodified supported source: $source" }
  # Use the selected/current runtime inventory, never every historical cua_node directory.
  $bins = @($RuntimeInventory.AllowedCuaBinRoots) + @(Split-Path -Parent $RuntimeInventory.NodePath)
  $paths = @()
  foreach ($bin in @($bins | Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Select-Object -Unique)) {
    $service = Join-Path (Join-Path $bin $relativeRoot) 'scripts\browser-service.mjs'
    if (-not (Test-Path -LiteralPath $service -PathType Leaf)) {
      throw "current browser-desktop runtime service is missing: $service"
    }
    $hash = (Get-FileHash -LiteralPath $service -Algorithm SHA256).Hash
    if ($hash -ne $supported.originalSha256 -and $hash -ne $supported.patchedSha256) {
      throw "browser-desktop runtime differs from supported package profile $($supported.profile): $service"
    }
    $paths += (Resolve-Path -LiteralPath $service).ProviderPath
  }
  return @($paths | Select-Object -Unique)
}

function Get-ChromeHeaderCompatibilityServicePaths {
  param(
    [Parameter(Mandatory = $true)][string]$CodexHomeRoot,
    [Parameter(Mandatory = $true)][string]$MarketplaceRoot,
    [Parameter(Mandatory = $true)][string]$InstalledMarketplaceRoot,
    [Parameter(Mandatory = $true)][string]$NodePath,
    [Parameter(Mandatory = $true)][string]$PatcherPath,
    [object]$RuntimeInventory
  )
  $paths = @()
  foreach ($plugin in @('browser', 'chrome')) {
    $descriptor = Join-Path $InstalledMarketplaceRoot "plugins\$plugin\.codex-plugin\plugin.json"
    if (-not (Test-Path -LiteralPath $descriptor -PathType Leaf)) { continue }
    $version = [string](Get-Content -LiteralPath $descriptor -Raw | ConvertFrom-Json).version
    if ($version -notmatch '^[0-9A-Za-z][0-9A-Za-z._-]*$') { throw "invalid $plugin version for header compatibility" }
    $source = Join-Path $InstalledMarketplaceRoot "plugins\$plugin\scripts\browser-service.mjs"
    if (-not (Test-Path -LiteralPath $source -PathType Leaf)) {
      Write-Log "Chrome header compatibility not covered: $plugin@$version has no packaged browser service; skipping only this overlay"
      continue
    }
    $oldPreference = $ErrorActionPreference
    try {
      $ErrorActionPreference = 'Continue'
      $output = @(& $NodePath $PatcherPath '--input' $source '--probe-source' 2>&1)
      $exitCode = $LASTEXITCODE
    } finally { $ErrorActionPreference = $oldPreference }
    $detail = ($output | ForEach-Object { [string]$_ }) -join [Environment]::NewLine
    if ($exitCode -ne 0) { throw "packaged browser service compatibility probe failed: ${source}: $detail" }
    $supported = $detail | ConvertFrom-Json -ErrorAction Stop
    if ($supported.state -eq 'unsupported') {
      Write-Log "Chrome header compatibility not covered: $plugin@$version sha256=$($supported.sha256); skipping only this overlay, not claiming Chrome auth repair"
      continue
    }
    if ($supported.state -ne 'original') { throw "packaged browser service is not an unmodified supported source: $source" }
    $roots = @(
      (Join-Path $MarketplaceRoot "plugins\$plugin"),
      (Join-Path $CodexHomeRoot "plugins\cache\openai-bundled\$plugin\$version"),
      (Join-Path (Split-Path -Parent $MarketplaceRoot) "openai-bundled-cache\$plugin\$version"),
      (Join-Path $CodexHomeRoot ".tmp\bundled-marketplaces\openai-bundled\plugins\$plugin")
    )
    foreach ($root in $roots) {
      $service = Join-Path $root 'scripts\browser-service.mjs'
      if (Test-Path -LiteralPath $service -PathType Leaf) {
        $hash = (Get-FileHash -LiteralPath $service -Algorithm SHA256).Hash
        if ($hash -ne $supported.originalSha256 -and $hash -ne $supported.patchedSha256) {
          throw "browser service differs from supported package profile $($supported.profile): $service"
        }
        $paths += (Resolve-Path -LiteralPath $service).ProviderPath
      }
    }
  }
  if ($null -ne $RuntimeInventory) {
    $paths += @(Get-CuaBrowserHeaderCompatibilityServicePaths -RuntimeInventory $RuntimeInventory -NodePath $NodePath -PatcherPath $PatcherPath)
  }
  return @($paths | Select-Object -Unique)
}

function Invoke-ChromeHeaderCompatibility {
  param(
    [Parameter(Mandatory = $true)][string[]]$ServicePaths,
    [Parameter(Mandatory = $true)][string]$NodePath,
    [Parameter(Mandatory = $true)][string]$PatcherPath,
    [string]$BackupRoot,
    [switch]$VerifyOnly
  )
  $plans = @()
  # Preflight every existing copy before changing any of them.
  foreach ($service in $ServicePaths) {
    $oldPreference = $ErrorActionPreference
    try {
      $ErrorActionPreference = 'Continue'
      $output = @(& $NodePath $PatcherPath '--input' $service 2>&1)
      $exitCode = $LASTEXITCODE
    } finally { $ErrorActionPreference = $oldPreference }
    $detail = ($output | ForEach-Object { [string]$_ }) -join [Environment]::NewLine
    if ($exitCode -ne 0) { throw "browser service header compatibility preflight failed: ${service}: $detail" }
    $state = $detail | ConvertFrom-Json -ErrorAction Stop
    $plans += [pscustomobject]@{ Path = $service; State = $state.state; Hash = $state.patchedSha256 }
  }
  foreach ($plan in $plans) {
    if ($VerifyOnly) {
      if ($plan.State -ne 'patched') { throw "missing custom-provider Chrome header compatibility patch: $($plan.Path)" }
      Write-Log "Chrome custom-provider header compatibility verified: $($plan.Path) sha256=$($plan.Hash)"
      continue
    }
    if ([string]::IsNullOrWhiteSpace($BackupRoot)) { throw 'header compatibility requires a backup root' }
    $oldPreference = $ErrorActionPreference
    try {
      $ErrorActionPreference = 'Continue'
      $output = @(& $NodePath $PatcherPath '--input' $plan.Path '--output' $plan.Path '--backup-root' $BackupRoot 2>&1)
      $exitCode = $LASTEXITCODE
    } finally { $ErrorActionPreference = $oldPreference }
    $detail = ($output | ForEach-Object { [string]$_ }) -join [Environment]::NewLine
    if ($exitCode -ne 0) { throw "browser service header compatibility apply failed: $detail" }
    $result = $detail | ConvertFrom-Json -ErrorAction Stop
    Write-Log "Chrome custom-provider header compatibility: $($result.state) path=$($plan.Path) sha256=$($result.sha256)"
    $result
  }
}

function Invoke-BrowserAccessibilityAssets {
  param(
    [string]$CodexHomeRoot,
    [string]$MarketplaceRoot,
    [string]$InstalledMarketplaceRoot,
    [object]$RuntimeInventory,
    [switch]$VerifyOnly
  )
  $options = @{
    codexHomeRoot = $CodexHomeRoot
    marketplaceRoot = $MarketplaceRoot
    installedMarketplaceRoot = $InstalledMarketplaceRoot
    verifyOnly = [bool]$VerifyOnly
    backupRoot = (Join-Path $CodexHomeRoot 'backups\browser-accessibility')
    runtime = @{
      referenceBin = (Split-Path -Parent $RuntimeInventory.ReferenceNodePath)
      bins = @(@($RuntimeInventory.AllowedCuaBinRoots) + @(Split-Path -Parent $RuntimeInventory.NodePath) |
        Where-Object { -not [string]::IsNullOrWhiteSpace($_) } | Select-Object -Unique)
    }
  }
  $oldPreference = $ErrorActionPreference
  $oldEncoding = $OutputEncoding
  try {
    $ErrorActionPreference = 'Continue'
    $OutputEncoding = [Text.UTF8Encoding]::new($false)
    $output = @($options | ConvertTo-Json -Depth 6 -Compress |
      & $RuntimeInventory.NodePath (Join-Path $PSScriptRoot 'repair-browser-accessibility-assets.cjs') 2>&1)
    $exitCode = $LASTEXITCODE
  } finally {
    $OutputEncoding = $oldEncoding
    $ErrorActionPreference = $oldPreference
  }
  $detail = ($output | ForEach-Object { [string]$_ }) -join [Environment]::NewLine
  if ($exitCode -ne 0) { throw "Browser accessibility asset check failed: $detail" }
  $results = $detail | ConvertFrom-Json
  if ($null -eq $results -or @($results).Count -eq 0) {
    Write-Log 'Browser AX assets not applicable: inspected package layout has no supported AX loader'
  }
  foreach ($result in $results) {
    Write-Log "Browser AX asset $($result.state): $($result.target) sha256=$($result.sha256) packaged-peer-recovery=$($result.sourceRecovered)"
  }
}

function Get-CuaRuntimeSystemProxy {
  $httpProxy = [Environment]::GetEnvironmentVariable('HTTP_PROXY', 'Process')
  $httpsProxy = [Environment]::GetEnvironmentVariable('HTTPS_PROXY', 'Process')
  if ($httpProxy -or $httpsProxy) {
    if (-not $httpProxy -or -not $httpsProxy) { throw 'Inherited HTTP_PROXY and HTTPS_PROXY must both be configured.' }
    foreach ($proxy in @($httpProxy, $httpsProxy)) {
      $uri = $null
      if ($proxy -notmatch '^http://(?:\[[0-9a-fA-F:.]+\]|[a-zA-Z0-9.-]+)(?::[0-9]+)?/?\z' -or
          -not [Uri]::TryCreate($proxy, [UriKind]::Absolute, [ref]$uri) -or
          $uri.Scheme -ne 'http' -or $uri.UserInfo -or $uri.AbsolutePath -ne '/' -or
          $uri.Query -or $uri.Fragment -or $uri.Port -lt 1 -or $uri.Port -gt 65535) {
        throw 'Inherited CUA proxies must be explicit HTTP URLs without credentials.'
      }
    }
    # Complete explicit environment settings need no Windows proxy fallback.
    return $null
  }
  $settings = Get-ItemProperty -LiteralPath 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings' -ErrorAction Stop
  if ($settings.AutoConfigURL) {
    $connections = Get-ItemProperty -LiteralPath 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Internet Settings\Connections' -ErrorAction SilentlyContinue
    $flags = $connections.DefaultConnectionSettings
    if (-not $flags -or $flags.Length -le 8 -or ($flags[8] -band 4)) {
      throw 'CUA runtime proxy repair does not support enabled or indeterminate PAC; configure an explicit HTTP system proxy first.'
    }
  }
  if ([int]$settings.ProxyEnable -ne 1) { return $null }
  $server = [string]$settings.ProxyServer
  if ([string]::IsNullOrWhiteSpace($server)) { throw 'Enabled system proxy has no explicit HTTP server.' }
  if ($server.Contains('=')) {
    $protocols = @{}
    foreach ($part in $server.Split(';')) {
      if ([string]::IsNullOrWhiteSpace($part)) { continue }
      $pair = $part.Split('=', 2)
      if ($pair.Count -ne 2 -or $protocols.ContainsKey($pair[0].Trim().ToLowerInvariant())) { throw 'Ambiguous system proxy map.' }
      $protocols[$pair[0].Trim().ToLowerInvariant()] = $pair[1].Trim()
    }
    $server = if ($protocols.ContainsKey('https')) { $protocols['https'] } elseif ($protocols.ContainsKey('http')) { $protocols['http'] } else { throw 'No HTTP/HTTPS proxy in the system proxy map.' }
  }
  if ($server -notmatch '^[A-Za-z][A-Za-z0-9+.-]*://') { $server = 'http://' + $server }
  return $server
}

function Get-CuaNodeEntryPath {
  param([object[]]$NodeArguments)
  for ($index = 0; $index -lt $NodeArguments.Count; $index++) {
    $argument = [string]$NodeArguments[$index]
    if ($argument -in @('--import', '--require', '-r')) {
      $index++
      if ($index -ge $NodeArguments.Count) { throw 'Missing Node preload argument.' }
      $preload = [string]$NodeArguments[$index]
      if ($preload.StartsWith('file:')) { $preload = ([uri]$preload).LocalPath }
      if (-not (Test-Path -LiteralPath $preload -PathType Leaf)) { throw 'CUA Node preload file is missing; its policy must be preserved.' }
      continue
    }
    if ($argument.StartsWith('-')) { throw 'Unsupported CUA Node launch option; no runtime file was changed.' }
    if ($index -ne $NodeArguments.Count - 1) { throw 'Ambiguous CUA Node entry arguments.' }
    return (Resolve-ExistingFileProviderPath $argument)
  }
  throw 'CUA Node launch entry is missing.'
}

function Invoke-CuaRuntimeProxyRepair {
  param([object]$RuntimeInventory, [string]$CodexHomeRoot, [switch]$VerifyOnly)
  if ($RuntimeInventory.Layout -eq 'package-backed') {
    Write-Log 'CUA runtime proxy overlay not applicable to the protected package-backed runtime; routing was not verified'
    return
  }
  $proxy = Get-CuaRuntimeSystemProxy
  $entries = @()
  foreach ($binRoot in @($RuntimeInventory.AllowedCuaBinRoots)) {
    $entry = Join-Path $binRoot 'node_modules\@oai\cua-repl\bin\cua-repl.mjs'
    if (Test-Path -LiteralPath $entry -PathType Leaf) { $entries += (Resolve-ExistingFileProviderPath $entry) }
  }
  $manifestRoot = Join-Path $CodexHomeRoot 'plugins\cache\openai-bundled\unified-computer-use'
  if (Test-Path -LiteralPath $manifestRoot -PathType Container) {
    foreach ($manifest in @(Get-ChildItem -LiteralPath $manifestRoot -Filter .mcp.json -Recurse -File)) {
      $server = (Get-Content -Raw -LiteralPath $manifest.FullName | ConvertFrom-Json).mcpServers.cua_repl
      if (-not $server -or $server.enabled -eq $false) { continue }
      $nodePath = [IO.Path]::GetFullPath([string]$server.command)
      $allowedNodes = @($RuntimeInventory.AllowedCuaBinRoots | ForEach-Object { Join-Path $_ 'node.exe' })
      # Old versioned manifests are not active targets for the current package.
      if ($allowedNodes -notcontains $nodePath) { continue }
      $activeEntry = Get-CuaNodeEntryPath @($server.args)
      if ($entries -notcontains $activeEntry) { throw 'The current CUA manifest points outside the package-matching runtime entries.' }
    }
  }
  if ($entries.Count -eq 0) { Write-Log 'CUA runtime proxy: not applicable to this runtime layout'; return }
  $patcher = Join-Path $PSScriptRoot 'patch-cua-runtime-proxy.cjs'
  foreach ($entry in @($entries | Select-Object -Unique)) {
    $request = @{ entryPath = $entry; proxyUrl = $proxy; verifyOnly = [bool]$VerifyOnly; backupRoot = (Join-Path $CodexHomeRoot 'backups\cua-runtime-proxy') }
    $oldPreference = $ErrorActionPreference
    $oldOutputEncoding = $OutputEncoding
    $oldConsoleOutputEncoding = [Console]::OutputEncoding
    try {
      $ErrorActionPreference = 'Continue'
      $OutputEncoding = [Text.UTF8Encoding]::new($false)
      [Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
      $output = @((ConvertTo-Json -InputObject $request -Compress) | & $RuntimeInventory.NodePath $patcher 2>&1)
      $exitCode = $LASTEXITCODE
    } finally {
      $OutputEncoding = $oldOutputEncoding
      [Console]::OutputEncoding = $oldConsoleOutputEncoding
      $ErrorActionPreference = $oldPreference
    }
    $detail = ($output | ForEach-Object { [string]$_ }) -join [Environment]::NewLine
    if ($exitCode -ne 0) { throw "CUA runtime proxy repair/verification failed: $detail" }
    $result = $detail | ConvertFrom-Json
    Write-Log "CUA runtime proxy: $($result.state) entry=$entry restartRequired=$($result.restartRequired)"
    if ($result.restartRequired) { Write-Log 'Restart Codex Desktop to load the changed CUA entry; static verification alone is not live browser acceptance.' }
  }
}

function Install-ComputerUse {
  $runtimeInventory = Get-CurrentCodexAppServerRuntimeInventory
  if ($runtimeInventory.Layout -eq 'package-backed') {
    throw 'Desktop switched to a package-backed runtime; rerun read-only verification instead of writing extracted caches.'
  }
  $codexHomeResolved = Resolve-OrCreateDirectory $CodexHome
  Repair-CodexExecutorRuntime $runtimeInventory $codexHomeResolved -SkipEnvironment:$SkipUserEnvironment | Out-Host
  $marketplaceRoot = Get-StableBundledMarketplaceRoot $codexHomeResolved
  $pluginSourceRoot = Join-Path $marketplaceRoot 'plugins\computer-use'
  $cacheRoot = Join-Path $codexHomeResolved 'plugins\cache\openai-bundled\computer-use'
  $latestPath = Join-Path $cacheRoot 'latest'

  Resolve-OrCreateDirectory $marketplaceRoot | Out-Null
  Resolve-OrCreateDirectory $cacheRoot | Out-Null
  Assert-UnderPath $pluginSourceRoot $marketplaceRoot
  Assert-UnderPath $latestPath $cacheRoot

  Remove-StaleChromeNativeHostEntries
  $installedMarketplaceRoot = Get-InstalledBundledMarketplaceRoot
  $trustedChromeBrowserClient = Get-InstalledChromeBrowserClientTrust $installedMarketplaceRoot
  Sync-BundledMarketplaceFromInstalledApp $marketplaceRoot $installedMarketplaceRoot
  Sync-ReservedBundledMarketplaceVersions $installedMarketplaceRoot
  Repair-ComputerUseNodeReplContext
  Patch-ChromeWindowsRegistryParsing (Join-Path $marketplaceRoot 'plugins\chrome') $trustedChromeBrowserClient
  Write-PluginTree $pluginSourceRoot
  Update-BundledMarketplaceManifest $marketplaceRoot
  Update-CodexConfig $marketplaceRoot
  Enable-UserEnvironment $marketplaceRoot

  $computerUseCacheRoot = Sync-OpenAiBundledPluginCache $installedMarketplaceRoot 'computer-use'
  Write-PluginTree $computerUseCacheRoot
  $browserCacheRoot = Sync-OpenAiBundledPluginCache $installedMarketplaceRoot 'browser'
  Stop-OpenAiBundledExtensionHosts @(
    (Join-Path $codexHomeResolved 'plugins\cache\openai-bundled\chrome'),
    (Join-Path (Split-Path -Parent $marketplaceRoot) 'openai-bundled-cache\chrome')
  )
  $chromeCacheRoot = Sync-OpenAiBundledPluginCache $installedMarketplaceRoot 'chrome'
  Patch-ChromeWindowsRegistryParsing $chromeCacheRoot $trustedChromeBrowserClient
  $sitesInstalled = Test-BundledMarketplacePluginInstalledWithCodexCli 'sites'
  if ($sitesInstalled -and (Test-BundledMarketplacePluginAvailable $installedMarketplaceRoot 'sites')) {
    $sitesCacheRoot = Sync-OpenAiBundledPluginCache $installedMarketplaceRoot 'sites'
    Write-Log "refreshed existing optional plugin cache: $sitesCacheRoot"
  }

  Invoke-CuaRuntimeProxyRepair $runtimeInventory $codexHomeResolved
  $entryInstructions = Repair-WindowsCuaEntryInstructions `
    -NodeModulesRoot (Join-Path (Split-Path -Parent $runtimeInventory.NodePath) 'node_modules') `
    -BackupRoot (Join-Path $codexHomeResolved 'backups\cua-instructions')
  Write-Log "Windows CUA entry instructions patch result: $entryInstructions"
  Invoke-ChromeOfficialManifestInstall $chromeCacheRoot $runtimeInventory
  Update-ChromeNativeHostV2State $chromeCacheRoot $runtimeInventory $codexHomeResolved

  # Desktop can reconcile the mutable mirror while caches are being copied.
  # Re-merge shipped descriptors immediately before final verification.
  Update-BundledMarketplaceManifest $marketplaceRoot
  Update-CodexConfig $marketplaceRoot

  # A cache plus a hand-written enabled entry is not an installed plugin to the
  # current CLI. Browser is part of this repair; unrelated optional plugins keep
  # their existing installed/enabled state.
  Assert-BundledMarketplacePluginInstalledWithCodexCli 'browser'
  # Desktop only rebuilds the native host when the chrome plugin resolves to
  # 'current'. A missing chrome plugin makes it take the delete branch instead.
  Assert-BundledMarketplacePluginInstalledWithCodexCli 'chrome'
  Update-CodexConfig $marketplaceRoot
  Sync-InstalledBundledPluginVersions $installedMarketplaceRoot

  $headerPatcher = Join-Path $PSScriptRoot 'patch-chrome-custom-provider-headers.cjs'
  $headerServices = @(Get-ChromeHeaderCompatibilityServicePaths $codexHomeResolved $marketplaceRoot $installedMarketplaceRoot `
    -NodePath $runtimeInventory.NodePath -PatcherPath $headerPatcher -RuntimeInventory $runtimeInventory)
  if ($headerServices.Count -gt 0) {
    Invoke-ChromeHeaderCompatibility -ServicePaths $headerServices -NodePath $runtimeInventory.NodePath `
      -PatcherPath $headerPatcher `
      -BackupRoot (Join-Path (Split-Path -Parent $marketplaceRoot) 'chrome-header-compat-backups') | Out-Null
  }

  Invoke-BrowserAccessibilityAssets $codexHomeResolved $marketplaceRoot $installedMarketplaceRoot $runtimeInventory

  Write-Log "installed marketplace plugin: $pluginSourceRoot"
  Write-Log "installed cached plugin: $computerUseCacheRoot"
  Write-Log "updated latest junction: $latestPath"
}

function Test-PackageBackedComputerUse {
  param([string]$CodexHomeResolved, [string]$InstalledMarketplaceRoot, [object]$RuntimeInventory)

  $cli = $RuntimeInventory.CodexCliPath
  $plugins = Get-BundledMarketplacePluginListWithCodexCli -CliPath $cli
  $cacheRoots = @{}
  foreach ($name in @('unified-computer-use', 'computer-use', 'browser', 'chrome')) {
    $source = Join-Path $InstalledMarketplaceRoot "plugins\$name"
    $version = Get-PluginVersion $source
    $enabled = @($plugins.installed | Where-Object {
      $_.pluginId -ceq "$name@openai-bundled" -and $_.installed -eq $true -and $_.enabled -eq $true -and $_.version -ceq $version
    })
    if ($enabled.Count -ne 1) { throw "Current package plugin is not installed and enabled: $name@$version" }
    $cacheRoots[$name] = Join-Path $CodexHomeResolved "plugins\cache\openai-bundled\$name\$version"
    $descriptor = '.codex-plugin\plugin.json'
    if (-not (Test-FilesMatchByContent (Join-Path $cacheRoots[$name] $descriptor) (Join-Path $source $descriptor))) {
      throw "Active plugin descriptor differs from the registered package: $name@$version"
    }
  }

  $serverPath = Join-Path $cacheRoots['unified-computer-use'] '.mcp.json'
  $server = (Get-Content -LiteralPath $serverPath -Encoding UTF8 -Raw | ConvertFrom-Json).mcpServers.cua_repl
  $services = [string]$server.env.NODE_REPL_TRUSTED_SERVICES | ConvertFrom-Json
  $modules = Join-Path $RuntimeInventory.CuaBinRoot 'node_modules'
  if ($server.enabled -ne $true -or 'js' -notin @($server.enabled_tools) -or 'js' -in @($server.disabled_tools) -or
      -not (Test-OrdinalStringArrayEqual -Actual @($server.args) -Expected @('--require-browser-access')) -or
      'computer' -notin @(([string]$server.env.CUA_REPL_ENABLED_SURFACES -split ',') | ForEach-Object { $_.Trim() }) -or
      $server.command -ine $RuntimeInventory.NodeReplPath -or $server.env.NODE_REPL_NODE_PATH -ine $RuntimeInventory.NodePath -or
      $server.env.CODEX_CLI_PATH -ine $cli -or $server.env.NODE_REPL_NODE_MODULE_DIRS -ine $modules -or
      $server.env.CODEX_HOME -ine $CodexHomeResolved -or
      $services.sky -cne '@oai/sky/service' -or $services.browser -cne '@oai/browser-desktop/service') {
    throw 'Materialized unified CUA manifest does not match the current package-backed runtime.'
  }
  $null = Repair-CodexExecutorRuntime $RuntimeInventory $CodexHomeResolved -VerifyOnly -SkipEnvironment:$SkipUserEnvironment

  $chromeRoot = $cacheRoots['chrome']
  Test-ChromeAppServerHostConfig $chromeRoot $RuntimeInventory
  $trust = Get-InstalledChromeBrowserClientTrust $InstalledMarketplaceRoot
  Assert-ChromeBrowserClientTrustedBytes (Join-Path $chromeRoot 'scripts\browser-client.mjs') $trust
  Test-DesktopChromeExtensionVisible (Join-Path $InstalledMarketplaceRoot 'plugins\chrome') $RuntimeInventory
  if ($VerifyAllBundledPluginsAvailable) {
    # In this layout the reserved Desktop mirror is the source the CLI loads.
    Test-AllBundledMarketplacePluginsAvailableWithCodexCli (Get-ReservedBundledMarketplaceRoot $CodexHomeResolved) $InstalledMarketplaceRoot -CliPath $cli
  }
  # This materialized command invokes node_repl directly, not the legacy
  # cua-repl.mjs launcher whose Windows documentation needs the overlay.
  Test-ComputerUseRuntimeImport (Join-Path $modules '@oai\sky') $cli -NodePath $RuntimeInventory.NodePath
  Write-Log 'package-backed Computer Use verification ok; protected runtime, registration and plugin states left unchanged'
}

function Test-ComputerUse {
  $codexHomeResolved = Resolve-ExistingDirectory $CodexHome
  $installedMarketplaceRoot = Get-InstalledBundledMarketplaceRoot
  $runtimeInventory = Get-CurrentCodexAppServerRuntimeInventory
  if ($runtimeInventory.Layout -eq 'package-backed') {
    Test-InstalledBundledPluginVersions $installedMarketplaceRoot -CliPath $runtimeInventory.CodexCliPath
    Test-PackageBackedComputerUse $codexHomeResolved $installedMarketplaceRoot $runtimeInventory
    return
  }
  Test-InstalledBundledPluginVersions $installedMarketplaceRoot
  $installedChromeRoot = Join-Path $installedMarketplaceRoot 'plugins\chrome'
  $installedChromeVersion = Get-PluginVersion $installedChromeRoot
  $installedChromeCacheRoot = Join-Path $codexHomeResolved "plugins\cache\openai-bundled\chrome\$installedChromeVersion"
  $null = Repair-CodexExecutorRuntime $runtimeInventory $codexHomeResolved -VerifyOnly -SkipEnvironment:$SkipUserEnvironment
  Invoke-CuaRuntimeProxyRepair $runtimeInventory $codexHomeResolved -VerifyOnly
  $headerMarketplaceRoot = Get-StableBundledMarketplaceRoot $codexHomeResolved
  Invoke-BrowserAccessibilityAssets $codexHomeResolved $headerMarketplaceRoot $installedMarketplaceRoot $runtimeInventory -VerifyOnly
  $headerPatcher = Join-Path $PSScriptRoot 'patch-chrome-custom-provider-headers.cjs'
  $headerServices = @(Get-ChromeHeaderCompatibilityServicePaths $codexHomeResolved $headerMarketplaceRoot $installedMarketplaceRoot `
    -NodePath $runtimeInventory.NodePath -PatcherPath $headerPatcher -RuntimeInventory $runtimeInventory)
  if ($headerServices.Count -gt 0) {
    Invoke-ChromeHeaderCompatibility -ServicePaths $headerServices -NodePath $runtimeInventory.NodePath `
      -PatcherPath $headerPatcher -VerifyOnly | Out-Null
  }
  $entryInstructions = Repair-WindowsCuaEntryInstructions `
    -NodeModulesRoot (Join-Path (Split-Path -Parent $runtimeInventory.NodePath) 'node_modules') -VerifyOnly
  Write-Log "Windows CUA entry instructions verification: $entryInstructions"
  Test-ChromeNativeMessagingManifest $installedChromeCacheRoot
  Test-ChromeAppServerHostConfig $installedChromeCacheRoot $runtimeInventory
  Test-ChromeNativeHostV2State $installedChromeCacheRoot $runtimeInventory $codexHomeResolved
  Test-DesktopChromeExtensionVisible $installedChromeCacheRoot $runtimeInventory
  Test-DesktopChromeNativeHostLifecycle
  if ($VerifyAllBundledPluginsAvailable) {
    $stableMarketplaceRoot = Get-StableBundledMarketplaceRoot $codexHomeResolved
    Test-AllBundledMarketplacePluginsAvailableWithCodexCli $stableMarketplaceRoot $installedMarketplaceRoot
  }
  $officialCacheLatest = Join-Path $codexHomeResolved 'plugins\cache\openai-bundled\computer-use\latest'
  $legacyLatestMarkers = @(
    (Join-Path $officialCacheLatest '.codex-plugin\plugin.json'),
    (Join-Path $officialCacheLatest 'node_modules\@oai\sky\package.json')
  )
  $hasLegacyLatestLayout = $true
  foreach ($marker in $legacyLatestMarkers) {
    if (-not (Test-Path -LiteralPath $marker -PathType Leaf)) {
      $hasLegacyLatestLayout = $false
      break
    }
  }
  if (-not $hasLegacyLatestLayout) {
    # Current Codex builds can install a lightweight versioned plugin cache and
    # keep @oai/sky in the independent cua_node runtime. In that supported
    # layout `latest` can be absent or stale and has no usable node_modules.
    Test-OfficialComputerUseCache $codexHomeResolved $installedMarketplaceRoot $runtimeInventory.CodexCliPath
    $marketplaceRoot = Get-StableBundledMarketplaceRoot $codexHomeResolved
    Test-NodeReplTrustedPathRepair `
      (Join-Path $codexHomeResolved 'config.toml') `
      $marketplaceRoot `
      $installedMarketplaceRoot `
      $codexHomeResolved
    Write-Log 'verification ok'
    return
  }

  $marketplaceRoot = Get-StableBundledMarketplaceRoot $codexHomeResolved
  $manifestPath = Join-Path $marketplaceRoot '.agents\plugins\marketplace.json'
  $cacheLatest = Join-Path $codexHomeResolved 'plugins\cache\openai-bundled\computer-use\latest'
  $browserPluginRoot = Join-Path $marketplaceRoot 'plugins\browser'
  $chromePluginRoot = Join-Path $marketplaceRoot 'plugins\chrome'
  $sitesPluginRoot = Join-Path $marketplaceRoot 'plugins\sites'
  $sitesInstalled = (Test-BundledMarketplacePluginAvailable $marketplaceRoot 'sites') -and
    (Test-BundledMarketplacePluginInstalledWithCodexCli 'sites')
  $browserVersion = Get-PluginVersion $browserPluginRoot
  $chromeVersion = Get-PluginVersion $chromePluginRoot
  $browserCacheLatest = Join-Path $codexHomeResolved 'plugins\cache\openai-bundled\browser\latest'
  $chromeCacheLatest = Join-Path $codexHomeResolved 'plugins\cache\openai-bundled\chrome\latest'
  $browserCacheVersionRoot = Join-Path $codexHomeResolved "plugins\cache\openai-bundled\browser\$browserVersion"
  $chromeCacheVersionRoot = Join-Path $codexHomeResolved "plugins\cache\openai-bundled\chrome\$chromeVersion"
  $sitesCacheLatest = $null
  $sitesCacheVersionRoot = $null
  if ($sitesInstalled) {
    $sitesVersion = Get-PluginVersion $sitesPluginRoot
    $sitesCacheLatest = Join-Path $codexHomeResolved 'plugins\cache\openai-bundled\sites\latest'
    $sitesCacheVersionRoot = Join-Path $codexHomeResolved "plugins\cache\openai-bundled\sites\$sitesVersion"
  }
  $chromeHostPath = Join-Path $chromeCacheVersionRoot 'extension-host\windows\x64\extension-host.exe'
  $marketplaceBrowserClientPath = Join-Path $chromePluginRoot 'scripts\browser-client.mjs'
  $cachedBrowserClientPath = Join-Path $chromeCacheVersionRoot 'scripts\browser-client.mjs'
  $computerUseClientPath = Join-Path $cacheLatest 'scripts\computer-use-client.mjs'
  $runtimeSkyRoot = Get-CuaSkyRuntimeRoot
  $computerUseBasePath = Join-Path $cacheLatest 'node_modules\@oai\sky\dist\project\cua\sky_js\src\targets\windows\internal\computer_use_client_base.js'
  $helperTransportPath = Join-Path $cacheLatest 'node_modules\@oai\sky\dist\project\cua\sky_js\src\targets\windows\internal\helper_transport.js'
  $required = @(
    $manifestPath,
    (Join-Path $marketplaceRoot 'plugins\computer-use\.codex-plugin\plugin.json'),
    (Join-Path $marketplaceRoot 'plugins\computer-use\scripts\computer-use-client.mjs'),
    (Join-Path $browserPluginRoot '.codex-plugin\plugin.json'),
    (Join-Path $chromePluginRoot '.codex-plugin\plugin.json'),
    (Join-Path $cacheLatest '.codex-plugin\plugin.json'),
    $computerUseClientPath,
    (Join-Path $browserCacheVersionRoot '.codex-plugin\plugin.json'),
    (Join-Path $chromeCacheVersionRoot '.codex-plugin\plugin.json'),
    $chromeHostPath,
    $marketplaceBrowserClientPath,
    $cachedBrowserClientPath,
    (Join-Path $cacheLatest 'node_modules\@oai\sky\package.json'),
    (Join-Path $cacheLatest 'node_modules\@oai\sky\bin\windows\codex-computer-use.exe'),
    $computerUseBasePath,
    $helperTransportPath
  )
  if ($sitesInstalled) {
    $required += @(
      (Join-Path $sitesPluginRoot '.codex-plugin\plugin.json'),
      (Join-Path $sitesCacheVersionRoot '.codex-plugin\plugin.json'),
      $sitesCacheLatest
    )
  }

  foreach ($path in $required) {
    if (-not (Test-Path -LiteralPath $path)) {
      throw "missing required Computer Use path: $path"
    }
  }

  $trustedChromeBrowserClient = Get-InstalledChromeBrowserClientTrust $installedMarketplaceRoot
  foreach ($browserClientPath in @($marketplaceBrowserClientPath, $cachedBrowserClientPath)) {
    Assert-ChromeBrowserClientTrustedBytes $browserClientPath $trustedChromeBrowserClient
  }

  $cachedChromeScriptRoot = Join-Path $chromeCacheVersionRoot 'scripts'
  $chromeParserChecks = @(
    [pscustomobject]@{ Path = (Join-Path $cachedChromeScriptRoot 'open-chrome-window.js'); Marker = 'valueName == null || match[1] === label' },
    [pscustomobject]@{ Path = (Join-Path $cachedChromeScriptRoot 'installed-browsers.js'); Marker = 'valueName == null || match[1] === label' },
    [pscustomobject]@{ Path = (Join-Path $cachedChromeScriptRoot 'check-native-host-manifest.js'); Marker = 'valueName === "(Default)" || match[1] === valueName' }
  )
  foreach ($check in $chromeParserChecks) {
    if (-not (Test-Path -LiteralPath $check.Path -PathType Leaf)) {
      throw "missing Chrome registry helper: $($check.Path)"
    }
    $content = [System.IO.File]::ReadAllText($check.Path, [System.Text.UTF8Encoding]::new($false))
    if (-not $content.Contains($check.Marker)) {
      throw "Chrome localized registry parsing patch is missing: $($check.Path)"
    }
  }

  $latestPathsToCheck = @($cacheLatest)
  foreach ($optionalLatestPath in @($browserCacheLatest, $chromeCacheLatest)) {
    if (Test-Path -LiteralPath $optionalLatestPath) {
      $latestPathsToCheck += $optionalLatestPath
    } else {
      Write-Log "bundled plugin latest junction not present; verified versioned cache fallback: $optionalLatestPath"
    }
  }
  if ($sitesInstalled) {
    $latestPathsToCheck += $sitesCacheLatest
  }

  foreach ($latestPath in $latestPathsToCheck) {
    $item = Get-Item -LiteralPath $latestPath -Force
    if (($item.Attributes -band [System.IO.FileAttributes]::ReparsePoint) -eq 0) {
      throw "bundled plugin latest path is not a junction: $latestPath"
    }
    $target = [string]($item.Target -join ';')
    if ($target.StartsWith($marketplaceRoot, [System.StringComparison]::OrdinalIgnoreCase)) {
      throw "bundled plugin latest junction points at mutable marketplace mirror: $latestPath -> $target"
    }
  }

  $manifest = Get-Content -Raw -LiteralPath $manifestPath | ConvertFrom-Json
  $entry = @($manifest.plugins | Where-Object { $_.name -eq 'computer-use' }) | Select-Object -First 1
  if (-not $entry) {
    throw 'computer-use is missing from openai-bundled marketplace manifest'
  }
  if ($entry.source.source -ne 'local' -or $entry.source.path -ne './plugins/computer-use') {
    throw 'computer-use marketplace entry does not point to ./plugins/computer-use'
  }

  Test-BundledMarketplaceMirror $marketplaceRoot
  Test-ComputerUseSkillDocumentation (Join-Path $marketplaceRoot 'plugins\computer-use\skills\computer-use\SKILL.md') $runtimeSkyRoot
  Test-ComputerUseSkillDocumentation (Join-Path $cacheLatest 'skills\computer-use\SKILL.md') $runtimeSkyRoot

  $userEnv = [Environment]::GetEnvironmentVariable('CODEX_ELECTRON_ENABLE_WINDOWS_COMPUTER_USE', 'User')
  if ($userEnv -ne '1') {
    throw 'CODEX_ELECTRON_ENABLE_WINDOWS_COMPUTER_USE is not enabled for the current user'
  }

  $detectedChromeUserDataDirectory = Get-ChromeUserDataDirectoryOverride
  if (-not $detectedChromeUserDataDirectory) {
    throw 'Chrome user data directory could not be detected'
  }
  $userChromeUserDataDirectory = [Environment]::GetEnvironmentVariable('CODEX_CHROME_USER_DATA_DIR', 'User')
  if ($userChromeUserDataDirectory -ine $detectedChromeUserDataDirectory) {
    throw "CODEX_CHROME_USER_DATA_DIR does not match the detected Chrome profile root: $detectedChromeUserDataDirectory"
  }
  Test-DesktopChromeExtensionVisible $chromeCacheVersionRoot $runtimeInventory
  Test-DesktopChromeNativeHostLifecycle

  Test-CodexConfig (Join-Path $codexHomeResolved 'config.toml') $marketplaceRoot
  Test-NodeReplTrustedPathRepair `
    (Join-Path $codexHomeResolved 'config.toml') `
    $marketplaceRoot `
    $installedMarketplaceRoot `
    $codexHomeResolved
  Test-ComputerUseClientImport $computerUseClientPath
  Test-HelperTransport $helperTransportPath
  Test-ComputerUseNodeReplContextPatch $helperTransportPath
  Write-Log 'verification ok'
}

if ($OnlyExecutorRuntime) {
  $runtimeInventory = Get-CurrentCodexAppServerRuntimeInventory
  Repair-CodexExecutorRuntime $runtimeInventory $CodexHome -VerifyOnly:$StrictVerifyOnly -SkipEnvironment:$SkipUserEnvironment | Out-Host
  exit 0
}

if ($OnlyRuntimeProxy) {
  $runtimeInventory = Get-CurrentCodexAppServerRuntimeInventory
  Invoke-CuaRuntimeProxyRepair $runtimeInventory $CodexHome -VerifyOnly:$StrictVerifyOnly
  exit 0
}

if ($StrictVerifyOnly) {
  Test-ComputerUse
  exit 0
}

# A package-backed session is managed by Desktop, not by the extracted-runtime
# repair workflow. A failed verification must not turn into legacy cache writes.
$selectedRuntime = Get-CurrentCodexAppServerRuntimeInventory
if ($selectedRuntime.Layout -eq 'package-backed') {
  Test-ComputerUse
  exit 0
}

if ($VerifyOnly) {
  try {
    Test-ComputerUse
    exit 0
  } catch {
    Write-Log "verification failed: $($_.Exception.Message)"
    Write-Log 'repairing local Computer Use plugin and retrying verification'
    Install-ComputerUse
    Test-ComputerUse
    exit 0
  }
}

Install-ComputerUse
try {
  Test-ComputerUse
} catch {
  # The install path can leave a freshly rebuilt plugin-cache path temporarily
  # unavailable to the immediate verification pass. -VerifyOnly already
  # repairs and retries once; install mode must not be the strictly weaker
  # path, because the orchestrator runs install mode first.
  Write-Log "verification after install failed: $($_.Exception.Message)"
  Write-Log 'repairing local Computer Use plugin and retrying verification'
  Install-ComputerUse
  Test-ComputerUse
}
