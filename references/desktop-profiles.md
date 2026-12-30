# Desktop builds and Fast replay

Look up the package build. If missing or mismatched, [adapt from the closest working example](local-adaptation.md). Similar filenames or version numbers cannot substitute for complete hashes. For current split builds start with the replay below. Check [acceptance](acceptance.md) for the installed package.

## Desktop Fast replay

For Desktop `26.1218.14179.0`, run `test-desktop-2612186710.cjs` on the original extracted assets. The full and model-only previews each replay one Fast UI path and one request path. The full profile also accepts the exact proxy-only bootstrap. Verify Chrome `26.1218.102019` separately; its native host is outside this Desktop profile.

On this build, full and model-only repairs also preserve the selected service tier for scheduled runs. Heartbeats inherit the resumed thread's tier. Standalone cron jobs inherit the configured tier for a new thread: both `thread/start` and `turn/start` must omit `serviceTier`, since an explicit null resets it to Standard. The regression compares the shipped request builders before and after the repair. Check a scheduled Fast run and a Standard control separately from the picker replay. No tier is forced, and provider speed is not measured.

For split Desktop 26.1215.5372.0, 26.1215.8310.0 and 26.1215.9514.0, use the full or model-only dry run and run `test-desktop-2612152850.cjs` against original assets. Use `verify-desktop-fast.cjs <stock-version> <extracted-root-or-webview.asar>` to check six UI and seven request paths with the selected provider. Keep the configured model and `service_tier` intact: when the configured model advertises `priority`, replay uses it; otherwise replay uses a visible `priority`-capable catalog model (preferring `isDefault`) and still requires the configured model's explicit Fast attempt to be rejected. Check both ASAR copies before packing. The project/archive repair remains opt-in and scheduled follow-ups use the shipped instructions. For Chrome 26.1215.41732, 26.1215.61830 or 26.1215.71434, verify the matching manifest-only host separately.

Full and model-only repairs on these builds check the actual Desktop speed controls and request modules. A successful CLI priority capture alone cannot establish the Desktop behavior. Support for Chrome 26.1215.40051 uses the pinned native host and manifest installer. The native Power slider, Goal, plugin and Windows surface checks remain in place. This profile does not add a phone repair, an optional project or archive repair, or a new Windows 10 screenshot profile.

Use the original extracted assets with `test-desktop-2612122500.cjs` for 4238 or `test-desktop-2612152850.cjs` for 4371, 5372, 8310 or 9514. Run the matching full and model-only dry runs. Replay with the registered Desktop CLI from the intended project directory before deployment and after restart.

```powershell
. (Join-Path $SkillRoot 'scripts\lib\registered-desktop-runtime.ps1')
$pkg = Get-RegisteredCodexDesktopPackage
# For staged content add -WebviewPath <staged app\resources\webview.asar>.
Test-DesktopFastReplay -Package $pkg | Select-Object replayModel,model,serviceTiers,configuredModel,configuredServiceTiers,configuredSupportsPriority,desktopFast,replay
```

Expect six UI hooks and four request paths on 4238 or seven paths on 4371, 5372, 8310 and 9514. Explicit Fast resolves to `priority` on a priority-capable model, Standard to `null`, and a configured `priority` is retained. The local fallback requires an explicitly loaded local host, a null method, no OpenAI login requirement and independent speed support. Keep account, policy, model tiers and speed choices intact. The recoverable runner checks the configured model, falling back to the default only if unset. If the configured model does not advertise `priority`, keep it configured: replay uses a visible `priority`-capable catalog model (preferring `isDefault`) for the UI and request paths, while the configured model's explicit Fast attempt must be rejected (`configuredExplicitFast=rejected`). Record both models. A hidden or unavailable configured model, or a catalog with no visible `priority`-capable model, fails verification. Report this and preserve user settings.

Replay uses real bundle functions with simulated renderer dependencies and read-only host responses. Report actual menu selection, wire capture and provider acceleration separately. Do not send a test turn by default.

## Split archives and runtime selection

Desktop `26.1123.12889.0` splits assets between `app.asar` and `webview.asar`. The pinned full, model, marketplace, project/archive and optional thread-automation modes preserve both archive layouts and update both integrity records. Targeted CUA/proxy modes reject this split layout until separately validated. Plugin verification recognizes the exact Chrome `26.1123.92249` manifest-only host and its runtime-provided service; real browser navigation remains a separate acceptance step.

Desktop `26.1123.13983.0` reuses the 12889 profile with one renamed, full-hash-pinned model asset. Full, model, marketplace and explicit automation dispatch recognize both split layouts; project/archive and native witnesses retain identical bytes. Chrome `26.1123.101703` adds its exact host hash while preserving the unchanged manifest installer and runtime service contract. Run the Desktop regression against both variants and verify the current package/runtime after installation.

