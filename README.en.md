<div align="center">

<img src="assets/readme-mark.png" width="104" height="104" alt="">

<h1>Codex Windows Fast Patch Skill</h1>

<p>Let an AI assistant repair model lists, browser access, computer control, and other features that stop working after Windows Codex Desktop updates.</p>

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

This community-maintained **Agent Skill** uses verified builds as working examples. On a newer release the agent should [adapt the repair locally](references/local-adaptation.md), compare the shipped modules, test the changes and rerun the preview. No maintainer release or public contribution is required. If evidence is insufficient, preserve the original and identify the specific obstacle.

The one-click repair preserves the runtime launcher when valid `HTTP_PROXY` and `HTTPS_PROXY` values are already inherited. Otherwise, it includes CUA browser proxy recovery using the explicit Windows HTTP system proxy, with original-byte backups and reapplication after proxy changes. Restart Codex after a write and verify Chrome and the in-app browser separately. Run `scripts/install-computer-use-local.ps1 -OnlyRuntimeProxy` for only this repair; add `-StrictVerifyOnly` for read-only checks. PAC, authenticated and non-HTTP fallback proxies are unsupported.

> [!WARNING]
> **Windows only. Some repairs include reinstalling Codex.** The app will close and the current conversation may be interrupted. After installation, reopen Codex, return to the original repair conversation, and send "continue" to resume. See the [reinstallation details](#which-repairs-reinstall-codex).

## What it repairs

| Problem | Coverage |
| --- | --- |
| **Missing models or speed controls** | Fast Mode, hidden existing model entries, the Power slider, and the Ultra toggle |
| **UI or plugin issues** | Language resets, missing Goal entries, unavailable marketplaces or install buttons, and client-filtered Image-guided Assets |
| **Unavailable browser access** | In-app browser, Chrome control, and specific authentication-dependency errors with custom providers |
| **Computer-control failures** | Computer Use / Any App, cross-call window operations, and some Windows 10 screenshot failures |
| **Broken phone remote control** | Missing entry points, QR codes, pairing, or expired-version errors while retaining third-party API use |
| **[Conversation provider switching](#switching-providers-and-unifying-history)** | Switch the default provider from the sidebar, let existing chats follow it, or pin a provider to one chat |
| **Conversation failures** | New-chat `inputSchema` errors, history hidden after provider changes, and missing working directories after recovery |
| **Configuration management** | Configuration, skill, and marketplace backup/restore |

Phone remote control is optional. An ordinary repair does not enable it automatically.

Compatibility depends on the installed version and file contents; do not apply an old patch to an unknown version. Your provider must actually supply the requested models; this project provides no model API or quota. History recovery requires the local history data to still exist, and recreating a missing directory does not recover deleted project files.

## Install

You need Windows Codex Desktop, Git, and an AI assistant that supports Agent Skills. Run in PowerShell:

```powershell
$SkillRoot = "$env:USERPROFILE\.codex\skills\codex-windows-fast-patch"
git clone https://github.com/chen0416ccc-cpu/codex-windows-fast-patch-skill.git $SkillRoot
```

This installs only the skill; it does not reinstall Codex. Restart the AI assistant afterwards so it loads the skill.

For Claude Code, change the destination to `$env:USERPROFILE\.claude\skills\codex-windows-fast-patch`; other clients use their own skills directories. In the commands below, `$SkillRoot` must point to your actual installation. If already installed, use the update instructions instead of cloning again.

## Use

**Describe the problem to your AI assistant, for example:**

```text
Use codex-windows-fast-patch to inspect and repair the model-list,
browser, and computer-control issues after my Codex update. Preserve my
configuration and conversations, run background verification, and clean up temporary files.
```

Verification defaults to background read-only checks. It does not automatically open Calculator or another test app, change native-window focus, or inject mouse/keyboard input. Runtime, plugin, and window-enumeration results are reported separately. Live native screenshot/input tests run only when explicitly requested or authorized, and untested operations are identified as such.

External-browser extension verification accepts Chrome or Edge. For an Edge-only installation, the official diagnostic checks Edge's own profile root; installing the extension in Chrome or mapping one browser's user directory to another is unnecessary. Actual page access still requires separate verification.

**Request phone remote control separately:**

```text
Use codex-windows-fast-patch to repair phone remote control while keeping
my third-party API configuration, existing login, and conversation history.
```

### Check and recover after an update

For Desktop 26.1027's missing or inert phone Settings entry, the phone script's
`-OnlySettingsEntry -DryRun` mode repairs only paired visibility/routing gates.
It preserves auth/access checks and React hooks. It does not port isolated OAuth
or native connection support and is not QR/phone pairing acceptance. See
[phone diagnostics](references/remote-control-debug-cases.md).
The separately pinned [0.166 native isolated-remote repair](references/remote-control-native-local-261027.md)
has user-confirmed phone acceptance for that exact deployed version pair,
with system-proxy and cleanup boundaries documented. It does not enable the
legacy full-phone workflow automatically or imply independently captured
phone-message round-trip/model-request URL evidence.

The repository includes a reusable entry point instead of a script copied from a repair chat:

```powershell
& "$SkillRoot\scripts\codex-after-update.ps1"
& "$SkillRoot\scripts\codex-after-update.ps1" -CheckApp
& "$SkillRoot\scripts\codex-after-update.ps1" -RepairPlugins -RepairApp
```

The first command checks the current package transaction, live model catalog and plugin/runtime contracts. A package without its own accepted checkpoint returns `app-check-needed`; passing plugin checks does not establish that app patches survived. `-CheckApp` also runs the full package dry run, checking locale, plugins, browser/Computer Use, Fast and Ultra paths, then removes its temporary package copy. Use `-CheckRoot 'D:\CodexChecks'` to select a temporary directory with enough free space.

The third command explicitly repairs plugins and dispatches the recoverable full non-phone installer only when a compatible dry run establishes missing patches. Deployment requests normal UAC and restarts Desktop. A pending installed target resumes acceptance instead of redeploying; running or unknown installer state blocks another launch.

Model visibility overrides default to the active provider's visible `model/list` entries plus its selected default, preserving the catalog's reasoning/service tiers. Supply `-CustomModels @('your-model-a','your-model-b')` to override this list; it never creates model or speed capabilities. The recoverable launcher also resolves live defaults and stops on probe failure instead of silently falling back to an old hard-coded list.

The entry point emits a JSON status. `-ReportPath '<new-report-path>.json'` saves it without overwriting existing files. `-WhatIf` permits diagnostics, but does not repair plugins, dispatch an installer or save a report. Full bundle inspection uses temporary disk space and does not modify the installed application. No scheduled task, monitor or automatic restart is registered. Store updates can still replace patched files; this workflow detects and restores supported paths after an update, and rejects unknown layouts before installation. It cannot guarantee compatibility with arbitrary future releases. See [post-update verification](references/post-update-verification.md).

<details>
<summary><strong>Does Chrome require another login?</strong></summary>

For a provider explicitly configured with `requires_openai_auth=false`, the skill can repair the `Codex auth token is unavailable` error on specifically supported versions, keeping agent request headers enabled without borrowing phone credentials. This is not a general bypass for authentication failures. See the [Chrome compatibility conditions](references/restriction-debug-cases.md#chrome-custom-provider-request-header-authentication-dependency).

</details>

## Update

On first use and every new invocation the agent checks the loaded skill against GitHub `main` and reports both revisions and the result in chat. A fresh clone usually already matches. There is no background job. A resumed installer keeps its pinned files. To check manually, run the following in PowerShell.

```powershell
$update = Join-Path $SkillRoot 'scripts\update-skill-from-github.ps1'
$check = & $update -SkillRoot $SkillRoot
$check | Select-Object Status, Source, Branch, Installed, Main, CleanMatch, Reason
```

For `review-main`, inspect `git -C $SkillRoot diff $check.Before $check.Main` before running `& $update -SkillRoot $SkillRoot -ReviewedMain $check.Main`. The agent automatically reviews, rechecks, fast-forwards and reloads a clean direct clone of `main`. It preserves private branches, pinned releases and edits. If Git fetch fails, a read-only GitHub API check can compare revisions but cannot install an update. Use `-Offline` to skip remote skill checks. Direct calls to `codex-after-update.ps1` report `skillUpdate` without changing the running scripts.

If you already use a fork, also compare this project's `main`; checking only the fork does not establish freshness. For non-Git installations, verify the recorded source and version, preserve local changes, and use a persistent source checkout when source comparison is needed. Ordinary diagnosis does not require users to create a repository. See the [remote review and publication workflow](references/remote-review-and-publication.md).

This updates the repair tool, not Codex Desktop. Ordinary installation, update and local repair do not require users to maintain the repository, push branches or submit PRs. Apply the [PR contribution rules](AGENTS.md#human-directed-pr-contributions) only when a human explicitly asks an agent to prepare, submit or revise a PR to this project, then validate and publish within the requested scope. Without a contribution request, report only the local repair outcome and verification limits.

## Switching providers and unifying history

| Goal | Entry point | When it takes effect |
| --- | --- | --- |
| Follow the default provider in existing chats | Bottom-left sidebar menu → `统一使用默认提供商` | Immediately for loaded idle chats, after the current turn for busy chats, on next use for unloaded history |
| Follow the parent or choose a separate provider for a side chat | Right-click the tab, summary row or pinned sidebar entry → 会话提供商 | On creation or selection, after the current turn if busy |
| Select a provider for one conversation | Sidebar context menu or title menu → 会话提供商 | On selection, after the current turn if busy |
| Align all current history including archives once | Standalone `sync-codex-provider-history.ps1` | Offline bulk update |

**Check trust and model compatibility before switching.** Future turns may send earlier messages and project context to the new provider. Verify IDs even if the names match.

### Switch providers for conversations

You can ask your agent to install the controls with this prompt.

```text
Use codex-windows-fast-patch to install conversation provider switching.
Keep my conversations and provider settings. Let me switch the default
from the sidebar and choose a different provider for an individual chat.
```

This client patch is optional. Regular repairs leave it out. To install manually, preview the change with the first command. Run the second after authorizing backup, signing, installation and restart.

```powershell
powershell -NoProfile -ExecutionPolicy RemoteSigned -File "$SkillRoot\scripts\start-provider-routing-repair.ps1"
powershell -NoProfile -ExecutionPolicy RemoteSigned -File "$SkillRoot\scripts\start-provider-routing-repair.ps1" -Install
```

Reviewed Windows x64 builds include `26.1215.5372`, `8310` and `9514` and known earlier patches that recover to those originals. The dedicated `-OnlyProviderRouting` path verifies six modules across both ASARs, the tab strip and package build. An exact match skips installation. Compare and validate new builds locally before writing. Keep mixed or unidentified inputs out of deployment.

When both a full non-phone repair and provider switching are requested, follow the [combined workflow](references/local-adaptation.md#combined-repair) with `-WithProviderRouting`. It previews and verifies both changes in a single candidate. This switch defaults off. Local plugin repair alone needs no Desktop reinstall.

If a failed conversation cannot switch providers, see the [troubleshooting guide in Chinese](references/provider-routing-troubleshooting.md) and its read-only diagnostic script. The client checks that the last turn has ended before reloading a failed conversation. Check the reason and select 点击重试 to retry the switch. The menu never resends a message. Check model compatibility and the current binding before retrying a message once.

Use 64-bit Windows PowerShell 5.1, Node.js with `node:sqlite` support and Python 3.11 or newer. If the Windows SDK packaging tools are missing, add `-InstallPrerequisites` after approving the download. Each machine builds its own update and recovery packages. First use may create and trust a local code signing certificate. Approve the Windows administrator prompt. After saving the configuration and SQLite index backups, an independent installer updates and restarts Desktop. If deployment or startup validation fails, it checks the original installation or attempts recovery. Read `run-id.txt` in the printed run directory to find the subdirectory with `status.json`, `install.log` and `result.md`. Keep all local backups, signing material and packages private.

### Automatic cleanup

A successful provider preview removes its own scratch directory. After installation, the target version, window, core process and saved result must agree before removal of the staging files and signed update and recovery packages. Accepted full non-phone repairs also clean their own build. Logs and private provider snapshots remain by default. Check `cleanup` (provider) or `cleanupStatus` (full repair) separately. Failed or recovered runs retain their materials.

Use `-KeepArtifacts` to keep the packages for inspection or rollback. Only provider installation accepts `-Install -RemoveRunBackup` to also discard that run's private snapshot after success. These options conflict. Removed packages and snapshots cannot be used for rollback. [Cleanup details](references/deployment-and-cleanup.md)

- Click the name at the bottom left of the sidebar and open 默认提供商 to switch. The unified mode switch is immediately below it. The submenu also offers help and a confirmed restore action.
- The same controls remain under Settings → Model providers and gateways → 会话提供商. 统一使用默认提供商 starts off. When enabled, ordinary conversations follow the default unless they have an individual override. Loaded idle conversations switch immediately. Running tasks keep their current provider and switch automatically to the latest selection when finished. Unloaded history follows on next use. Turning it off restores the original provider for each unpinned conversation.
- 快速切换默认提供商 is always visible. A selection applies immediately through modelProvider/default/set. With unification off it affects new chats and side chats explicitly following the default. The selector shows the hostname and, when necessary, the ID. Search by name, host or ID when there are more than five providers. When the settings panel is near the bottom of a short window, the list opens upward and keeps excess entries scrollable inside the viewport. Hover over or click a circled question mark for help. Switching between existing local providers from the native three-dot menu needs no restart once both configuration and the active default have been verified. Follow native prompts for gateway edits, authentication changes or inconclusive checks.
- Right-click the conversation or open its title menu. Hover over 会话提供商 or press Right to open the submenu. The menu shows 切换中 until the new binding is verified, then displays a check mark. You can change your selection while 任务结束后切换 is shown. Use 立即切换 to apply an older saved rule or switch an unloaded conversation before sending a message. Select a provider to pin it for this conversation across mode changes. Escape dismisses without changing anything. The first row clears a pin, following the default when unified and the original provider otherwise. 固定到原提供商 keeps the original even when unified. Switching may share conversation history and project context with the new provider.
- **Saved side chats follow the parent conversation by default.** Open 会话提供商 from the tab, summary row or pinned sidebar entry. If the parent is pinned to B and the default changes from A to C, 跟随主会话 keeps using B and 跟随默认提供商 switches from A to C. Choosing a provider directly pins only this side chat. These choices remain effective with unification turned off. All three menus share one rule. Check that the selected model works with the target provider.
- `恢复原有绑定` turns off follow and clears all overrides. Loaded idle chats revert immediately, busy ones after the current turn, and unloaded ones on next use. Side chats follow their parent again and the global default stays unchanged. Keep `<CODEX_HOME>\cwfp-provider-routing-v1.sqlite` for policy, thread IDs and the original provider IDs first recorded by this feature. Recover earlier overwritten bindings from their own backups.
- **Saved standalone conversations created by an agent** support unified routing, individual provider selection and both side chat follow modes. See [source checks](references/provider-routing-troubleshooting.md#独立会话显示读取失败) for menu errors.
- The feature supports ordinary local conversations and saved local side chats. Running tasks continue. Retry a refused cross-provider send or queue operation after completion. Even with follow disabled, unsubscribed ordinary conversations have a zero-second unload delay and may need to reload when reopened.

### Standalone history sync · Works without a client patch

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "$SkillRoot\scripts\sync-codex-provider-history.ps1" -DryRun
```

Check the target ID, affected files, read errors and backup space. The default comes from top-level `model_provider` in `config.toml` or `openai` when missing. Override it with `-Provider <ID>`. Resolve warnings about follow, pins or pending restores first to avoid later overrides. Close Desktop, CLI sessions and other writers, then run the reviewed command without `-DryRun`.

The standalone script retains dual-store sync, missing-row migration and optional `-RepairMissingCwdDirs`. It checks the first line and latest applicable settings event in active and archived history. Compressed `.jsonl.zst` files require Python `zstandard`. Corrupt files block writes by default. Explicit skips still allow database updates. Keep the originals, database snapshots and manifest under `<CodexHome>\backups_state\history-sync-agent` private. See [history recovery](references/provider-workflows.md#provider-history-sync) for recovery and acceptance.

## Which repairs reinstall Codex

Reinstallation depends on the cause of the problem, not simply on using this skill:

| Repair | Typical approach |
| --- | --- |
| Conversation provider switching (`-OnlyProviderRouting`) | Patch and reinstall to add the controls, then switch in place |
| Fast Mode, Power/Ultra, or models hidden by client-side filtering | Patch the client and reinstall |
| Language resets or broken client-side Goal / plugin / browser / Any App entry points | Patch the client and reinstall |
| Phone entry, pairing, or version issues; new-chat `inputSchema` errors | Reinstall when the client or native program needs changes |
| Chrome / Computer Use caches, runtime paths, marketplace configuration, or supported Chrome authentication-dependency errors | Usually repair the local environment without reinstalling |
| Model-catalog entries, history visibility, missing working directories, backups, or post-pairing API addresses | Usually change configuration or data without reinstalling |

The same visible symptom, such as an unavailable browser or a missing model, may come from configuration or cache problems. Let the diagnosis determine the repair.

### What happens during reinstallation

**You can initiate the repair in your current Codex conversation.** When installation is needed, the agent arranges an independent installer so deployment can continue after the Codex window closes.

1. Before starting, the agent should explain whether reinstallation is needed, back up state, and save repair progress. Approve the Windows administrator prompt when required.
2. During reinstallation, the Codex window closes, the repair conversation may be interrupted, and the app is temporarily unavailable. This is an expected installation interruption, not a sign that configuration or conversation history has been erased.
3. Once installation finishes, open Codex if it has not reopened automatically. Return to the **original repair conversation** and send "continue" so the agent can check the installation, complete acceptance, and clean up. There is no need to start a new repair from scratch.

Here, "reinstallation" is an in-place update that preserves user data, not an uninstall followed by an install. **A reported installation error, or an app that still cannot start after installation finishes, is a failure to investigate, not normal waiting.**

The recoverable installer retains a separate state file beside its log, recording the source, target, installer process, acceptance and cleanup results. After a restart, inspect it read-only with `scripts/get-model-experience-repair-status.ps1 -StatePath <state-file>`. If Codex updates again, check whether the newer package supersedes the old repair before deploying anything twice. See [post-update resume and verification](references/post-update-verification.md), including configuration-change auditing.

ASAR extraction and packing first reuse a working CLI already installed in the npm cache, without requiring online registry access or cached registry metadata. Only when no usable tool is present does the existing npx/pnpm acquisition path run. A selected tool failure stops the operation rather than retrying a download and hiding an archive error. Non-dry-run builds resolve Windows SDK tools before copying the application tree, so missing packaging dependencies fail before expensive patch work; existing valid SDK caches remain reusable.

## More help

| Looking for | Documentation |
| --- | --- |
| Complete workflows, parameters, and backup commands | [SKILL.md](SKILL.md), the on-demand guide for agents and maintainers |
| Model, browser, plugin, or installation troubleshooting | [Troubleshooting cases](references/restriction-debug-cases.md) |
| Missing dots entry, account and cloud access requirements | [Read-only dots diagnostics](references/dots-diagnostics.md); does not unlock cloud eligibility |
| Phone authorization, pairing, and API issues | [Phone remote-control troubleshooting](references/remote-control-debug-cases.md) |
| Supported Windows 10 screenshot profiles and validation scope | [Windows 10 screenshot compatibility](references/win10-computer-use-screenshot-backend.md) |
| Investigating Windows 10 capture from a Windows 11 host | [Windows 10 guest and isolated diagnostic](references/win10-validation-on-win11.md) |

Still stuck? [Open an issue](https://github.com/chen0416ccc-cpu/codex-windows-fast-patch-skill/issues/new) with your Windows and Codex versions, symptoms, and redacted logs. Do not upload `auth.json`, API keys, OAuth tokens, or browser profiles. See [SECURITY.md](SECURITY.md) for handling sensitive material.

<p align="center">Thanks to the <a href="https://linux.do/">LinuxDo community</a> for discussions and feedback.</p>
