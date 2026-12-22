---
name: codex-windows-fast-patch
description: Diagnose and repair Windows Codex Desktop after Store updates. Use for Fast Mode, missing custom models, Power or Ultra, locale, Goal, plugins, Chrome, Computer Use (电脑操控、非手机远控), phone pairing, per-chat provider switching (会话供应商切换), missing history or cwd (统一会话), project or archive errors, missing inputSchema, MSIX repair and Fast Patch updates or cleanup.
---

# Codex Windows Fast Patch

Use Windows PowerShell 5.1 on Windows x64 for package workflows. Keep diagnosis read-only until the request and evidence identify a repair. Work from the directory containing the SKILL.md you actually loaded.

## Self-Update Preflight

1. **Resuming an interrupted installation?** Read its status, handoff and logs first. Leave its scripts pinned. Follow [resume and verification](references/post-update-verification.md) or [provider deployment](references/provider-workflows.md#session-provider-routing). Never start a second installer to finish acceptance.
2. **Every new invocation, including first use and diagnosis**. Before running repair tools, tell the user in chat that you are checking the skill against GitHub main. If offline was requested, say so and add `-Offline` below. Assign `$SkillRoot` from the loaded path or the user's explicit `CODEX_WIN_FAST_PATCH_SKILL_ROOT`. If uncertain, identify the active copy before updating. Never select the first directory among multiple matches.
3. Run the check. Report its result **in the chat progress stream**, even on a fresh clone or when nothing changed. Include installed and main short SHAs when known. Tool stdout alone may be hidden.

```powershell
$update = Join-Path $SkillRoot 'scripts\update-skill-from-github.ps1'
$check = & $update -SkillRoot $SkillRoot
$check | Select-Object Status, Source, Branch, Installed, Main, CleanMatch, Reason
```

| Status | Action |
| --- | --- |
| `current` | Confirm the clean match. Say “Fast Patch 已是最新版” with both revisions. |
| `review-main` | Review the incoming diff below. If safe, automatically fast-forward clean main to the reviewed SHA. Report the actual before and after revisions, then reread the updated SKILL.md before repair. |
| `pinned`, `local-changes`, `separate-history`, `other-origin`, `unversioned` | Preserve the selected branch, fork or copied files. Compare the recorded source and [review local changes](references/remote-review-and-publication.md). Report why the copy was left in place. |
| `fetch-failed` | If the public GitHub API provided `Main`, report the difference and failed Git transfer. Otherwise report unverified freshness. Never apply an API-only update. |
| Offline, Git missing or checkout error | Explain why freshness is unverified. Continue applicable local checks. Never treat a cached ref as fresh. |

For `review-main` only, inspect both commands and explain material changes before applying them.

```powershell
git -C $SkillRoot log --oneline "$($check.Before)..$($check.Main)"
git -C $SkillRoot diff $check.Before $check.Main
```

After review run `& $update -SkillRoot $SkillRoot -ReviewedMain $check.Main`. Require `CleanMatch` and the reviewed commit. If main moved, review again. Never force a reset, replace edits, or update other copies implicitly.

## Choose the smallest applicable workflow

Read only the matching section or error case. Start with the first applicable check. A normal non-phone repair excludes phone login, pairing, provider policy, history migration, project rewrites and automation changes.

| User symptom or request | First check and procedure |
| --- | --- |
| Store update, lost patches, broad diagnosis | Run `& "$SkillRoot\scripts\codex-after-update.ps1"`. Read [status and next steps](references/post-update-verification.md). `app-check-needed` requires a disposable `-CheckApp` dry run before claiming app health. Direct invocation reports `skillUpdate` separately and leaves the running scripts in place. |
| Fast UI or requests, missing models, Power slider, Ultra | Check the live model catalog, cache and configured provider. Use [model diagnostics](references/desktop-repair.md#model-experience) and [Desktop Fast replay](references/desktop-profiles.md#desktop-fast-replay). Preserve the selected model, reasoning and tiers. |
| Chrome, browser_use, Computer Use, 任意应用, non-phone control or plugin cache | Start with `install-computer-use-local.ps1 -StrictVerifyOnly`. Follow [runtime checks](references/computer-use.md) and [plugin triage](references/desktop-repair.md#plugins-and-targeted-repairs). `-VerifyOnly` can write. Check package-backed runtimes before rebuilding caches. |
| Language, Goal, marketplace, plugin visibility, shared trust or proxy | Use [Desktop repair](references/desktop-repair.md). Preserve optional plugin choices. Check the [specific error](references/restriction-debug-cases.md) before changing code or repacking, including proxy inheritance and browser session failures. |
| Follow the default provider, pin one chat, side chat, systemError or modelNotFound | Use [session provider routing](#session-provider-routing) and [troubleshooting](references/provider-routing-troubleshooting.md). |
| Conversations missing after switching providers, 统一会话, missing working directory | Use [provider history sync](#provider-history-sync). |
| Lost project assignments or archive errors | Inspect [project and archive state](references/project-archive-state.md) before any recovery. |
| Phone pairing, QR, remote setup, phone turn reaches wrong endpoint | Only on explicit request use [phone repair](references/phone-repair.md) and [phone diagnostics](references/remote-control-debug-cases.md). Check installed native version first. |
| New chat fails with `missing field inputSchema` | Compare CLI and Desktop thread start using [dynamic tools triage](references/dynamic-tools.md). |
| Crash, startup delay, stale CLI, code-mode host or Store fallback | Match [startup](references/windows-startup-stability.md), [executor](references/executor-runtime-repair.md) or [Store](references/windows-store-update-fallback.md) evidence. |
| Missing dots or empty heartbeat | Use [dots diagnostics](references/dots-diagnostics.md) or [heartbeat diagnostics](references/empty-heartbeat.md). A scheduling request alone never authorizes a client patch. |
| Back up, restore or free disk space | Read [backups and cleanup](references/deployment-and-cleanup.md). Inventory previous runs before any deletion. |

### Session Provider Routing

Start with `scripts/start-provider-routing-repair.ps1` without `-Install`. Check the [supported inputs and installer](references/provider-workflows.md#session-provider-routing). The published provider profile requires x64 26.1215.5372. Full and model-only support for 26.1215.8310 does not extend that profile. Explain that a provider change can send previous context to another destination. Preserve settings and unrelated chats.

### Provider History Sync

Read [offline history recovery](references/provider-workflows.md#provider-history-sync). Preview `scripts/sync-codex-provider-history.ps1 -DryRun` for requested bulk work. Never run a bulk migration to fix one conversation. Confirm scope, stop writers and verify backups before writes. Keep config unchanged.

## Before writing or installing

- Use the Desktop home `$env:USERPROFILE\.codex`. Check process, user and machine overrides. Never set global `CODEX_HOME` or migrate state to an isolated CLI home. Keep credentials, private histories and signing material local.
- Follow [backup and deployment](references/deployment-and-cleanup.md) first. Back up existing config.toml before any potential rewrite. Stop if backup fails. Snapshot affected state. Do not edit WindowsApps in place.
- Compare current-user, staged and running packages. Require the correct [build and complete hashes](references/desktop-profiles.md), a successful dry run and a supported repair path. Stop on ambiguous, mixed or unknown layouts. Search [legacy cases](references/legacy-desktop-targets.md) by exact build if needed.
- Before a disruptive install, explain the closure and get authorization. Save a handoff and a verified signed recovery package. Use an independent installer outside the Desktop process tree with normal UAC and the intended user and session. For a full non-phone repair use `scripts/start-model-experience-repair.ps1`. Update in place. Tell the user to reopen the original chat and continue.
- Check cleanup separately. Accepted full and provider runs normally remove their own build and signed pair. `-KeepArtifacts` retains them. Only use provider `-Install -RemoveRunBackup` with explicit permission to discard this run's state snapshot after success. Keep failures, rollbacks, logs and unverified runs. Never sweep unrelated data.

## Success Criteria

Use the [feature checks](references/acceptance.md) for the requested scope. Report the registered version, what changed, actual evidence, retained files, cleanup outcome and untested steps.

- Separate preparation, installation, runtime checks, visible UI and live requests. Verify Fast wire `service_tier=priority` and supported Desktop replay separately. Neither measures upstream speed.
- Use background checks by default. Window enumeration verifies transport only. Native capture or input needs explicit authorization for that target and action. Stop on interruption. Test each requested browser separately through its trusted channel.
- If the installer failed, diagnose it. If it succeeded but cleanup or acceptance is pending, finish that step without reinstalling.

## Maintaining the skill

Before changing code, compare the update source, main and open PRs. Follow [review criteria](references/remote-review-and-publication.md#reviewing-older-features). Reuse working fixes, test legacy paths and recovery, and distinguish author changes from your edits. Explain defaults, regressions, tradeoffs and checks before merging. Ordinary diagnosis and repair grant no publication rights. For requested contributions follow [AGENTS.md](AGENTS.md) and the [publication workflow](references/remote-review-and-publication.md).