Desktop `26.1201.5006.0` keeps the split `app.asar` / `webview.asar` layout with a new complete-hash profile across 23 Desktop targets, five native witnesses, and three project/archive targets. Shipped Automations instructions already default scheduled job check-ins to the current chat, so `patch-thread-automations.cjs` verifies the pinned hash/witnesses and returns `already-open-native` without modifying the bundle. Chrome `26.1201.41126` pins both its updated `extension-host.exe` and `installManifest.mjs` hashes while keeping the manifest-only runtime-service contract. This split-archive repair does not provide new Windows 10 screenshot-helper profiles.
On Desktop `26.1209.2433.0`, run `install-computer-use-local.ps1 -StrictVerifyOnly` against the active package-backed runtime. The verifier recognizes the manifest installer and native host shipped with Chrome `26.1209.21633`. Check native window enumeration, browser navigation and CUA proxy routing separately.
Desktop `26.1209.2770.0` has a separate exact-hash split profile. Validate it with `test-desktop-2612092770.cjs` against the extracted original app and webview assets. Chrome `26.1209.22210` pins the new native host and the unchanged manifest installer. These profiles do not change installation or recovery policy.
For browser AX `Decompression failed`, use the AX asset case in that reference. For missing CUA child proxy variables, use its read-only process probe before selecting the opt-in `-OnlyNodeReplProxyEnv` or `-OnlyComputerUseSurfaceAndProxyEnv` repair; missing root-process proxy settings alone do not justify a package patch.

On split Desktop `26.1209.2770.0`, if native enumeration works and the Desktop parent has the intended proxies, check `node_repl.exe --require-browser-access` during a browser request. For confirmed missing inheritance, `-OnlyNodeReplProxyEnv -DryRun` accepts the exact app archive, webview and launcher hashes for this build. On original input it rebuilds only `app.asar` in scratch space and checks the complete output hash. The webview stays byte-identical. Unknown split pairs and combined surface/proxy repairs remain unsupported. This validates a candidate only. Preserve the Store install for diagnostics and verify fresh host environments and owner-attributed sockets separately after any requested deployment.
The full 2770 Desktop profile also accepts the exact proxy-only bootstrap hash. The profile regression checks that upgrading from this state gives the same result as patching the original and that model-only repairs leave the proxy-only bootstrap unchanged.

Desktop `26.1209.5187.0` supports the same proxy-only dry run with its own exact archive and launcher hashes. Keep both archives and the host from the same build. The package-backed strict verifier recognizes Chrome `26.1209.41427`. Run `install-computer-use-local.ps1 -StrictVerifyOnly` and check live routing independently. The 2770 full profile and combined surface/proxy mode do not cover 5187.

For Desktop `26.1212.2500.0` (Chrome `26.1212.21740`) and `26.1212.4238.0` (Chrome `26.1212.32238`), use `install-computer-use-local.ps1 -StrictVerifyOnly` with the active package-backed runtime. The two builds share the manifest installer and proxy bootstrap but have distinct native hosts, archives and launchers. Keep each build's files together. If the Windows parent has proxy variables and the active CUA host lacks them, `-OnlyNodeReplProxyEnv -DryRun` checks the exact split archives and launcher. Keep the native surface intact. These profiles cover proxy-only repair. Verify routing separately after any deployment, including [Node-based stdio servers](restriction-debug-cases.md#custom-stdio-mcp-launchers-do-not-inherit-the-default-proxy).

The proxy-only mode pins separate archive and launcher hashes for Desktop `26.1215.2850.0`, `26.1215.4371.0`, `26.1215.5372.0`, `26.1215.8310.0` and `26.1215.9514.0`. Start with the matching stock package or its exact proxy-only output. The full profiles for 2850, 4371, 5372, 8310 and 9514 accept the corresponding proxy-only bootstrap. Run `install-computer-use-local.ps1 -StrictVerifyOnly` against the active package-backed runtime. Chrome `26.1215.41732` (5372), `26.1215.61830` (8310) and `26.1215.71434` (9514) share the manifest installer with `26.1215.40051`. Each version has a distinct pinned native host. Native Windows controls and installation defaults stay unchanged.

Desktop `26.1218.5643.0` (Chrome `26.1218.42203`) and `26.1218.6710.0` (Chrome `26.1218.51550`) support full, model-only and proxy-only repairs. Verify each Chrome host against its own digest and the package alias. Both versions share the 9514 manifest installer. Run `test-desktop-2612185643.cjs` or `test-desktop-2612186710.cjs` on the matching original assets. Each consolidated Fast bundle has one UI and one request path.

