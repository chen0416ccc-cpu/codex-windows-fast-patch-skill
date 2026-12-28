<div align="center">

<img src="assets/readme-mark.png" width="104" height="104" alt="">

<h1>Codex Windows Fast Patch Skill</h1>

<p>Ask your AI assistant to fix the model list, browser access, Computer Use, and other features that stop working after a Codex Desktop update on Windows.</p>

<p>
  <img src="https://img.shields.io/badge/Windows-0078D4?style=flat-square" alt="Windows">
  <img src="https://img.shields.io/badge/Agent%20Skills-2563EB?style=flat-square" alt="Agent Skills">
  <img src="https://img.shields.io/badge/PowerShell-475569?style=flat-square" alt="PowerShell">
</p>

<p><a href="README.md">中文</a> &nbsp;/&nbsp; <strong>English</strong></p>

<p>
  <a href="#what-it-repairs">Features</a> &nbsp;·&nbsp;
  <a href="#install">Install</a> &nbsp;·&nbsp;
  <a href="#use">Use</a> &nbsp;·&nbsp;
  <a href="#update">Update</a> &nbsp;·&nbsp;
  <a href="#which-repairs-reinstall-codex">Reinstallation</a> &nbsp;·&nbsp;
  <a href="#more-help">More help</a>
</p>

</div>

This **Agent Skill** is maintained by the community.

