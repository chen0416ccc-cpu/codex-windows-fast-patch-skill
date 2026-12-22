# Repair a changed Desktop build locally

Use this when a repair script refuses the installed build, misses a target, or reports success while the symptom persists. Keep the user's requested scope. A repair request includes investigating and implementing a compatible local fix. Diagnosis-only work ends with evidence. Publishing is separate.

## Reproduce the failure and continue

1. Read any pending handoff before changing the tools. Check the loaded skill's source and open fixes once. Use an isolated checkout or a private copy of the loaded skill, including any local fixes, under a short, unused path on a fixed drive. Record its base. Point `$SkillRoot` at this copy for **all** subsequent scripts. Preserve the installed skill's updater, other users' changes, the source package and previous runs.
2. Set up the `$win`, `$ps51`, `$pkg` and `$res` variables from [the entry point](../SKILL.md#repair-a-new-or-changed-build). Compare the current-user registration with the running image and any staged upgrade. Keep the original launcher, CLI and archives from one verified source together. Recheck the package identity before installation. If the release changed, repeat the comparison against the new source.
3. Reproduce the actual failure. Check `Get-Command <script-path> -Syntax` for a parameter error. Save a short private log on a fresh run. Use the independent checks below for the requested features. A failure in one check must not prevent the next applicable read-only check.

```powershell
$tools = Join-Path $SkillRoot 'scripts'
node "$tools\inspect-desktop-compatibility.cjs" $res
& $win @ps51 "$tools\install-computer-use-local.ps1" -StrictVerifyOnly
& $win @ps51 "$tools\install-computer-use-local.ps1" -StrictVerifyOnly -VerifyAllBundledPluginsAvailable
node "$tools\patch-provider-routing.cjs" --inspect "$res\app.asar"
```

The comparison reads packaged assets only. It ranks references by matching paths and header hashes, then compares module bytes and known reversible edits. `tiedReferences` shows alternatives. Use `--reference <four-part-version>` for a specific comparison. `matched` can include a restored earlier patch. Check the generation and actual behavior. A candidate with all anchors still requires review. An absent candidate means search the extracted sources by stable behavior, callers and module imports. A chunk number may also have changed.

## Choose the repair from evidence

| Observation | Action for the agent |
| --- | --- |
| Commands fail before reaching a feature | Fix the shell, path, prerequisites, arguments or working directory and repeat the same check. Verify the selected executable and its exit code. |
| Desktop refuses a new archive | Inspect [previous Desktop profiles](desktop-profiles.md) and the exact failing component. Use the nearest working implementation and its tests. Compare original bytes, reversible prior edits, behavior and native checks. |
| Runtime checks pass but an app or browser fails | Follow [Computer Use](computer-use.md) and [failure cases](restriction-debug-cases.md). Identify the actual packaged or extracted runtime. Compare the current extension, alias, host, runtime service and connection evidence. Test the in-app browser and Chrome separately. Never infer capture or input from enumeration. |
| New manifest-only Chrome version | Compare the packaged plugin manifest, installer, host, lifecycle and runtime service against a verified profile. If equivalent, add the reviewed version and both full digests to `Get-ChromeNativeHostLayout` and its tests. Check modified host/installer refusal too. Leave trusted browser-client bytes intact. |
| A descriptor is missing while core checks pass | Compare the shipped marketplace with the stable copy, reconcile logs and CLI installed/available lists. Repair the responsible layer and preserve optional installed/enabled choices. A missing descriptor alone cannot diagnose Chrome. |
| Provider build is unlisted | Inspect the six modules independently, including both side menus. Verify the shared tab strip, RPC serialization, caller arguments, UI controls and native fallback using [routing tests](provider-routing-troubleshooting.md). Do not migrate histories or change the active provider. |
| A complete predicate, API or data shape has changed | Trace inputs and downstream consumers. Add an isolated failing behavioral test first. Implement a new narrowly scoped transform and inverse, plus negative, repetition and recovery tests. Preserve existing security, authentication, account, platform, plugin enablement and model capability checks. |
| A stock module already supplies the intended behavior | Verify that behavior through callers and negative cases. Leave the module unchanged. Record the native behavior in the verifier. |

## Implement and prove the local change

For the split 5372 family a reviewed **model chunk only** delta belongs in `scripts/desktop-2612155372-model-variants.json`. Each entry contains the stock four-part version, relative module path and full SHA-256. This drives Desktop dispatch, Fast replay, routing identification and their tests. Verify that every other target and native check agrees, that the changed module's edits remain unique and reversible, and that all six routing modules and their consumers are compatible before using this shared table. Chrome has its own lifecycle and hashes.

If more changed, create a separate profile or adapt the relevant workflow without widening another one. Examples include renumbered or split chunks, new native code, and a different tab menu. Inspect the actual resources, compare existing edits in `patch-desktop-261029.cjs` and `patch-provider-routing.cjs`, update the relevant verifier and check both the public launcher and the independent installer. Keep original hashes and behavior for older layouts. Never admit mixed archives, substitute a previous binary or paste a reported hash into a release table without review.

For a local split Desktop test, use a fresh scratch directory in `$work`. Extract the original app archive using the same ASAR tool as the patcher, then run `node "$tools\split-desktop-asar.cjs" extract "$res\webview.asar" $original` into the same extracted root. Test the smallest relevant scope and the user's actual combination.

```powershell
node "$tools\test-desktop-2612152850.cjs" $original
& $win @ps51 "$tools\test-desktop-msix-dispatch.ps1" -SourceAsarRoot $original -SplitResourcesRoot $res -TemporaryRoot $work
node "$tools\test-provider-routing.cjs" $work "$res\app.asar"
node "$tools\test-provider-routing-menu.cjs" "$res\app.asar"
node "$tools\test-provider-routing-thread-menu.cjs" "$res\app.asar"
& $win @ps51 "$tools\test-asar-integrity.ps1" -TemporaryRoot $work -CheckInstalledPackage
```

Use matching tests for other layouts. For provider changes run the [isolated core test](provider-routing-troubleshooting.md) with the package CLI. Keep the test home and project disposable and avoid real conversations. Resolve failures before deployment. For one feature, rerun its own public preview using the adapted copy. A local overlay can be reused after rechecking the exact source. Keep evidence and a reproducible diff, and leave unrelated branches and GitHub alone.

## Combined repair

Use only when the user requested provider routing and a full non-phone Desktop repair is also justified. For provider-only work use [the dedicated installer](provider-workflows.md#session-provider-routing). A runtime/cache-only issue can be repaired locally and verified independently. Keep phone, history migration, automation and optional plugins out of the combination.

1. Explain that switching a chat may disclose earlier context to its new provider. Keep the current provider and chat settings unchanged. Check Node, Python 3.11+ with SQLite and available space. Use fresh paths. Preview both changes on the **same** copied archives. With a recorded successful skill check in this invocation, `-Offline` below skips a second network check.

```powershell
$report = & $win @ps51 "$tools\codex-after-update.ps1" -CheckApp -Json -Offline | ConvertFrom-Json
$report | Select-Object status,issues,plugins,app
```

2. Resolve transaction, catalog and source identity errors before continuing. Check `issues`, `plugins.coreExitCode` and `app.Status` separately. If the app needs the combined repair and the catalog is valid, use the active model IDs. Point `$work` at an unused short local scratch directory.

```powershell
$ids = @($report.models.customModels) -join ','
if (!$ids -or $report.package -cne $pkg.PackageFullName) { throw 'Recheck the model catalog and package' }
& $win @ps51 "$tools\patch_codex_fast_mode_windows_msix.ps1" -AppPath (Join-Path $pkg.InstallLocation 'app') -CustomModels $ids -DryRun -WithProviderRouting -VerifyFastModeRequest -OutputRoot "$work\build" -AsarWorkRoot "$work\tmp"
if ($LASTEXITCODE) { throw 'Review the failed combined preview before installing' }
```

3. The combined candidate is under `$work\build\OpenAI.Codex_<source-version>_combined\package\app\resources`. Check routing readback, both ASAR integrity records, the Desktop Fast replay and the wire capture. For a later model-only variant run `node "$tools\test-desktop-compatibility.cjs" $res $candidate` with the original stock resources and the resulting candidate resources. This hides the current profile during comparison and verifies a reversible local edit, damaged and wrong-build rejection and coexistence. Preserve logs and clean only the exact disposable preview after review.
4. Follow [backup, handoff and deployment](deployment-and-cleanup.md). The combined launcher takes a private state snapshot with live SQLite backups before UAC. Keep this snapshot outside temporary build cleanup. Check its path in the launcher output. After authorization for the interruption, use `& $win @ps51 "$tools\start-model-experience-repair.ps1" -WithProviderRouting` once. It builds from the registered source, checks both features and prepares recovery before closure. Do not chain two independent installers. On resume, inspect the existing transaction. Verify [each requested outcome](acceptance.md), including the actual menus and connection paths when authorized. Separate any remaining live UI or provider checks from package evidence.

If something still blocks completion, state which evidence failed, the local changes and tests already performed, which independent outcomes work, and the exact remaining dependency. “Not in the version list” does not explain a failed repair.
