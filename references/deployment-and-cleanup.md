# Backups, deployment and cleanup

Use the loaded skill directory as `$SkillRoot`. Check an existing [transaction](post-update-verification.md) before changing scripts or preparing another package.

## Config Backup Rule

Before any action that can modify, regenerate, or overwrite `$env:USERPROFILE\.codex\config.toml`, create one timestamped backup of the current file for the task. This applies whether the agent uses bundled scripts, writes TOML manually, runs another helper, registers a marketplace, changes MCP servers, or repairs Computer Use.

The bundled scripts already back up an existing `config.toml` once per script run before their first write. If not using those scripts, do the backup explicitly before touching the file:

```powershell
$config = Join-Path $env:USERPROFILE '.codex\config.toml'
if (Test-Path -LiteralPath $config -PathType Leaf) {
  $backupDir = Join-Path (Split-Path -Parent $config) 'backups\config'
  New-Item -ItemType Directory -Force -Path $backupDir | Out-Null
  $backup = Join-Path $backupDir ('config.toml.' + (Get-Date -Format 'yyyyMMdd-HHmmss-fff') + '.manual.bak')
  Copy-Item -LiteralPath $config -Destination $backup -Force
  Write-Host "config.toml backup before overwrite: $backup"
}
```

Do not proceed with a config write if the backup of an existing config fails. The shared TOML writer uses a basic string when a value contains an apostrophe or control character; doubled apostrophes are not valid TOML escaping. Validate the candidate content before replacing the config when `tomllib` is available, and validate again after the complete repair. Windows PowerShell 5.1 can prefix native stdin with a UTF-8 BOM even with a no-BOM `$OutputEncoding`; decode validator input with `utf-8-sig` to avoid falsely rejecting valid content. This transport handling does not change the no-BOM file writer or the malformed-TOML rejection. A missing parser is a tooling limitation, not evidence of invalid configuration.

## Backup Management

To back up local Codex config, MCP server entries, custom skills, marketplaces, and Chrome native-host state:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "$SkillRoot\scripts\manage-codex-backups.ps1" -Action Backup
```

To list or restore snapshots:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "$SkillRoot\scripts\manage-codex-backups.ps1" -Action List
powershell -NoProfile -ExecutionPolicy Bypass -File "$SkillRoot\scripts\manage-codex-backups.ps1" -Action Restore -BackupPath "<backup path>"
```

## External Executor For Desktop-Restarting Repairs

MSIX deployment must be an in-place update, never an uninstall followed by an install. All three patchers increment the package revision and use `scripts/lib/msix-safe-install.ps1`. It checks the manifest, publisher, architecture, signature, version, administrator requirement for packaged services, and installer ancestry before deployment. Permission or same-version failures must stop without closing or removing the working app. Do not restore a `Remove-AppxPackage` fallback to work around a failed update.