Check the parent and child process environments first. If the Windows parent has proxies and the live `node_repl.exe --require-browser-access` child lacks them, run `-OnlyNodeReplProxyEnv -DryRun` on the original package. This checks the rebuilt app archive in scratch space. Browser service recognition and Windows enumeration are separate checks. Verify the live child's connections during a browser request before reporting proxy coverage.

For split Desktop 26.1212.5555 and 26.1215.2850, the full and model-only profiles include a local Fast fallback. It requires a loaded local host that explicitly needs no OpenAI login, an explicitly null method and independent speed support. Keep per-model tiers and policy checks intact. Run the matching Desktop profile test on original extracted assets. To check just the shared UI and request modules, run `node scripts/test-desktop-local-fast.cjs 26.1215.2850.0 <extracted-root>` with the corresponding version. A module test alone cannot establish the menu selection or provider response. Chrome 26.1212.42035 and 26.1215.22330 use the manifest-only host.

For Desktop 26.1029 `missing=browser-client path hint`, use the Browser Client trust-contract case there: the legacy diagnostic disappeared, while paired schema-2 native-host registration survives. Update the diagnostic before refreshing local caches; do not modify the trusted browser client or broaden Desktop gates.
For `no current user-local CUA Node runtime matches` after Desktop has already started, inspect the [package-backed CUA runtime case](restriction-debug-cases.md#desktop-selects-a-package-backed-cua-runtime) before running a local repair. The current strict verifier can check a running package-backed backend and supported manifest-only Chrome host without writing extracted caches, changing CLI pins, or modifying the registered package. An older extracted-only verifier's failure does not establish a broken live CUA transport. Run `-VerifyAllBundledPluginsAvailable` separately when optional discovery is in scope; ordinary strict transport checks do not imply that every plugin is discoverable.
Re-identify the runtime after every update and repair restart: a later launch can switch between extracted and package-backed CUA. Broad `*Codex*` package inventories can also include independent `OpenAI.CodexPrimaryRuntime.*` packages; their versions and Node processes must not be substituted for the Desktop or CUA identity.
Desktop `26.1027.3384.0` uses a double-quoted registered-core anchor in `early-bootstrap.js`; the proxy-only matcher supports this webpack layout. Keep the native CUA surface unchanged when enumeration already works, and distinguish a successful DryRun from post-install routing acceptance.
When the requested repair includes default proxy routing for custom stdio MCP servers, inspect their actual launcher and server processes too. A passing Desktop/backend/CUA check does not establish custom MCP inheritance. Use the custom stdio MCP proxy case in that reference for a config-only `env_vars` repair; the CUA ASAR patch does not add proxy allowlists to unrelated MCP servers.
For a core strict trusted-root error when the config already contains a parent directory, follow the [trusted parent directory case](restriction-debug-cases.md#core-strict-check-rejects-a-trusted-parent-directory) and verify physical directory coverage.

## Earlier Desktop layouts

Desktop `26.1106.6628.0` uses `desktop-2611066628-profiles.json`: 33 exact-hash
files cover 8 Fast request, 7 Fast UI and 14 Ultra query copies, the separate
Ultra host capability, locale, Browser/CUA, trust/proxy inheritance and startup
budgets. Its five native witnesses preserve Power, Goal, plugin and CUA guards.
Full mode keeps project/archive and recurring-follow-up repairs opt-in.
For explicit project repair, preserve the shipped content-owner account
isolation; this version needs durable-write recovery rather than the old
renderer-owner rewrite. Run `test-project-state-261106.cjs`, the archive,
desktop, heartbeat and composition regressions against original assets.
Validate the public ASAR dispatch with `test-desktop-msix-dispatch.ps1
-SourceAsarRoot <original-assets> -TemporaryRoot <scratch>` for full, model,
marketplace and explicit heartbeat modes.
Its Sky 0.7.18 helper stays unchanged; enumeration does not establish capture
or input acceptance. `codex-after-update.ps1 -CheckApp` removes only its
sentinel-checked scratch directory, including dependencies beyond MAX_PATH.

Desktop `26.1103.7773.0` uses `desktop-2611037773-profiles.json` with the
4239 feature scope below. Full/model, explicit project/archive and thread
automation modes compose through exact hashes. Run the 1103 desktop, project,
archive, heartbeat and composition regressions against the 7773 extraction.
Desktop support does not establish support for its separately signed Sky
helper; require a recognized full helper hash and separate capture acceptance.
If immediate post-install runtime verification races extraction, preserve the
failed checkpoint, wait for the package-matching runtime, then use local runtime
repair and independent restart acceptance without redeploying the package.

Desktop `26.1103.4239.0` uses `desktop-2611034239-profiles.json` with the same
29-file feature scope and five native witnesses. The explicit project/archive
mode supports its three-asset state, membership and archive repair; full mode
does not implicitly rewrite project code. Require the 1103 regression for both
3517 and 4239, the 4239 project regression, composition checks and public dry
runs. Its re-signed Sky 0.7.17 helper has the pinned `7F73CF56` profile; all nine
PE sections match `87ECB164`, and live capture acceptance remains unset.

For Desktop `26.1103.3517.0`, use `desktop-261103-profiles.json` through the same public full or `-OnlyModelExperience` entrypoint. The 29-file layout pins 7 Fast request, 7 Fast UI and 11 Ultra copies plus locale, Browser/CUA, trusted paths and startup budgets. Preserve shipped native readiness/plugin guards. This full profile excludes project/archive and quit-reopen edits. The opt-in `-OnlyProjectArchiveState` entrypoint supports an archive-only 26.1103 profile; see `references/project-archive-state.md` for its separate regression and deployment acceptance. Require `test-desktop-261103.cjs`, both older layout regressions after resolver changes, both public DryRuns, and signed payload/runtime verification. The helper profile `87ECB164` is shared with upstream PR #127; its live end-to-end fields remain unset.

For the shipped `26.1029.7803.0` and `26.1029.9216.0` layouts, the full patch uses `desktop-261029-profiles.json` with complete asset hashes. 9216 differs from 7803 in three assets, declared under `variants`; the layout is selected from the files present, and anything other than exactly one complete match fails before writing. It applies only the desktop manifest files, including 11 Ultra and 9 Fast UI copies, the actual model/list identifiers, and the backend Deep Research availability gate. Project-state recovery, Windows membership persistence and archive-error repairs remain separate through the explicit `-OnlyProjectArchiveState` workflow. The package's native Power slider, Goal command, plugin install flow, CUA transport and decrypted-directory copy remain pinned witnesses. Native copy availability does not establish that every bundled plugin survives backend reconciliation; run the separate strict plugin check after installation and preserve the user's enabled choices.

On that pinned layout, `-OnlyModelExperience` dispatches before legacy asset discovery and changes only the 21 files containing model visibility, Fast request/UI and Ultra edits. Shared files retain their unrelated locale, browser and Computer Use gates. A later model-only update preserves an existing complete desktop patch; both complete states remain hash-guarded, while unknown or partial states fail before writes. Run `test-desktop-261029.cjs` and the public `-OnlyModelExperience -DryRun` entry point when changing this dispatch.

If the explicit project/archive patch is also present on that layout, desktop and model-only updates preserve it. Applying project/archive repair after a full desktop patch likewise preserves Deep Research availability. Both directions must restore the exact pinned source hash; run `test-desktop-project-composition.cjs` when changing the shared membership asset. This compatibility does not enable project/archive repair by default.

Desktop may re-register Chrome using its `latest` junction and package-matching app-server CLI rather than the repair's versioned paths. Strict verification accepts only exact official lexical-path identities whose host, client and service aliases resolve to the same current physical files. Equal file contents alone do not establish an alias; forged IDs and copied directories remain invalid. Run `test-chrome-native-host-v2-state.ps1` on both Windows PowerShell 5.1 and PowerShell 7 after changing this contract.

The Windows 10 helper profiles for Sky `0.7.13` and `0.7.17` (including the `1F0DDEE3` build shipped in `26.1029.9216.0`) pin complete original/patched hashes and the callback wrapper's unwind metadata. Confirm the extracted per-user helper matches the current package before live acceptance. When screenshot/input acceptance is explicitly requested, Raise the exact returned target, inspect fresh image content with current accessibility state, test both static and changing frames, reverse test input, and retain the capture timings and resource limits. Do not substitute window enumeration or executed rendering snippets for that acceptance. Keep `ValidatedDesktopVersion` unset until the exact helper and Desktop combination has passed.

After an update, inspect custom MCP commands for removed runtime directories as well as the Desktop-generated node_repl configuration. Back up the config and migrate only known stale commands to the package-matching runtime; preserve their arguments, environments and user choices. Verify initialize/tools/list against the actual commands, and separately audit the precise runtime paths, trusted paths, plugin state, marketplace timestamp and regenerated native pipe. The local installer also recognizes the packaged trusted Node REPL browser-service contract and decodes trusted-path TOML values before comparing physical roots. A successful handshake does not establish business-backend availability or proxy routing.

For Desktop 26.1021 native Windows CUA or a Power slider moved into `app-primary`, use the native-layout case in [restriction cases](restriction-debug-cases.md). Preserve the shipped Windows readiness and installed-plugin guards when the patcher reports `already-open-native-windows`.
