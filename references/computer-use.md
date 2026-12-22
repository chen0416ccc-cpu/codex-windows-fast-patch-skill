# Windows Computer Use and browser repair

For an unfamiliar host or runtime, [compare the actual shipped version and adapt the verifier](local-adaptation.md). Re-run the public strict check, then investigate the original symptom. When the browser inventory omits Chrome, distinguish native host discovery, extension state, connection and navigation. Keep in-app navigation and Windows helper checks independent. A Windows helper that lists windows has only demonstrated enumeration.

Start with `-StrictVerifyOnly` on the active package or runtime. See [background checks](acceptance.md#default-verification-without-desktop-input) before using any application. For a known issue search [restriction cases](restriction-debug-cases.md) by exact error.

## Computer Use Only

The local repair and recoverable one-click repair also prepare the extracted CUA launcher for the current explicit Windows HTTP proxy. This handles a Desktop parent with no proxy environment to inherit. It preserves existing explicit environment values and Node preload policy, validates HTTP CONNECT, backs up exact bytes, and only changes a recognized launcher shape. PAC, authenticated/non-HTTP proxies and unknown patched launchers are rejected. No global environment or system proxy is changed. When the explicit proxy is disabled, a known managed block is removed; proxy address drift is refreshed on apply.

For only this repair, run `powershell -NoProfile -ExecutionPolicy Bypass -File "$SkillRoot\scripts\install-computer-use-local.ps1" -OnlyRuntimeProxy`. Add `-StrictVerifyOnly` for a read-only check (including CONNECT); a missing or stale block fails. After a write, restart Desktop before testing fresh Chrome and in-app-browser tabs separately. Static checks do not establish live browser acceptance. The recoverable installer prepares this before its existing Desktop restart; a standalone local repair needs a subsequent restart. This requires the current package's runtime to have been extracted by launching Desktop once.

The PowerShell-to-Node proxy request and response use explicit UTF-8 and restore the caller's encoding state even on failure. When changing this path, run `test-cua-runtime-proxy-transport.ps1 -TemporaryRoot <local-test-root>` under Windows PowerShell 5.1 and PowerShell 7. It exercises the production function with Chinese/space paths, strict no-write checks, apply/idempotence/restore, exact backups and CONNECT failures through a loopback-only fixture; it does not restart Desktop or establish live browser acceptance.

Use this path for local Computer Use plugin/runtime repair without repacking the MSIX. It rebuilds the local `openai-bundled` marketplace mirror, repairs stable `computer-use` / `browser` / `chrome` / `sites` cache links from one pinned installed-package source, overlays the installed CUA `@oai/sky` runtime into the local Computer Use plugin, patches localized/default-value Chrome registry parsing and the Computer Use client import shape when needed, preserves a live `SKY_CUA_NATIVE_PIPE` configuration while removing stale overrides, updates the Chrome native messaging host and both schema-2 app-server state files to current stable cache/runtime paths, and verifies the client import or independent runtime transport.

If the runtime responds, the `codex-computer-use-*` pipe exists, and `-StrictVerifyOnly` passes, but `Object.keys(cua)` still has no native members, inspect the current plugin layout. Run the following plugin-level repair only when `unified-computer-use/scripts/launch.mjs` exists; descriptor-only 26.908+ builds require the targeted ASAR workflow above:

```powershell
$surfaceRepair = "$SkillRoot\scripts\repair-cua-surface-lock.ps1"
powershell -NoProfile -ExecutionPolicy Bypass -File $surfaceRepair -VerifyOnly
powershell -NoProfile -ExecutionPolicy Bypass -File $surfaceRepair -Install
```

`-VerifyOnly` fails while any required target is missing, unsupported, or unpatched; a marker alone is never accepted as a complete patch. The default report and `-Json` alone are read-only; `-Json` can also format an explicit install/rollback report. `-VerifyOnly` cannot be combined with a write mode. `-Rollback` restores adjacent `<file>.bak-*` backups only when they match the installed patch, refusing to overwrite later edits. The repair forces the `computer` surface inside `scripts\launch.mjs` and adds Windows guidance in `resources\computer-description.md`, across the cache and supported marketplace source copies. It never modifies the generated `.mcp.json`: a new server reads the forced surface from the launcher even when that environment value remains `browser`.

This workflow requires the script-based plugin layout. Descriptor-only builds without `scripts\launch.mjs` or the required description are unsupported; do not install extra plugins or broaden the patch just to make the check pass. `scripts\test-cua-surface-lock-patterns.ps1` covers the repair against isolated fixtures, and `python "$SkillRoot\scripts\test-probe-cua-surface.py"` checks probe result validation without launching a server. The live `probe-cua-surface.py` requires the guidance, API members, and nonempty window/application results; it is not evidence of a real Desktop restart or screenshot capture.

Both patches survive a same-version Desktop restart and reset only when the plugin cache is re-materialized, which in practice means a Desktop upgrade that moves the plugin version directory. After any Desktop update, re-apply rather than re-analyze: run `-VerifyOnly` and run `-Install` only if it fails. The script globs every plugin version directory, so a version bump needs no edit. See the re-application case in `references/restriction-debug-cases.md` for what to do when the report says `unsupported` instead.

If enumeration works but a later Computer Use call returns `node_repl exec context not found`, inspect the source profile before repair:

```powershell
$contextPatcher = "$SkillRoot\scripts\patch-computer-use-node-repl-context.ps1"
powershell -NoProfile -ExecutionPolicy Bypass -File $contextPatcher
```

The documented `@oai/sky 0.6.2` profile is `6423BA83...702B7C` -> `3600AC24...5BB60A`. Prefer the normal `install-computer-use-local.ps1 -VerifyOnly` path to install it, then reset the current `node_repl` JavaScript kernel and rerun `-StrictVerifyOnly`. The patcher backs up the exact original under `.codex\backups\computer-use-node-repl-context` and supports `-Rollback`; it rejects unknown hashes. End-to-end validation must start the helper in one JavaScript call and capture a controlled, freshly activated window in later calls so the test exercises the stale-context boundary.

If Windows 10 reaches the native helper but screenshot capture fails at `SetIsBorderRequired` with `0x80004002` or reports `FrameArrived timed out` after successful enumeration, inspect the helper profile before rerunning the general local repair:

```powershell
$helperPatcher = "$SkillRoot\scripts\patch-computer-use-helper-win10.ps1"
powershell -NoProfile -ExecutionPolicy Bypass -File $helperPatcher
```

Only an `original-patchable` result for one of the documented complete helper SHA-256 profiles authorizes further evaluation. A real write additionally requires Windows 10 and the documented border-interface or frame-callback screenshot failure; a matching hash on Windows 11 is not authorization. Profiles include the older border-interface builds and newer callback-timeout builds through `@oai/sky 0.7.6-F78948E6` and `0.7.6-63C98C4D` from issue #93. Both have independent binary/candidate/unwind verification; Windows 10 capture/input acceptance remains pending. The helper hash, not the Desktop version, is the binary compatibility boundary, and identical reported versions can still cover different binaries:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File $helperPatcher -Install
```

The patcher verifies the complete output hash, stores the original under `.codex\backups\computer-use-helper`, and supports `-Rollback`. After installation, continue with `-VerifyOnly` and `-StrictVerifyOnly`. Actual screenshot-defect resolution remains unverified until a separately authorized capture test or user-provided runtime evidence confirms it; do not automatically open Explorer/Task Manager for this test. Do not apply the profile to an unknown helper hash.

To refresh only the local Windows Computer Use files and environment gate:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "$SkillRoot\scripts\install-computer-use-local.ps1"
```

To verify and automatically repair missing local Computer Use files:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "$SkillRoot\scripts\install-computer-use-local.ps1" -VerifyOnly
```

To verify without changing files:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "$SkillRoot\scripts\install-computer-use-local.ps1" -StrictVerifyOnly
```

If `-StrictVerifyOnly` fails because a cache path is missing or stale, run `-VerifyOnly` once, then rerun `-StrictVerifyOnly`. If `-VerifyOnly` succeeds but Desktop still reports native pipe unavailable, restart Codex Desktop and inspect the newest Desktop log for `computer-use native pipe startup ready`.

## Targeted verification and older layouts

- Do not solve a Windows 10 `SetIsBorderRequired` / `0x80004002` screenshot failure by restoring an older Codex Desktop package or copying a helper from another runtime. Each bundled helper patch profile is limited to its documented exact input/output hash pair, backs up the original, and refuses unknown binaries.
- Do not treat `list_windows`, `runtime import ok`, a returned screenshot count, or a written PNG as proof that Computer Use capture is correct. For `node_repl exec context not found`, require later independent calls to pass after the request-context patch. Activate and revalidate the target immediately before capture, then inspect that the image content matches the target instead of an occluding foreground window.

- Do not modify `C:\Program Files\WindowsApps` in place to enable Computer Use. The Windows gate is controlled by `CODEX_ELECTRON_ENABLE_WINDOWS_COMPUTER_USE=1`, and the helper paths are supplied through the local `computer-use@openai-bundled` plugin.
- If Computer Use or a `node_repl` Computer Use plugin fails on Windows with `windows sandbox failed: spawn setup refresh`, inspect `$env:USERPROFILE\.codex\.sandbox\sandbox.<date>.log`. If it shows `codex-windows-sandbox-setup.exe` failing with OS error 740, set `[windows] sandbox = "unelevated"`. Check `codex sandbox --help` before verification: if the help lists a `windows` command, verify with `codex sandbox windows "C:\Windows\System32\cmd.exe" /c echo OK`; only builds whose help accepts a direct command form should use `codex sandbox "C:\Windows\System32\cmd.exe" /c echo OK`.
- If a Computer Use task fails before app interaction with `Package subpath ... is not defined by "exports"`, `Module not found: @oai/sky`, missing `setupComputerUseRuntime`, or an internal `@oai/sky` / `computer_use_client_base` import path error, treat it as local bundled plugin/runtime drift. Run `scripts\install-computer-use-local.ps1 -VerifyOnly`, then `-StrictVerifyOnly`. Do not patch `app.asar` or `resources\codex.exe` for this class unless Desktop logs also prove a UI availability gate is still closed.
- If "任意应用" is visible but disabled as organization/region unavailable, inspect `webview\assets\use-is-plugins-enabled-*.js` in the extracted ASAR. The relevant local gates are `featureName:\`computer_use\`` and Statsig `1506311413`; reapply the MSIX patch rather than editing WindowsApps in place.
- If the Computer Control page says `Computer Use 插件不可用`, check the Desktop log for `computer-use native pipe startup failed` with `missing-helper-path`, then inspect the `source` configured under `[marketplaces.openai-bundled]` and its `.agents\plugins\marketplace.json` plus `plugins\computer-use`. If they are missing or partial, stop bundled `extension-host` processes under `$env:USERPROFILE\.codex\plugins\cache\openai-bundled`, rerun `scripts\install-computer-use-local.ps1`, restart Codex Desktop, and confirm the log ends with `computer-use native pipe startup ready`.
- Current Codex builds can use a lightweight versioned Computer Use cache with no usable `latest` junction and no plugin-local `node_modules`; `@oai/sky` lives under `%LOCALAPPDATA%\OpenAI\Codex\runtimes\cua_node`. Some builds are descriptor-only and omit `scripts\computer-use-client.mjs`. Treat that layout as healthy when the versioned descriptor matches the installed package and importing the independent runtime exposes `sky.list_windows`, which returns an array. For the recognized `@oai/sky` 0.6.2 Window2 profile, do not rely on a bundled runtime-documentation call; repair applies a guarded local skill overlay that uses `list_windows`, `get_window_state({ window, ... })`, and `activate_window({ window })`. Builds that still ship the client script retain the legacy client-import and helper-transport checks.
- If the failure reappears after fully quitting and reopening Codex Desktop, inspect `$env:USERPROFILE\.codex\chrome-native-hosts.json`, both `%LOCALAPPDATA%\OpenAI\Codex\chrome-native-hosts-v2.json` and `$env:USERPROFILE\.codex\chrome-native-hosts-v2.json`, and the real targets of `$env:USERPROFILE\.codex\plugins\cache\openai-bundled\chrome\latest` and `browser\latest`. A side-panel error such as `Codex app-server manifest entry is missing required path nodePath` can persist even when the outer manifest and `extension-host-config.json` are correct if both v2 state files still contain only old package/runtime paths or a wrongly hashed current entry. Newer Chrome plugin builds may canonicalize a versioned cache path to `chrome\latest`; that is acceptable only when the junction resolves to a versioned cache directory. Stale Chrome native-host entries, or a `chrome\latest` junction that points at `$env:USERPROFILE\.codex\.tmp\bundled-marketplaces\openai-bundled\plugins\chrome`, can also let Chrome native messaging lock the mutable marketplace mirror. Rerun `scripts\install-computer-use-local.ps1` to stop the lock holder, rebuild stable browser/chrome cache copies, repoint the outer manifest, and atomically synchronize both v2 state files.
- Do not build stable `browser`, `chrome`, `sites`, or base `computer-use` caches from the mutable `.tmp\bundled-marketplaces` mirror. Desktop can reconcile that mirror while files are being copied. Use the installed package marketplace as the stable source, then overlay the local Computer Use runtime directly into its versioned cache.
- If the failure reappears after restart with `plugin_marketplace_folder_write_failed` during `copy_plugins`, `bundled_plugins_marketplace_resolve_failed`, or `not_in_bundled_marketplace_plugin_names` removing a previously installed bundled plugin, patch only the bundled marketplace copy helper instead of running the full Fast/browser/Computer Use gate repatch. The targeted patch keeps the package descriptor set locally available but must not install or enable optional plugins the user did not select.

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "$SkillRoot\scripts\patch_codex_fast_mode_windows_msix.ps1" -OnlyBundledMarketplaceCopy -DryRun -OutputRoot "<large-local-build-root>"
powershell -NoProfile -ExecutionPolicy Bypass -File "$SkillRoot\scripts\patch_codex_fast_mode_windows_msix.ps1" -OnlyBundledMarketplaceCopy -Install -Launch -InstallPrerequisites -OutputRoot "<large-local-build-root>"
```

If the local Computer Use runtime has passed `install-computer-use-local.ps1 -StrictVerifyOnly` but the Desktop still exposes no `cua.computer.*` surface, first inspect the current ASAR for both supported Darwin-only gates. Only when both are present, use the targeted main-ASAR mode below. It is intentionally separate from the broader Fast Mode/browser/plugin patch set:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "$SkillRoot\scripts\patch_codex_fast_mode_windows_msix.ps1" -OnlyComputerUseSurface -DryRun -OutputRoot "<large-local-build-root>"
powershell -NoProfile -ExecutionPolicy Bypass -File "$SkillRoot\scripts\patch_codex_fast_mode_windows_msix.ps1" -OnlyComputerUseSurface -Install -Launch -InstallPrerequisites -OutputRoot "<large-local-build-root>"
```

The mode requires exactly one content-matched `.vite\build` target and one occurrence of each original gate. Idempotency requires both complete patched gates, one `CODEX_CUA_WINDOWS_SURFACE_V1` marker, and no original gates; a marker alone, mixed state, or duplicate candidate fails closed. Legacy Windows layouts retain both `computerUse` and `computerUseNodeRepl`. Desktop 26.917 layouts without the latter flag must match the complete unified-CUA readiness predicate once, allowing renamed import/export symbols such as `n.Gu` and `n.Wu`. Complete earlier patches are migrated to the correct expression for the host layout; a dependency inserted by an earlier patch does not establish that the host still supports that flag. Darwin behavior remains unchanged. The patched asset must pass `node --check`. This mode skips the unrelated Chrome registry patch and rejects combinations with other targeted modes, marketplace registration, Fast Mode verification, or screenshot-helper patching. It does not edit plugin cache files, `.mcp.json`, or user configuration. Normal repacking still updates the copied package's ASAR integrity metadata and signature; installation/relaunch must run from an external executor.

Fixture success and an installed-package dry run do not establish real Desktop interaction. After relaunch, inspect `Object.keys(cua)` in a fresh conversation and enumerate windows for the default background check. On `@oai/cua` 0.2.5, `cua.listWindows()` supports this check. Only for an explicitly authorized capture/input diagnostic, use `cua.getApp({ windowId: <real id> })` or the lower-level window API; a string argument to `getApp` is the macOS form. Record approval UI, screenshot content, accessibility, and input separately, marking unexercised items as such.

On Windows, the high-level bound `getScreenshot()` can reject a window with `multiple screenshot regions; a single screenshot is unavailable`. Desktop 26.917.9434.0 returned two regions for an Explorer window while the lower-level `cua.computer.get_window_state()` returned both visible screenshots and accessibility state. Inspect the `screenshots[]` regions and the intended window content rather than treating the high-level single-image error as native Computer Use failure. If Sky reports concurrent user input in the window, stop input instead of overriding the user.

If the user presses Escape, stops Computer Use, closes the test window, or resumes work in the target, stop the interactive test and report its last completed step. Do not automatically reopen the test app, retry input, or switch to another control mechanism. Background checks and the repair report can still be completed without further desktop input.

For Windows 10 screenshot issues investigated from a Windows 11 host, follow `references/win10-validation-on-win11.md`. `scripts\diagnose-win10-helper-capture.ps1` is read-only by default; `-BuildTargetOnly` compiles a dedicated target without launching it. An explicitly authorized `-RunCapture` uses a Windows 10 guest/test console, isolated helper copies and disposable Codex homes. `-TestInput` separately opts into clicks/text confined to that target. The script rejects Windows 11/Server capture and never installs a patch into the active helper. Compilation, candidate hashes and diagnostic guard tests do not establish Windows 10 capture acceptance.