`Start-Process` from Desktop can still belong to Desktop's job/process tree and terminate with it. Verify an external executor's ancestry and user session before releasing installation. Packages declaring `windows.service`, `packagedServices`, or `localSystemServices` require an elevated executor; a valid signature does not establish deployment permission. Obtain normal Windows UAC consent and verify the elevated token before any app shutdown. Keep a separately signed recovery package containing the original program files, with a revision higher than the intended update, until real launch and runtime acceptance pass. The launcher starts its elevated PowerShell hidden: a visible console can enter QuickEdit selection mode (window title starts with `Select` / `选择`) and suspend the repair until selection is cleared. The transcript remains the progress source. The normal patcher entrypoints do not create that recovery package automatically. `scripts\repatch-model-experience-recoverable.ps1` implements the guarded transaction for the full non-phone patch set; start it through `scripts\start-model-experience-repair.ps1` so the elevated executor is outside the Desktop process tree. For new runs it selects the ready fixed local drive with the most available free space, with `-DataRoot` or process-scoped `CODEX_WINDOWS_REPAIR_DATA_ROOT` available as an explicit override. Its ASAR extraction work uses `<selected-drive>\CodexData\cwp-tmp`, passed explicitly as `-AsarWorkRoot`; do not put it below the deeper repair output tree. This matters for nested package assets: the current bundle's longest ASAR entry is 236 characters at the guarded layout, while the previous layout exceeded `MAX_PATH`. The runner identity-checks that temporary directory and removes it only after launch, app-server model-tier, and Computer Use strict verification pass; failed runs retain it for diagnosis. It reads patch-result lines from the transcript as well as captured output because the patcher reports them with `Write-Host`, and keeps downloaded SDK BuildTools until the original-content recovery package has been signed. Interrupted recovery-package trees are checked and removed with an extended-path traversal, which tolerates entries that disappeared during enumeration but rejects reparse points; do not replace it with `Remove-Item -Recurse` on deep PowerShell 5.1 trees. Its code-signing EKU check reads `ObjectId` as either the string returned by Windows PowerShell 5.1 or its `.Value` wrapper. If package creation and Fast wire verification succeeded but the run stopped specifically because the recovery signing certificate lookup failed, retain the run directory, transcript, short temp directory, and SDK cache; after fixing the certificate check, the launcher can resume only that prepared build after validating its sentinel, source package identity, transcript failure reason, package signature and payload:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "$SkillRoot\scripts\start-model-experience-repair.ps1" -ResumePreparedBuild -PreparedOutputRoot "D:\CodexData\codex-windows-fast-patch\model-experience-repair-runs\<run-id>" -PreparedTranscriptPath "D:\CodexData\codex-windows-fast-patch\model-experience-repair-logs\<run-id>.transcript.txt"
```

Do not resume a different failure or a run whose sentinels, SDK cache, transcript, or signed patch package are missing. See the deployment failure case in `references/restriction-debug-cases.md`.

The current Codex Desktop conversation may initiate, diagnose, prepare, and coordinate its own repair. The actual deployment that closes or updates Desktop must run in an independent installer whose ancestry and user session have been verified to survive Desktop shutdown. This is an installer-lifetime requirement, not a requirement for the user to leave the current conversation. External Windows PowerShell or the VS Code Codex extension are also valid starting points.

Before releasing installation, explain which requested fixes require a client reinstall and that the window may close and interrupt the conversation. Back up state and save a handoff containing the validated artifact and backup paths, installer PID/status-file location, and remaining acceptance steps. Tell the user to reopen Codex after installation and send "continue" in the original repair conversation. On resume, inspect the existing installer and saved result first: wait if it is still running, diagnose if it failed, or continue acceptance and cleanup if installation succeeded. Do not start a duplicate installer or repeat a completed deployment merely because the conversation was interrupted. A reported installation error or an app still missing/unstartable after completion is not normal waiting.

For a repair interrupted by a restart or another Store update, read `references/post-update-verification.md`. The recoverable runner writes `<transcript>.state.json` beside its retained transcript, outside the disposable build tree. Inspect it with `scripts\get-model-experience-repair-status.ps1 -StatePath <path>` before choosing the next action. A registered target version alone is not acceptance; a newer package supersedes the old attempt and requires diagnosis against the new source. Preserve both the task's initial state baseline and a repair-before snapshot after each intervening update; never replace the initial baseline to hide earlier changes.

The target state is the Desktop Codex home: normally `$env:USERPROFILE\.codex`. Do not use an isolated CLI entrypoint for Desktop repair decisions; if that wrapper sets `CODEX_HOME` to `$env:USERPROFILE\.codex-cli` or another isolated directory, it is not the Desktop plugin, marketplace, MCP, remote-control, or login state.

Before starting from VS Code Codex or external PowerShell, confirm no User-level or Machine-level `CODEX_HOME` is set. Do not set global `CODEX_HOME`, do not copy `.codex` into `.codex-cli`, and do not expose or commit `auth.json`, API keys, OAuth tokens, MCP credentials, browser profiles, or local credential stores. Start with a Desktop-state backup, run read-only package/config/log checks, then run the relevant `-DryRun`. Only use `-Install`, full `repatch-codex-windows.ps1`, or targeted `*-windows-msix.ps1 -Install -Launch -InstallPrerequisites` after the dry run finds and validates the intended targets.

Use [background verification](acceptance.md#default-verification-without-desktop-input) after relaunch. Actual native screenshot/input testing is an optional, separately authorized diagnostic; its absence must not block completion of an ordinary repair. An external executor can use the official runtime for read-only enumeration, but it cannot replace Desktop's trusted Chrome/browser channel. Report each layer according to the evidence actually collected. For explicitly requested native interaction diagnostics outside Desktop, see the external-executor case in `references/restriction-debug-cases.md`.

## Completed runs

After successful package and runtime acceptance, the current recoverable installer removes its own temporary build and ASAR workspace while retaining transcripts and logs. Checkpoints bind the run and temporary ownership marker to the original drive. Background checks discover existing standard data roots across ready fixed drives (and an explicit override), so a change in free space cannot hide a pending installer. `complete-model-experience-repair.ps1` derives its cleanup root from the checkpoint, never from a new free-space selection. Legacy checkpoints without temporary ownership fields retain the old exact-run cleanup boundary. If Desktop restarted before the acceptance checkpoint was written, resume with `scripts\complete-model-experience-repair.ps1 -StatePath <transcript>.state.json`; it verifies the exact registered target, installer exit, a target-package Desktop window, Fast request wire evidence, Desktop Fast replay for 4238/4371/5372/8310 (preserving the configured model and recording `configuredModel`/`configuredSupportsPriority`/`configuredExplicitFast` separately from `replayModel`), or legacy `model/list` evidence for other builds, plus StrictVerifyOnly before recording acceptance. It then removes only the run bound to that checkpoint. Use `-KeepArtifacts` to retain the accepted build for inspection. The finalizer uses `-ExplicitTargetsOnly`, so it does not sweep unrelated aged runs or temporary workspaces.

`-KeepArtifacts` survives interrupted full repairs. On the [provider-only path](provider-workflows.md#session-provider-routing) the private installer also checks the window and core process before cleanup. It records `cleanup` in `status.json` and keeps the log, plan and result. The signed pair is unavailable for later rollback once removed. When evidence is incomplete, report retained material separately. Never infer acceptance from a deleted directory.

## Earlier runs

For orphaned previous runs, use scripts\cleanup-model-experience-repair-artifacts.ps1; its default is inventory-only. With -Clean, it first requires StrictVerifyOnly and VerifyAllBundledPluginsAvailable to pass, then removes only direct-child run directories or short temp workspaces with the expected name and ownership marker, an age over 24 hours, no reparse points, and no active process reference. It never deletes sibling transcripts or configuration backups. Add `-ExplicitTargetsOnly` with `-VerifiedStatePath`, `-ObsoleteBuildRootPath`, or `-PurgeLegacyRunPath` when cleanup must be restricted to exact named targets. `-ObsoleteBuildRootPath` requires an older Codex manifest and the exact single-version patched MSIX layout. `-PurgeLegacyRunPath` removes the entire explicitly selected failed run, including backups and evidence, and is limited to a direct-child `upgrade-repair-*` directory whose status says `failed` and `installed=false`.

For a specific pre-marker `upgrade-repair-YYYYMMDD[-suffix]` directory, pass its exact path with `-LegacyRunPath` to inventory the old generated subdirectories. This compatibility path is opt-in, direct-child-only under the selected data root's parent, requires a `build-status.json` recording `stage=failed` and `installed=false` and an age over 24 hours, rejects reparse points and active processes, and still requires the same strict verification before `-Clean`. It removes only `build`, `tmp`, and `transactional`; `recovery-layout` is removed only when the current running/registered Codex package version is provably newer than the recovery manifest. Backups, evidence, root-level logs, and other files are preserved. Never use a wildcard or broaden the path to unrelated repair directories.

Only for an explicitly requested cleanup of earlier runs, review the inventory and selected paths first. After acceptance run: `& "$SkillRoot\scripts\cleanup-model-experience-repair-artifacts.ps1" -Clean -Confirm:$false`

To inspect one legacy directory first, run `& "$SkillRoot\scripts\cleanup-model-experience-repair-artifacts.ps1" -LegacyRunPath 'D:\CodexData\upgrade-repair-YYYYMMDD'`. Add `-Clean -Confirm:$false` only after the inventory and current Codex version check show the generated artifacts are obsolete.