> [!WARNING]
> **Windows only. Some repairs reinstall Codex.** The app will close, which may interrupt your chat. Once installation finishes, reopen Codex, return to the original repair chat, and send “continue” to pick up where you left off. See [which repairs reinstall Codex](#which-repairs-reinstall-codex).

## What it repairs

| Problem | What the skill can do |
| --- | --- |
| **Missing models or speed controls** | Add the models you want to the list and restore Fast Mode, the Power slider, and the Ultra toggle. |
| **Interface or plugin issues** | Force the interface to use Chinese, restore missing options such as Goal, and fix the plugin marketplace and install buttons. |
| **Browser issues** | Restore the built-in browser and Chrome control, and fix certain sign-in errors when using a custom provider. |
| **Computer Use issues** | Fix Computer Use / Any App, keep control of the same window across actions, and resolve some Windows 10 screenshot issues. |
| **Phone remote control** | Restore the remote control option and QR code, fix pairing and expired-version errors, and get built-in remote control working with a third-party API login. |
| **[Switching providers](#switching-providers-and-unifying-history)** | Add a sidebar shortcut to switch the default provider with one click, without restarting Codex. |
| **Chat issues** | Fix `inputSchema` errors in new chats, restore missing working directories after recovery, and make old chats visible and usable again after switching providers. |
| **Settings and backups** | Back up and restore settings, skills, and marketplaces. |

Phone remote control is optional. Standard repairs don't enable it automatically.

## Install

You'll need Codex Desktop for Windows, Git, and an AI assistant that supports Agent Skills. Run these commands in PowerShell.

```powershell
$SkillRoot = "$env:USERPROFILE\.codex\skills\codex-windows-fast-patch"
git clone https://github.com/chen0416ccc-cpu/codex-windows-fast-patch-skill.git $SkillRoot
```

This installs only the skill. Restart your AI assistant so it can load the skill.

For Claude Code, set `$SkillRoot` to `$env:USERPROFILE\.claude\skills\codex-windows-fast-patch`. For other clients, use the client's skills directory. Keep `$SkillRoot` set to the actual installation path for the commands below. If the skill is already installed, skip cloning and go to the update instructions.

## Use

**Once the skill is installed, describe the problem to your AI assistant.** Replace the text in brackets with your request.

```text
Use codex-windows-fast-patch to check and fix this issue after my Codex update.
[Describe the problem or the feature you want to fix or add.]
Keep my settings and chats. Verify the results in the background and clean up temporary files.
```

**Ask for phone remote control separately if you need it.**

```text
Use codex-windows-fast-patch to fix remote control from my phone.
Keep my third-party API settings, current sign-in, and chat history.
```

## Update

Each time your AI assistant uses the skill, it checks the installed version against GitHub and automatically updates it if a newer version is available.

```powershell
$update = Join-Path $SkillRoot 'scripts\update-skill-from-github.ps1'
$check = & $update -SkillRoot $SkillRoot
$check | Select-Object Status, Source, Branch, Installed, Main, CleanMatch, Reason
```

If you use a fork, check both your fork and this project's `main` branch for updates. See the [remote review and publication guide](references/remote-review-and-publication.md).

This updates the skill only. Your Codex Desktop version stays the same. You don't need to maintain a repository, push branches, or submit pull requests (PRs) to install or update the skill or repair your own PC.

The agent reports the local repair results and what it could verify. The [PR contribution rules](AGENTS.md#human-directed-pr-contributions) apply only if a user explicitly asks the agent to prepare, submit, or revise a PR for this project. In that case, the agent verifies and publishes changes only as requested.

## Switching providers and unifying history

| What you want to do | Where to go | When it takes effect |
| --- | --- | --- |
| Have all chats follow the default provider when you change it | Bottom left of the sidebar → `统一使用默认提供商` (Use the default provider for all chats) | Loaded chats switch immediately if idle. Active chats switch when the task finishes. Other chats switch the next time you use them. |
| Set a side chat to follow its parent chat, use the default provider, or use a specific provider | Right-click the side chat's tab, summary entry, or pinned sidebar entry → `会话提供商` (Chat provider) | New side chats inherit the setting. Manual changes apply immediately or, if the chat is busy, after the current turn. |
| Choose a provider for just one chat | Right-click the chat in the sidebar or open its title menu → `会话提供商` (Chat provider) | Immediately, or after the current turn if the chat is busy. |
| Set a provider's context window | Click the sliders next to the provider in the chat provider menu, default provider menu, or quick switcher in Settings. | When you create a chat or next send a message in an idle saved chat. |
| Use the same window for one model across providers | In the sidebar footer, open `模型上下文设置` (Model context settings), turn on `启用模型特调` (Enable model overrides), and search by name or ID. | Only models with saved overrides change. Turning the switch off restores provider settings and keeps the saved values. |
| Apply the same provider to all existing chats, including archived ones, just once | Standalone script `sync-codex-provider-history.ps1` | Run it after closing any apps that write to your chat history. |

**Before switching, make sure you trust the new provider and that it supports your selected model.** Resuming a chat sends the new provider the earlier messages and project context needed for that conversation. Check the provider ID even if the names match.

### Install the quick provider switcher

Send this to your AI assistant.

```text
Use codex-windows-fast-patch to install the provider switcher for chats.
```

This is an optional patch for Codex Desktop. Standard repairs don't install it automatically.

### Set context windows and compaction thresholds

Click the sliders to open settings or the provider name to switch providers. In native Windows menus, use the `提供商上下文设置` (Provider context settings) submenu. Each chat and side chat uses its own model and provider to determine the window.

Model overrides are off by default and independent of the switch that makes chats follow the default provider. When enabled, **a model override takes precedence over the provider's setting**. If neither is set, Codex uses the original configuration. For example, if provider A uses 64K and B uses 512K, a model with a 128K override uses 128K on both. Turn off overrides and that model uses 64K on A and 512K on B.

Choose a preset or enter a token count. 1K means 1,000 tokens. The compaction threshold defaults to 85% of the window. You can enter a positive integer below the window size instead. Saving leaves active work uninterrupted. Model and service limits still apply. Increasing the window cannot recover compacted history. [When changes take effect and what to expect](references/provider-workflows.md#context-settings)

### Automatic cleanup

After a successful dry run, the provider patch removes its temporary folder. After installation, the script verifies the target version, desktop window, core processes, and saved installation records before deleting the build folder, signed installer, and rollback package for that run. A full repair that excludes phone remote control also removes its build files once verification passes.

Logs and provider patch snapshots are kept by default. To check the cleanup result, look for `cleanup` in the provider patch installation record or `cleanupStatus` in the full repair record. If the repair fails, rolls back, or can't be fully verified, the files are kept. [See what gets removed](references/deployment-and-cleanup.md)

### Use one provider for all chats without installing the patch

Send this to your AI assistant.

```text
Use codex-windows-fast-patch to make all my existing chats work with my current provider.
```

## Which repairs reinstall Codex?

Whether Codex needs to be reinstalled depends on the cause of the problem.

| Repair | What usually happens |
| --- | --- |
| Provider switching for chats (`-OnlyProviderRouting`) | Adding the controls for the first time requires patching and reinstalling Codex. After that, you can switch providers without reinstalling. |
| Fast Mode, Power, Ultra, or models hidden by the app's filters | The skill patches and reinstalls Codex. |
| Forcing the interface to use Chinese or restoring missing or broken controls for Goal, plugins, the browser, or Any App | The skill patches and reinstalls Codex. |
| Phone remote control, pairing, version issues, or `inputSchema` errors in new chats | Codex is reinstalled if the desktop app or a native component needs to change. |
| Chrome or Computer Use caches, runtime paths, marketplace settings, and supported Chrome sign-in errors | Usually fixed locally without reinstalling Codex. |
| Adding missing models to the catalog, using one provider for all chats, recovering missing chat history, or restoring missing working directories | Usually fixed by updating settings or data without reinstalling Codex. |

If the browser isn't working or a model is missing, the problem may be as simple as a cache or settings issue. Let the assistant check the cause first.

## More help

| Topic | Guide |
| --- | --- |
| Full workflow, parameters, and backups | [SKILL.md](SKILL.md) for agents and maintainers |
| Model, browser, plugin, or installation problems | [Troubleshooting](references/restriction-debug-cases.md) |
| Missing dots option, account requirements, and cloud access | [Read-only dots diagnostics](references/dots-diagnostics.md). These checks don't grant cloud access. |
| Phone remote control, authorization, pairing, and API issues | [Phone remote control troubleshooting](references/remote-control-debug-cases.md) |
| Supported Windows 10 versions and screenshot tests | [Windows 10 screenshot compatibility](references/win10-computer-use-screenshot-backend.md) |
| Investigating and verifying Windows 10 screenshot issues on a Windows 11 PC | [Windows 10 guest and standalone test tools](references/win10-validation-on-win11.md) |

Still having trouble? [Open an issue](https://github.com/chen0416ccc-cpu/codex-windows-fast-patch-skill/issues/new) with your Windows and Codex versions, a description of the problem, and logs with sensitive information removed. Don't upload `auth.json`, API keys, OAuth tokens, or browser profiles. See [SECURITY.md](SECURITY.md) for guidance on handling sensitive information.

<p align="center">Thanks to the <a href="https://linux.do/">LinuxDo community</a> for the discussion and feedback.</p>
