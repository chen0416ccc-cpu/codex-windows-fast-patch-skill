# Restriction Debug Cases

Use this reference only when the main `SKILL.md` workflow does not explain the current Codex Desktop restriction, plugin gate, Computer Use failure, browser_use failure, or Model Experience failure. Model Experience covers Fast Mode request/UI behavior, custom models hidden by the Desktop model filter, and the dependent compact Power slider. Keep the investigation evidence-based: prefer package status, config, plugin list output, Desktop logs, sandbox logs, and captured network requests over assumptions.

Commands below refer to the skill directory as `$SkillRoot`. Resolve it with the probe in the `Skill Root` section of `SKILL.md` before running any of them.

## Explicit Recurring Follow-Up Is Refused

This is an optional Desktop instruction customization, not a scheduler repair
or a Windows 10 capture fix. Use it only when the user explicitly requests this
behavior change. Asking for a scheduled task alone does not authorize patching
or reinstalling the client. First inspect the actual automation tool and any
account, workspace or scheduling errors; changing an instruction cannot grant
missing tool access or prove that a schedule will execute.

The inspected Desktop `26.1103.4239.0` instruction asset prohibits automations
that track a specific job. This opt-in customization instead permits a native
heartbeat for explicitly requested scheduled follow-ups in the current chat.
It is pinned to that asset's complete hash, rather than Windows version or an
assumed offset. Ordinary full repairs keep the shipped instruction unchanged.

`patch_codex_fast_mode_windows_msix.ps1 -OnlyThreadAutomations -DryRun` checks
the one pinned instruction asset in a disposable package copy. After validation
and explicit deployment authorization, the same mode can prepare
the signed package for the independent installer workflow. Use
`-PatchThreadAutomations` to include it in an explicitly requested full patch;
other targeted modes cannot be combined. Unknown files or partial edits stop
before writing. Repeated application preserves bytes, and the targeted mode
leaves model, project, plugin, authentication and scheduler code unchanged.

The replacement routes explicit scheduled requests through a heartbeat in the
current chat, includes the requested cadence and stop condition, and pauses or
deletes it when done. Ordinary completion watching stays in the active task;
standalone cron runs still require an explicit request. The tool lookup,
notification preferences and archive API guidance remain intact. Applying this
patch does not itself create a scheduled task.

Run `node scripts/test-thread-automations.cjs <extracted-asar>` and the public
targeted DryRun. For full-mode composition, also run a full DryRun with
`-PatchThreadAutomations`, then rerun it on the prepared package. Deploy with
state backup, a higher-revision recovery package and an independent installer.
After an authorized installation and restart, verify the generated instruction
text. Only with authorization for a test schedule, check saving a disposable
heartbeat, actual timed execution and stopping at its requested condition, then
remove it. A paused heartbeat checks saving only, not timed execution. Report
instruction/package tests, saved-schedule checks and timed delivery separately;
the latter remain unverified until measured. An old turn can still carry the
previously injected instructions. No automation is created by these scripts.

## Browser AX Reports Decompression Failed

If both Chrome and the in-app browser fail on `tab.ax.get('state')`, reproduce on a blank tab and inspect the service selected by `NODE_REPL_TRUSTED_SERVICES`. The Chrome client can dispatch to the separate **browser** plugin service; validating only Chrome's assets misses that path. Inspect `BROWSER_USE_ACCESSIBILITY_CORE_WASM_PATH` if an override is present.

PR #86 reports a corrupted compressed asset in a locally repacked Desktop `26.928.3736.3`, with an equivalent healthy Chrome asset. Its origin is unconfirmed; this does not establish a defect in the official release. Matching a damaged package hash alone cannot prove asset health.

`install-computer-use-local.ps1 -StrictVerifyOnly` now decompresses and validates the AX WASM assets for browser, Chrome and the selected standalone browser-desktop runtime. `-VerifyOnly` repairs missing/corrupt mutable assets after refreshing caches. A damaged packaged plugin asset can use a healthy sibling from that same installed marketplace only when the descriptor version and complete service bytes match. Healthy but different cache bytes, mixed versions, or the absence of a compatible healthy packaged source fail before asset writes. Standalone runtimes use their own packaged source. Stale runtimes and unrelated plugins are outside the selected scope.

The repair backs up changed assets, leaves package sources and trusted clients unchanged, and refuses WindowsApps targets including resolved junctions. It does not change account/configuration, security checks or the loader. If no equivalent packaged source exists, obtain a verified matching package through the normal repair workflow rather than guessing compressed bytes or borrowing another version.

Reset the Node REPL kernel after repair because failed WASM initialization is cached. Require actual Chrome **and** in-app-browser AX state reads, text entry, button clicks and visible results, then repeat in a fresh kernel. DOM/Playwright success does not satisfy AX acceptance. Contributor-reported browser acceptance is separate from the maintainer's isolated regression checks.

Regression command: `node scripts/test-browser-accessibility-assets.cjs`. Optional arguments `<healthy-wasm.br> <corrupt-wasm.br>` replay an asset pair without adding vendor binaries. The suite covers source recovery, version/service mismatch, preflight, backups, idempotence and Chinese-path success/failure in PowerShell 5.1/7. The wrapper restores the caller's encoding; a missing package or plugin descriptor fails rather than reporting zero assets as verified. A known layout without either AX loader reports not applicable.

## In-app browser missing after Desktop resumes a chat

After a Windows package update, Desktop can resume an active thread while its visible window opens on the new-chat page. On Desktop `26.1111.9664.1`, the official browser client returned an empty inventory in the resumed thread. Desktop logged an IAB backend ready for a `client-new-thread:…` session. A successful native window enumeration in that thread established the Sky transport only.

Open the original chat in the Desktop window. Check whether the browser-session log reports a ready IAB backend for that chat's session ID. Reuse the browser client in the same chat and list its browsers again. On the observed build, this action made IAB appear and a temporary tab then returned the expected HTTPS URL, page title and accessible heading. Close the temporary tab after the check.

If discovery still fails on the correct chat route, continue with the plugin's browser diagnostics and record the remaining failure. Test external Chrome separately. Record proxy inheritance from live process environments and connections.

## Windows Chrome host launched through the package alias

On Desktop `26.1117.3838` with app-package core active, the Chrome native
messaging manifest pointed to the package family's `codex-chrome-native-host.exe`
execution alias. The AppX manifest declared that alias. Desktop's
`windows_core_runtime_component_resolved` event named the packaged
`chrome-extension-host`, and Chrome launched the matching `extension-host.exe`.
Check those paths, the current extension origin, and the plugin's native-host
diagnostic before acting on older `chrome-native-hosts-v2.json` records.
Both legacy files on this machine still listed earlier versions when Chrome
successfully returned a public HTTPS page through the extension.

If the extension is installed and enabled but missing from the chat's browser
list, check the browser's own network route. In one dedicated-proxy setup,
reconnecting the native host alone did not restore discovery. Anonymous direct
requests to the extension's session and configuration endpoints timed out. After an
authorized graceful Chrome restart with those destinations proxied, the chat
discovered Chrome and read both a direct HTTPS site and a proxied HTTPS page.
A cold restart and a route change were tested together. Preserve the user's
profile and normal proxy settings when testing a per-launch route.

## Browser Smoke Target Changes or Fails Independently

A single public test page can change its DOM or fail on one network route while browser control remains healthy. On Desktop `26.1013.3656.1`, Chrome read `https://example.com/` with title `Example Domain` and multilingual body text, but a real DOM query found zero `h1` elements. The historical one-heading assertion would therefore reject a working page read. The in-app browser independently reported `ERR_CONNECTION_CLOSED` for that origin, and an explicit-proxy curl probe failed its TLS handshake; both the proxy probe and the in-app browser successfully reached the official configuration reference, whose AX tree exposed the expected page title and heading.

Record each browser, target, error and successful read separately. These observations do not identify the failing network hop or prove that Chrome and the in-app browser use the same route. Preserve certificate, authentication and request-header checks. If the failure is a connection error rather than an access restriction, one independently reachable, task-relevant public HTTPS page can distinguish a target-specific failure from total browser failure; do not silently discard the first error or use another page to bypass sign-in or policy denial.

Verify the current URL, observed title and meaningful AX/DOM content for public pages. Use a task-owned local fixture when exact selectors or input assertions are needed, and keep its result separate from external HTTPS reachability. If an error tab becomes a policy-blocked internal `data:` page, do not repeatedly bind or inspect it, print its large encoded URL, or bypass that restriction; allow normal temporary-tab cleanup. A target or DOM failure alone does not justify an MSIX repatch.

## Model Experience Is Partially Broken

Symptoms:

- The UI exposes Fast Mode, but requests do not receive priority behavior.
- A local smoke test returns an answer such as `FAST_CHECK_OK`.
- CLI or `/v1/models` exposes a model, but the Desktop picker still hides it.
- The compact blue-purple Power slider falls back to the legacy Model / Reasoning / Speed picker because the required Sol/Terra model and reasoning combinations were filtered out.
- The compact slider is present and models advertise Ultra, but Settings -> Configuration -> "Ultra in model picker slider" is disabled under `openai-custom`. In current builds the control can still depend on ChatGPT `userSettings()` and `setUltraEffortEnabled()` even though the models themselves come from the local app-server.

Checks:

- Capture the actual `/v1/responses` request made by Codex Desktop and verify `service_tier=priority` on the wire.
- If the bundled verifier reports that it did not find `service_tier`, check whether the current CLI removed `responses_websockets`. Newer CLIs can probe `/v1/models` before sending the verification request over HTTP, so the capture helper must return a usable model list, read the later `/v1/responses` body, and reject a models-only capture instead of treating it as proof of Fast Mode.
- If the upstream is CPA or another proxy, inspect the proxy-side override rules. Local capture only proves Codex sent the parameter; the proxy can still drop, rewrite, or ignore it.
- In newer Codex builds, inspect `webview\assets\read-service-tier-for-request-*.js`. A shape like `return authMethod===\`chatgpt\` ? featureRequirements?.fast_mode !== false : false` means API-key/local requests are still forced out of Fast Mode.
- Desktop `26.924.2738.0` instead has a manager-cached request gate in `app-initial-*.js`: `if(authMethod!==\`chatgpt\`&&authMethod!==\`personalAccessToken\`)return!1`. Recognize the optional PAT condition only when both comparisons reference the same captured auth local and the complete critical-priority requirements/cache structure matches. Preserve the auth lookup, requirements query, `query.setData`, and explicit `fast_mode=false` denial; do not replace the function with an unconditional true. `test-fast-mode-gate-patterns.ps1` executes the patched cached/manager/PAT layouts against four auth states, feature true/false/absent, and auth/requirements failures, and rejects mismatched auth locals.
- Inspect `webview\assets\use-service-tier-settings-*.js` independently; Fast request wiring can be correct while the UI gate remains closed, or the UI can be open while request wiring is still wrong.
- Inspect `webview\assets\model-list-filter-*.js` for Statsig-driven `available_models` filtering. Provider discovery can succeed while the frontend still removes the model before the Power slider calculates its available combinations.
- Inspect the asset containing `chatgpt-user-settings`, `model_picker_persists_ultra_effort`, and `showUltraInModelPickerSlider`. A settings control shaped like `disabled: data == null || mutation.isPending` is permanently disabled when a custom provider has no ChatGPT account user-settings response. The local TOML key alone is not enough if the build uses it only as a one-time migration flag.
- Codex Desktop `26.721.3996.0` can merge the Fast UI gate and model-list filter into `webview\assets\app-initial-*.js`. Match the same stable behavior (`isServiceTierAllowed`, `available_models`, `useHiddenModels`, and `supportedReasoningEfforts`) before concluding that the gate was removed.
- Codex Desktop `26.810.4967.0` adds a `model !== codex-auto-review` guard before the hidden-model ternary: `available?.has(model.model) === true || model.model !== codex-auto-review && (showHidden && !customProvider && authMethod !== amazonBedrock ? availableModels.has(model.model) : !model.hidden)`. An older patcher that only recognizes the parenthesized `amazonBedrock` form fails with `could not find custom model visibility filter in extracted assets`; treat that as matcher drift, not evidence that custom-model filtering disappeared.

Action:

- For CPA, add an override rule for the Codex-facing model names and force `service_tier` as a string value of `priority`.
- Patch the Fast Mode gate by removing the `chatgpt`-only branch while preserving the feature-requirement lookup, then rerun wire capture.
- Patch Ultra persistence with a guarded fallback: keep the official account API for successful ChatGPT user-settings queries, but on query failure return a local-backed state, write `show-ultra-in-model-picker-slider` locally, and do not let the one-time migration clear that local value after a failed remote write. Verify both the toggle state after restart and Ultra's presence in the actual compact slider.
- When adding support for the `26.810` visibility predicate, retain the historical conditional and `amazonBedrock` predicate shapes. Run `scripts\test-custom-model-visibility-patterns.ps1 -TemporaryRoot <D-drive-child>` before a real-package dry run so old Store builds remain patchable.
- Run the unified Model Experience dry run so the request gate, UI gate, and model filter are checked separately and only broken components are changed:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "$SkillRoot\scripts\patch_codex_fast_mode_windows_msix.ps1" -OnlyModelExperience -DryRun -OutputRoot "<large-local-build-root>"
```

- If the dry run reports any `patched` result, install the same targeted workflow from an external executor. If all three results are `already-patched`, do not rebuild the package; continue with provider/proxy and model-cache diagnosis.
- Treat proxy configuration as part of Fast Mode validation, not as optional documentation.

## UI Gate Is Still Blocking A Feature

Symptoms:

- Plugins, Goal commands, Computer Use, or "Any App" / "任意应用" appear disabled even after config changes.
- A Store upgrade moved or renamed webview asset chunks.

Checks:

- Search extracted ASAR webview assets by stable code behavior instead of fixed filenames.
- In Codex Desktop `26.721.3996.0`, Browser sidebar availability can also move into `webview\assets\app-initial-*.js`; identify it by `in_app_browser`, the experimental-features query, and the `enabled !== false` result rather than by the old `browser-sidebar-availability-*` filename.
- For Computer Use, relevant patterns include `featureName:\`computer_use\``, Statsig gate `1506311413`, `installPlugin:async`, and `openPluginInstall`.
- If old plugin gate markers such as `533078438` or `pluginDeepLinkAuthBlocked` are gone, inspect `webview\assets\plugins-page-*.js` for `openPluginInstall`, `authMethod:`, and an auth-blocked assignment shaped like `{authMethod:x}=..., y=authBlocked(x),`.

Action:

- Patch the extracted ASAR through the MSIX repack workflow.
- Do not edit `C:\Program Files\WindowsApps` in place.
- Update script search logic when asset filenames drift between Codex Desktop versions.
- If the unified command registry scores `title`, `id`, and `searchAliases`, `/goal` already matches the Goal command id and the legacy slash-command scorer does not need patching.
- For the newer plugin page auth shape, force only the local auth-blocked variable to `false`; do not require the old sidebar, skills-page, and detail-page chunks to exist.

Desktop 26.1016.6573.0 and 26.1016.8120.0 insert dotBrowserUse before the optional mcpAppsBrowserUse field in both the renderer payload and main-process receiver. The sender/receiver discovery, rewrite and patched-state patterns preserve these fields independently. Run test-desktop-feature-slot-patterns.ps1 -TemporaryRoot <test-root> to verify legacy, MCP-only, Dot-only and combined layouts, including false-value preservation and idempotence. Do not force the new Dot/MCP Apps values while repairing the five existing browser availability flags.

## Windows CUA Surface Is Missing After Runtime Verification

Symptoms:

- `install-computer-use-local.ps1 -StrictVerifyOnly` passes and the native helper pipe exists, but a fresh Desktop session still exposes no `cua.computer.*` methods.
- The plugin/runtime can be imported, while `cua.getApp` or `cua.listApps` remains absent or reports the expected Windows native-app boundary.

Checks:

- Confirm that the local runtime and helper pipe are healthy before touching the Desktop package. This ASAR case is only for a UI surface gate, not a missing runtime or broken helper.
- Extract the current `app.asar` and search `.vite\build\*.js` by content for `CUA_REPL_ENABLED_SURFACES`, `cuaReplSurfaces`, `computerUseNodeRepl`, `serviceAppPath!=null`, and the Darwin-only platform comparison. Require a unique candidate file rather than taking the first match.
- Inspect both independent conditions: the bundled Computer Use plugin exposure check and the generated CUA surface list. Fixing only one leaves the surface unavailable.

Action:

- Run the targeted patcher in dry-run mode first:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "$SkillRoot\scripts\patch_codex_fast_mode_windows_msix.ps1" -OnlyComputerUseSurface -DryRun -OutputRoot "<large-local-build-root>"
```

- Install from an external executor only after the dry run identifies both anchors. The patcher requires each original anchor exactly once, preserves Darwin behavior and Windows feature flags, and runs `node --check`. An already-patched result requires both complete unique patched gates and exactly one `CODEX_CUA_WINDOWS_SURFACE_V1` marker, with no original gates left; marker-only, partial, mixed, and duplicate layouts are rejected unchanged.
- Do not combine `-OnlyComputerUseSurface` with other targeted modes, marketplace registration, or Fast Mode verification. This mode skips the unrelated Chrome registry patch; ordinary MSIX repacking still updates integrity metadata and signs the copied package.
- After relaunch, validate the Windows window-based API (`cua.computer.list_apps`, `cua.computer.list_windows`, `cua.computer.get_window`, and `get_window_state` with screenshot/text) rather than treating the macOS-only `cua.getApp` entry point as the success criterion.
- Do not edit `C:\Program Files\WindowsApps` in place, and do not confuse this package-level fix with the separate plugin-cache surface lock repair.
- Report fixture tests and read-only installed-package inspection separately from actual Desktop restart, approval UI, accessibility, and inspected screenshot acceptance. Offline checks alone do not establish those runtime results.

## New Chat Fails With Missing inputSchema

Symptoms:

- Codex Desktop cannot create a new conversation or local task.
- The UI shows errors such as `创建任务时出错`, `启动对话时出错`, or the phrase `missing field inputSchema`.
- The newest Desktop log contains `method=thread/start` and the phrase `missing field inputSchema`.
- The failure happens before model sampling, before Computer Use app interaction, and before phone remote-control transport.

Checks:

- Inspect the newest non-empty Desktop log under `%LOCALAPPDATA%\Packages\OpenAI.Codex_2p2nqsd0c76g0\LocalCache\Local\Codex\Logs\<year>\<month>\<day>`.
- Check whether CLI/app-server smoke tests exercise the same path as Desktop. If `codex debug app-server send-message-v2 "只输出 OK"` or an equivalent `thread/start` smoke succeeds because it sends `dynamicTools:null`, it does not prove the Desktop UI path is healthy.
- Inspect whether the Desktop log mentions BrowserUseThreadConfig, app dynamic tools, or another Desktop-only setup step immediately before the failing `thread/start`.
- Extract or inspect the current ASAR and search `webview\assets\app-server-dynamic-tools-*.js`. If it returns `[{type:\`namespace\`, name, description, tools:[...]}]`, the Desktop frontend is sending the old namespace wrapper shape.
- Search the extracted asset for the flat target marker `namespace:yr,name:e.name,description:e.description,inputSchema:e.inputSchema`. If present, the dynamicTools schema patch is already applied and the root cause is elsewhere.
- Run `codex mcp list` and identify recently added or custom MCP servers, especially local servers that expose many tools. Do this before changing config, but do not disable MCP servers merely because the error text contains `inputSchema`.
- Back up `%USERPROFILE%\.codex\config.toml` before changing MCP sections.
- If evidence points to MCP, disable one suspect MCP server at a time by commenting or removing only its `[mcp_servers.<name>]` block and any `[mcp_servers.<name>.env]` subtable, then validate the TOML with Python `tomllib`.
- Run `codex exec --skip-git-repo-check --ephemeral --json "只输出 OK"` as a low-cost thread-start smoke test after each MCP isolation step.
- If CLI thread start succeeds but Desktop still fails, either Desktop is using stale app-server/MCP child processes or Desktop-only dynamicTools are malformed. Fully quit and relaunch Codex Desktop before escalating, then inspect the dynamic-tools ASAR asset.

Action:

- Treat `missing field inputSchema` as a decision point, not a single root cause. The two known branches are MCP schema incompatibility and Desktop frontend dynamicTools schema drift.
- For the MCP branch, keep the disabled MCP block commented in `config.toml` with a short dated note so it can be restored after the MCP server or adapter is repaired.
- For the Desktop dynamicTools branch, run the targeted script instead of the full default repatch:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "$SkillRoot\scripts\patch-dynamic-tools-windows-msix.ps1" -DryRun -OutputRoot "<large-local-build-root>"
powershell -NoProfile -ExecutionPolicy Bypass -File "$SkillRoot\scripts\patch-dynamic-tools-windows-msix.ps1" -Install -Launch -InstallPrerequisites -OutputRoot "<large-local-build-root>"
```

- After the dynamicTools branch, verify actual Desktop new-chat/thread creation or newest Desktop logs. CLI-only success is insufficient because CLI smoke tests can bypass Desktop `dynamicTools`.
- Do not run Phone Remote Control or Computer Use repair for this symptom unless separate logs prove those workflows are also broken.
- If a remote OAuth MCP such as Cloudflare also reports an `invalid_grant` during smoke tests, fix that separately; it is not the same failure as `missing field inputSchema` unless thread start still fails.

## Browser Use Or Chrome Still Shows Unavailable

Symptoms:

- Chrome or browser use appears installed but Codex Desktop says it is unavailable.
- The plugin list shows `chrome@openai-bundled` as installed/enabled, but browser actions do not appear or do not run.
- Desktop logs contain `browser_use_availability_resolved` with `available=false`, commonly with a reason such as `statsig-disabled`.

Checks:

- If a browser gate patch was requested, confirm the patch script logged `browser-use gate patch result` as `patched` or `already-patched`.
- Check both `%LOCALAPPDATA%\Codex\Logs` and `%LOCALAPPDATA%\Packages\<PackageFamilyName>\LocalCache\Local\Codex\Logs`. A Store installation can write to the first location. Look under `<year>\<month>\<day>` for `codex-desktop-*-<root-pid>-t*.log`. Use the live Desktop executable path to identify the package and compare event times with process start in UTC. Electron may buffer events until exit. If the event is missing, report the log check as pending, use live browser checks and recheck after the next normal or authorized exit.
- Use the current Electron session for this event. Avoid relying on an earlier session or the Rust-side `~\.codex\logs_2.sqlite`.
- Follow the [build-specific criteria](acceptance.md#browser-and-plugin-checks). On `26.1215.2850`, `26.1215.4371`, `26.1215.5372`, `26.1215.8310`, `26.1215.9514`, `26.1218.5643`, `26.1218.6710`, `26.1218.14179` and `26.1218.20922`, confirm the installed browser assets and all three fields in the same event before accepting `reason=available`. The browser pane capability check is in `979207.51aa01849c.js` on 4371 and `542412.b1f606efa5.js` on 5372, 8310 and 9514. The event is emitted by `116919.c2f0601a8e.js` on 5643 and `116919.3829c8d0e6.js` on 6710, 14179 and 20922. Check the full webview hash for stock and proxy-only packages. For supported full or model-only repairs verify the pinned targets and ASAR integrity. A stale log, `available=false`, or an unrecognized reason needs investigation. Continue by checking the Chrome extension, native host manifest, and plugin cache.
- If the log still says `statsig-disabled`, re-extract the ASAR and inspect targets for `featureName:\`browser_use_external\``, `featureName:\`browser_use\``, `browser-sidebar-availability-*.js`, `browser_use_availability_resolved`, and `.vite\build\main-*.js`.
- In Codex 26.707.3748.0, inspect whether the sender object includes `findShortcuts` between `externalBrowserUseAllowed` and `computerUse`. The patcher must preserve that field instead of requiring those fields to be adjacent.
- In Codex 26.818.2872.0, the sender and the Electron receiver both insert `browserExtensions` between `browserPane` and `externalBrowserUse`. The sender rewrite is value-only, so the new key survives into the patched text and the old adjacency-based patched-state literal stops matching: a second patch run on an already-patched install reports `browser-use-desktop-feature-sender-patch-target-not-found` even though the install is correct. Keep a bounded key slot on both sides of `browserPane` in the rewrite, the patched-state check, and the candidate-file detector. `scripts/test-desktop-feature-slot-patterns.ps1` pins the slot and no-slot shapes.
- In Codex 26.707.8479.0, the Electron receiver can compute the Windows override with parameterized minified variables instead of the older fixed `i` platform variable. Match the `CODEX_ELECTRON_ENABLE_WINDOWS_COMPUTER_USE` conditional by structure and preserve its Computer Use behavior while adding the browser-use overrides.
- In Codex 26.707.8479.0, the plugin page can insert workspace/account-derived assignments between the `authMethod` hook and the auth-blocked variable. Use the subsequent `kind===\`manage\`` route assignment as a bounded structural anchor instead of requiring the blocked call to be adjacent to `authMethod`.
- Check the native messaging host manifest at `%LOCALAPPDATA%\OpenAI\extension\com.openai.codexextension.json` and the registry key `HKCU\Software\Google\Chrome\NativeMessagingHosts\com.openai.codexextension`.
- Check that `codex plugin list` reports `chrome@openai-bundled` as `installed, enabled`, and that the cached plugin path under `%USERPROFILE%\.codex\plugins\cache\openai-bundled\chrome` exists.

Action:

- Reapply the MSIX patch when `browser_use_availability_resolved` is still `statsig-disabled`.
- When the gate is open but browser setup fails before discovery, check the browser-client trusted hash before reinstalling an already healthy extension or native host.
- Validate with a real browser smoke test, not just plugin-list output. A minimal test opens a temporary tab at a task-relevant public HTTPS page, confirms its final URL, observed title and meaningful visible content through the extension backend, then closes the tab. See "Browser Smoke Target Changes or Fails Independently" for target failures and page changes.
- Report Desktop availability and actual navigation separately. If navigation times out, check the same temporary tab for its final URL, title and meaningful page content before opening a duplicate. Record the timeout even if the page subsequently loads. A tab ID alone cannot establish success.

## Browser Client Lacks Privileged Node REPL Capabilities

Desktop `26.1029.7803.0` removes both legacy missing-browser-client-path
diagnostics while retaining schema-2 native-host registration. The previous
local installer therefore rejected the package with `missing=browser-client
path hint` before refreshing stale browser AX assets. In this layout, require
the paired `browserClientPath` / `browserServicePath` assignments using the
same join function and plugin root, the expected packaged client/service
filenames, the schema-2 app-server entry and the existing chunked-message
protocol marker. Scan with bounded buffers (the observed ASAR exceeds 680 MiB),
including matches across read boundaries. Do not accept the field names alone.
The packaged/cache client hashes and both native-host state-file checks remain
required. This is diagnostic compatibility, not a client-byte, authentication,
or Desktop gate override. On the contributor's package, local refresh then
passed core strict verification and Sky `0.7.17` window enumeration; this does
not establish Chrome navigation, native screenshot/input or proxy routing.

Symptoms:

- Importing the current bundled `scripts\browser-client.mjs` fails immediately with `Browser use requires privileged node_repl capabilities` before browser discovery, tab listing, or Chrome native-host communication.
- The model-written JavaScript cell exposes ordinary `nodeRepl` fields such as `cwd`, `env`, `requestMeta`, `write`, `setResponseMeta`, and `emitImage`; that root object intentionally does not expose `nodeRepl.config`.
- Chrome can still be installed and running while the extension, native-host manifest, registry entry, and app-server paths all pass their official diagnostics.

Checks:

- Do not classify the task as unprivileged from the root cell's `nodeRepl` properties alone. Legacy Node REPL builds inject the privileged bridge only into a browser-client module whose SHA-256 matches `NODE_REPL_TRUSTED_BROWSER_CLIENT_SHA256S`; `26.814`-style Desktop builds instead deliver the packaged client path through the official Chrome native host.
- Compare the installed package's `plugins\chrome\scripts\browser-client.mjs` SHA-256 with the active stable marketplace and versioned cache copies. Any byte rewrite changes the hash and makes the browser client run in the ordinary untrusted module context.
- On a legacy build, confirm the packaged browser-client SHA-256 appears in the current installed `app.asar` trusted browser-client list. In Codex 26.803.10989.0, the packaged hash was `8676FACA...C3B8FC`; a prior local rewrite that replaced `import{env as ...}from"node:process"` with `processShim.env` produced `0E1F364D...6AFF7A0` and caused this exact failure.
- On a `26.814`-style build with no ASAR hash, require all native-host contract markers (`browserClientPath`, `browserServicePath`, `codex-host-chunked-message-v1`, and the native-host missing-path diagnostic). Then verify that `extension-host-config.json` points to the stable current-version packaged client and that both schema-2 state files bind `browserClientPath` plus `browserServicePath` to that same stable cache. A partial marker set or client-only v2 entry is not enough.
- If the failure names `Trusted RPC dependency must resolve within a configured trusted code path` and the named C-drive cache is a junction, resolve the junction target before comparing roots. Node validates the physical D-drive target, while an unpatched `26.814` Desktop regenerates `NODE_REPL_TRUSTED_CODE_PATHS` from only `CODEX_HOME` and runtime `node_modules`, overwriting a one-time config edit on restart.
- Run the current Chrome plugin's read-only diagnostics with the matching current CUA Node runtime: `scripts\chrome-is-running.js --browser chrome --check`, `scripts\installed-browsers.js --json`, `scripts\check-extension-installed.js --browser chrome --json`, and `scripts\check-native-host-manifest.js --browser chrome --json`.
- If the side panel previously reported a missing `nodePath`, separately verify the current `extension-host-config.json` contains existing `codexCliPath`, `nodePath`, and `nodeReplPath` values, and rerun `install-computer-use-local.ps1 -StrictVerifyOnly`.
- Keep this error distinct from `Chrome browser is unavailable`, a missing or disabled extension, a bad native-host registry path, missing origins, and the side-panel `nodePath` manifest error. A missing privileged task capability occurs before those transports are used.

Action:

- Do not patch `browser-client.mjs`, fabricate `nodeRepl.config`, or add the modified hash to `app.asar`. Preserve the vendor trust contract instead.
- Run `install-computer-use-local.ps1 -VerifyOnly`. The repair restores the exact packaged browser-client bytes into the stable marketplace and versioned cache; `-StrictVerifyOnly` requires those hashes to match and validates either the legacy ASAR hash contract or the complete `26.814` native-host path contract.
- For an external physical cache root, require the installer to set the resolved marketplace/cache roots in the user-level `NODE_REPL_TRUSTED_CODE_PATHS`, then run the full MSIX patcher and require `CODEX_NODE_REPL_TRUSTED_PATHS_V1` in the installed ASAR. After restart, the Desktop-generated config must contain the original roots plus the physical external roots; only then retry browser setup.
- Reset the current Node REPL kernel after repair, import the active cached browser client, require `setupBrowserRuntime()` to succeed, and confirm `agent.browsers.get("chrome")` returns the real Chrome extension backend.
- Finish with a real public HTTPS page read through the Desktop browser channel: verify the final URL, observed title and meaningful visible content, then close the temporary tab. Fixed selector assertions require a task-owned fixture; third-party page structure is not a runtime contract.
- If the official diagnostics fail, repair the concrete extension/native-host problem instead and rerun the same diagnostics before attempting browser-client setup again.

## Core Strict Check Rejects a Trusted Parent Directory

When core strict reports `config.toml Node REPL trusted paths do not include the stable physical root`, inspect the configured directory coverage. The Node REPL runtime canonicalizes trusted roots and accepts their descendants. Desktop can regenerate the config with `CODEX_HOME` as a trusted parent, covering a marketplace located beneath that home. The former exact-string comparison rejected that valid configuration after restart.

The checker now resolves physical directory identities and compares case-insensitive prefixes with directory boundaries. Both the generated configuration and the user environment must cover each required root. Physical roots outside `CODEX_HOME` require the persisted external-trust ASAR marker, including marketplace junctions whose targets escape the home directory.

Run `test-node-repl-trusted-coverage.ps1 -TemporaryRoot <local-test-root>` in Windows PowerShell 5.1 and PowerShell 7, followed by `test-node-repl-trusted-config.ps1` and `test-chrome-native-host-v2-state.ps1`. The coverage suite exercises exact roots, trusted parents, aliases, misleading sibling prefixes, missing/relative roots and external-marker enforcement through production functions. Repeat core strict against the existing configuration to verify the diagnostic repair.

## Computer Use Settings Says Plugin Unavailable

Symptoms:

- Computer Control settings shows `Computer Use 插件不可用`.
- Desktop logs contain `computer-use native pipe startup failed` and `missing-helper-path`.
- `codex plugin list` may show bundled plugins missing, disabled, or marketplace load errors.
- The failure comes back after fully quitting Codex Desktop and reopening it.
- A previous repair attempt made Codex Desktop exit or disappear because the agent ran the full MSIX repack for a local plugin/cache problem.

Checks:

- Run `codex plugin list` before package operations. If `sites@openai-bundled`, `chrome@openai-bundled`, `browser@openai-bundled`, or `computer-use@openai-bundled` are missing, disabled, or blocked by a marketplace snapshot error, treat that as local bundled marketplace evidence first.
- Run `scripts\install-computer-use-local.ps1 -StrictVerifyOnly` before package operations. A failure on a stale Chrome native messaging manifest, missing `latest` link, missing helper path, missing plugin file, or `@oai/sky` import/runtime path is local repair evidence.
- Read `[marketplaces.openai-bundled].source` from `config.toml`, then inspect `.agents\plugins\marketplace.json` under that root and compare its names with the current package manifest. Descriptor presence means available, not installed. A materialized set that is smaller than the package manifest is not automatically a defect; see the account-gated bundled descriptor case below before repairing it.
- Inspect `plugins\computer-use` under the marketplace root that `config.toml` actually points at. Keep two things separate: a stable plugin *cache* must never be built by copying from the mutable `.tmp\bundled-marketplaces` mirror, but on codex-cli 0.149+ the *configured* `[marketplaces.openai-bundled].source` must be the reserved `.tmp\bundled-marketplaces\openai-bundled` root, because the CLI rejects that reserved name from any other source. Do not rewrite a reserved-root source to a stable root as a "fix".
- Inspect running `extension-host` processes whose paths are under `%USERPROFILE%\.codex\plugins\cache\openai-bundled`.
- Inspect `%USERPROFILE%\.codex\chrome-native-hosts.json`; remove stale entries whose `extensionHostPath` or `browserClientPath` points to a missing file.
- If the browser files and versioned cache exist but `codex plugin list` still reports `browser@openai-bundled` as `not installed`, do not treat another direct TOML write as a durable install. Desktop reconciliation can prune that enabled entry again because the CLI install record was never created.
- If `codex plugin marketplace add` fails with `invalid marketplace file ...marketplace.json: expected value at line 1 column 1`, read the first three bytes of that file before suspecting its contents. A UTF-8 BOM makes the Rust JSON parser reject the whole document, and comparing the file with its source is misleading because PowerShell reads a BOM-prefixed file back without complaint.

Action:

- Do not start with the full MSIX repack for this symptom class. The full repack removes and reinstalls the `OpenAI.Codex` package and can make the running Desktop app disappear; use it only after evidence shows a Desktop ASAR/UI gate is still closed.
- Stop only those bundled `extension-host` processes when they are locking the bundled marketplace mirror.
- Rerun `scripts\install-computer-use-local.ps1`.
- Let the repair register `browser@openai-bundled` through `codex plugin add ... --json` after the local marketplace is complete. On Windows, invoke a user-accessible CLI shim such as the npm `codex.cmd`; do not execute the protected `WindowsApps\...\resources\codex.exe` path directly.
- Write every marketplace JSON as BOM-less UTF-8. `Set-Content -Encoding UTF8` emits a BOM on PowerShell 5.1, so a rewrite step can corrupt the registered copy while the source file stays valid; use `[System.IO.File]::WriteAllText` with `UTF8Encoding($false)`.
- If the copy fails because a file under `.tmp\bundled-marketplaces\openai-bundled` disappears mid-read, treat it as Desktop reconciliation racing the repair. Stable plugin caches must be sourced from the installed package; only the locally modified Computer Use runtime is overlaid afterward.
- Restart Codex Desktop.
- Confirm the latest Desktop log ends with `computer-use native pipe startup ready`.
- If `-StrictVerifyOnly` fails because `plugins\cache\openai-bundled\computer-use\latest\.codex-plugin\plugin.json` is missing, run `-VerifyOnly` once to rebuild the cached plugin and `latest` link, then rerun `-StrictVerifyOnly`.
- In Codex 26.707.8479.0, the Computer Use install-flow gate can move to `plugin-detail-page-utils-*.js`, where the install operation is identified by the `install-plugin` RPC rather than a literal `installPlugin:async` property. Use `openPluginInstall` plus the three-entry `.available` tuple to locate the gate.
- In Codex 26.707.8479.0, the main bundle can ship a native Windows copy path through `copyDirectoryAllowDecryptedDestinationOnEncryptionFailure` in `windows-file-copy-*.js`. Do not inject the legacy byte-stream fallback when this helper is present; only patch the separate `sites` descriptor availability if it remains gated.
- If Desktop logs show `not_in_bundled_marketplace_plugin_names` uninstalling `sites@openai-bundled`, inspect whether bundled descriptor filtering dropped `sites` because `features.sites` is false. Use the targeted bundled marketplace copy patch; do not run the phone remote-control workflow or a broad MSIX repatch for this symptom alone.
- Escalate to the MSIX workflow only if local repair succeeds but logs or extracted ASAR checks still show settings/UI availability gates are blocking Computer Use or browser_use, such as `browser_use_availability_resolved` with `reason=statsig-disabled` or Computer Use/Any App disabled by a Desktop gate.

## Bundled Marketplace Drops Sites After Restart

Symptoms:

- `sites@openai-bundled` disappears or is disabled after Codex Desktop restarts.
- Desktop logs show `not_in_bundled_marketplace_plugin_names` for `sites@openai-bundled`.
- Desktop logs show bundled marketplace `pluginNames` without `sites`, commonly `["browser","chrome","computer-use","latex"]`, even though the package resources contain a `sites` plugin.
- `browser`, `chrome`, or `computer-use` may still be present, so a Computer Use-only verification can pass while the bundled marketplace still keeps uninstalling `sites`.

Checks:

- Inspect newest Desktop logs for both the expected and broken plugin-name sets:

```powershell
$root = Join-Path $env:LOCALAPPDATA 'Packages\OpenAI.Codex_2p2nqsd0c76g0\LocalCache\Local\Codex\Logs'
Get-ChildItem -LiteralPath $root -Recurse -File |
  Sort-Object LastWriteTime -Descending |
  Select-String -SimpleMatch -Pattern 'pluginNames=["sites","browser","chrome","computer-use","latex"]','pluginNames=["browser","chrome","computer-use","latex"]','not_in_bundled_marketplace_plugin_names' |
  Select-Object -First 20
```

- Inspect the extracted main bundle or live ASAR for `isAvailable:({features:e})=>e.sites` near the bundled plugin descriptors. That shape means package resources can contain `sites`, but runtime filtering can still remove it when `features.sites` is false.
- Confirm that every descriptor declared by the current package has a matching plugin directory and identical descriptor version under the stable root, and that the CLI installed-or-available JSON reports that same version. Do not install or enable optional plugins merely to make this check pass; use `-StrictVerifyOnly -VerifyAllBundledPluginsAvailable` for structured availability validation.
- For Chrome native-host failures, compare the manifest's `allowed_origins` with the top-level `extensionIds` in the current versioned Chrome cache's `scripts\extension-ids.json`, even when the manifest host `path` is already correct. If the side panel says `Codex app-server manifest entry is missing required path nodePath`, require `extension-host-config.json` beside the current `extension-host.exe`; its `codexCliPath` must match the installed package CLI by content, and `nodePath` / `nodeReplPath` must come from the same current `cua_node` runtime. Then inspect both `%LOCALAPPDATA%\OpenAI\Codex\chrome-native-hosts-v2.json` and `%USERPROFILE%\.codex\chrome-native-hosts-v2.json`: each must have a schema-2 entry for the current Chrome plugin version, both current extension IDs, the official per-field NUL-separated SHA-256 identity, installed-package `resourcesPath`, and all required existing runtime/cache paths. Old-only v2 files or a current-looking entry with an incorrectly flattened identity can reproduce this error even when the outer manifest and host config are correct. Normal repair must call the current plugin's official `installManifest.mjs` and atomically synchronize both v2 files; `-StrictVerifyOnly` must reject origin, registry, config-schema, v2-schema, identity, missing-path, stale-runtime, and mutable-cache drift.

Action:

- Use the targeted bundled marketplace patch with `-OnlyBundledMarketplaceCopy` and a non-system `-OutputRoot` when the user is avoiding C: drive pressure.
- After install and relaunch, run `scripts\install-computer-use-local.ps1 -VerifyOnly` to rebuild the local mirror/cache, then `-StrictVerifyOnly`.
- If `sites` is available but not installed, `install-computer-use-local.ps1 -VerifyOnly` must leave it uninstalled. If it was already installed, the repair may refresh its stable cache while preserving that state.
- Verify recent logs show the five-plugin set and no new `not_in_bundled_marketplace_plugin_names` for `sites`.
- Do not run Phone Remote Control scripts for this class. Do not run a full Fast/browser/Computer Use repatch unless separate logs show a closed Desktop gate such as `reason=statsig-disabled`.

## Legacy 26.825 Account-Gated Bundled Descriptor Gaps

This case applies to the recorded `26.825.6671.0` layout and its complete platform/account predicates. It does not establish that every later `browserUseTinysky` predicate must remain closed. For the supported modern Code Review and unified CUA predicates, use "Desktop 26.1007 Filters Optional Bundled Marketplace Entries" below. Keep `user-writing` account authentication and unknown platform/account gates intact.

Symptoms:

- `scripts\install-computer-use-local.ps1 -StrictVerifyOnly -VerifyAllBundledPluginsAvailable` throws `stable bundled marketplace descriptor set does not match the installed package: unified-computer-use:<=,user-writing:<=`.
- The stable/materialized `openai-bundled` marketplace has fewer descriptors than the installed package resources. On Codex Desktop `26.825.6671.0` the package ships ten (`browser`, `chrome`, `codex-app-tools`, `computer-use`, `deep-research`, `latex`, `sites`, `unified-computer-use`, `user-writing`, `visualize`) while Desktop materializes eight, dropping `unified-computer-use` and `user-writing`.
- Every plugin the repair actually needs (`browser`, `chrome`, `computer-use`) is present, installed, and enabled, and `-StrictVerifyOnly` alone passes.

Checks:

- Compare the two manifests directly instead of trusting the switch's error text:

```powershell
$pkg = Get-AppxPackage -Name OpenAI.Codex | Sort-Object Version -Descending | Select-Object -First 1
$a = (Get-Content -Raw -LiteralPath (Join-Path $pkg.InstallLocation 'app\resources\plugins\openai-bundled\.agents\plugins\marketplace.json') | ConvertFrom-Json).plugins.name | Sort-Object
$b = (Get-Content -Raw -LiteralPath (Join-Path $env:USERPROFILE '.codex\.tmp\bundled-marketplaces\openai-bundled\.agents\plugins\marketplace.json') | ConvertFrom-Json).plugins.name | Sort-Object
"package=$($a.Count) materialized=$($b.Count)"
(Compare-Object $a $b | Where-Object SideIndicator -eq '<=').InputObject
```

- Inspect the extracted main bundle for each missing descriptor's `isAvailable` predicate. A descriptor filtered by an account-side feature flag reads like `isAvailable:({features:e})=>e.browserUseTinysky` for `unified-computer-use` and `isAvailable:({features:e})=>e.userWriting` for `user-writing`, and the shipped defaults include `browserUseTinysky:!1`.
- Check whether the missing descriptor could work at all on this platform. `unified-computer-use` is declared `hidden:!0`, and its resolver returns an empty set on Windows because it gates on `platform===\`darwin\``. `user-writing` declares `authentication: ON_INSTALL` and its Statsig gate additionally requires a ChatGPT-account user setting such as `user_writing_variant=direct-connectors`.
- Confirm this is account-side, not local corruption: the required plugins load, `codex plugin list` shows them `installed, enabled`, and no `not_in_bundled_marketplace_plugin_names` line removes an already-installed plugin.

Action:

- Treat an account-gated descriptor gap as expected, not as a repair target. A third-party provider or API-key account cannot load the ChatGPT user settings these flags depend on, so Desktop will keep materializing the smaller set after every restart and repatch.
- Do not use `-VerifyAllBundledPluginsAvailable` as the acceptance gate on such an account. Verify the specific plugins the requested repair needs, and record the gap plus its cause in the report.
- Do not try to force the descriptors in with `CODEX_ELECTRON_DESKTOP_FEATURE_OVERRIDES`; that override is read only by the Dev flavor and is ignored by a Store/Developer-signed package. Forcing these two descriptors would require another ASAR edit for a hidden macOS-only surface and an account-authenticated surface, so the benefit is zero while the risk is not.
- Do not run a bundled marketplace repatch, Computer Use repair, or Phone Remote Control workflow for this symptom alone.

## Computer Use Task Fails Before App Interaction

Symptoms:

- A Computer Use task stops before touching any app or window.
- The visible result says `Computer Use native pipe is unavailable`.
- The plugin or Node REPL error mentions `Package subpath ... is not defined by "exports"`.
- The plugin or Node REPL error mentions `Module not found: @oai/sky`, missing `setupComputerUseRuntime`, or an internal `computer_use_client_base` import failure.
- The failure starts immediately after a Codex Desktop or bundled plugin update.

Checks:

- Inspect the installed package with `Get-AppxPackage -Name OpenAI.Codex | Select-Object Version,SignatureKind,InstallLocation`.
- Check both `app\resources\app.asar` and `app\resources\codex.exe` under the current `InstallLocation`. Do not assume `codex.exe` being a PE file means the ASAR route is gone.
- Inspect the installed Computer Use descriptor first. If it ships `scripts\computer-use-client.mjs`, inspect the matching cache copy; if it is descriptor-only, inspect the versioned `.codex-plugin\plugin.json` and independent `%LOCALAPPDATA%\OpenAI\Codex\runtimes\cua_node` `@oai/sky` entry instead.
- Inspect `%LOCALAPPDATA%\OpenAI\Codex\runtimes\cua_node\*\bin\node_modules\@oai\sky\package.json`, especially the `exports` map. Newer runtime packages may export only `"."`, which breaks deep bare imports from plugin scripts.
- Inspect `%USERPROFILE%\.codex\config.toml` for stale `[mcp_servers.node_repl.env]` entries named `SKY_CUA_NATIVE_PIPE` or `SKY_CUA_NATIVE_PIPE_DIRECTORY`.

Action:

- Run `scripts\install-computer-use-local.ps1 -VerifyOnly` to rebuild the local bundled plugin mirror, stable cache links, CUA runtime overlay, Chrome native host paths, and config cleanup.
- Run `scripts\install-computer-use-local.ps1 -StrictVerifyOnly` immediately after. Legacy layouts require `client import ok` and `helper transport ok`; descriptor-only layouts require `runtime import ok` with a real `sky.list_windows` array result.
- If `-StrictVerifyOnly` fails because a cache link or plugin file is missing, rerun `-VerifyOnly` once, then rerun `-StrictVerifyOnly`.
- In 26.609-style caches, `browser\latest` or `chrome\latest` may be absent while the versioned cache directory still exists. Do not treat that as a Computer Use failure by itself; require the versioned browser/chrome plugin manifests and only validate a support-plugin `latest` junction when it exists.
- If verification succeeds but Desktop still reports native pipe unavailable, fully quit and relaunch Codex Desktop, then inspect the newest Desktop log for `computer-use native pipe startup ready`.
- Only consider a full MSIX repack when Desktop logs or UI evidence show a closed feature gate. Do not patch `resources\codex.exe` or the ASAR just because the immediate failure is an `@oai/sky` package export/import error.

## Bundled Computer Use Skill Calls A Missing Sky Documentation API

Symptoms:

- A new Computer Use task stops at its initialization guidance before it reads or controls a window.
- The bundled `computer-use` skill tells the agent to call a Sky documentation helper, but the JavaScript call reports that the method is not a function or undefined.
- The installed descriptor-only plugin has a working `sky.list_windows()` export while its bundled skill names a different, unavailable method.

Checks:

- Import the current `@oai/sky` package from `%LOCALAPPDATA%\OpenAI\Codex\runtimes\cua_node\*\bin\node_modules` and enumerate the actual `sky` methods. Do not infer the API from a cached skill alone.
- Treat the bundled Computer Use skill and its referenced `docs\api.md` as one contract. Newer descriptor-only bundles can keep only initialization in `SKILL.md` and move `list_windows`, `get_window_state`, and `activate_window` signatures into `docs\api.md`; do not force an older overlay merely because those call examples are absent from the skill entrypoint.
- For the documented `@oai/sky` 0.6.2 Window2 profile, the supported read path is `sky.list_windows()` followed by `sky.get_window_state({ window, include_screenshot, include_text })`; `window` is the object returned by `list_windows`, not just its id.
- Read `dist\project\cua\sky_js\src\targets\windows\internal\computer_use_client_base.d.ts` when the runtime API is uncertain. It is the local contract for `activate_window`, `get_window_state`, and `list_windows` in this profile.
- Keep this distinct from `node_repl exec context not found`, native-pipe startup, screenshot-helper, or Chrome native-host failures. A stale skill can block an agent before any of those runtime paths are exercised.

Action:

- Run `scripts\install-computer-use-local.ps1 -VerifyOnly`. For the exact recognized `@oai/sky` 0.6.2 type profile, it applies a local skill overlay in the stable marketplace and versioned cache that uses the real Window2 calls. The overlay is not applied to an unknown future profile or a skill that no longer contains the recognized stale prompt.
- Run `scripts\install-computer-use-local.ps1 -StrictVerifyOnly` afterward. Strict verification permits only this one intentional cache difference from the installed package and requires the current `list_windows`, `get_window_state`, and `activate_window` workflow; a future upstream skill that already has that workflow is accepted without a local marker.
- Do not edit the protected WindowsApps copy. The next local repair rebuilds the stable cache from the package and reapplies the guarded overlay.

## Computer Use Cross-Call Approval Loses Node REPL Context

Symptoms:

- `sky.list_windows()` succeeds, but a later `sky.get_window_state()` or `sky.activate_window()` call fails with `Error: node_repl exec context not found`.
- Resetting the JavaScript kernel appears ineffective when the agent again enumerates windows in one `node_repl` call and captures the selected window in a later call.
- A fresh kernel can enumerate and capture in one combined call, while the same persistent helper fails when capture or app approval moves to the next call.
- `include_screenshot:false, include_text:true` can fail with the same error, so this is not necessarily image decoding, PNG writing, or the Windows Graphics Capture backend.

Checks:

- Reproduce against a stable, visible, restored window and record its current HWND owner, title, process ID, and non-trivial bounds. Do not use an exited process, a stale handle, or a minimized `160x28` window as the deciding test.
- Compare a combined `list_windows` plus `get_window_state` call with two separate calls in the same persistent JavaScript kernel. On the affected `@oai/sky 0.6.2` transport, the long-lived helper's stdout listener inherits the first call's `AsyncLocalStorage` store; a later app-approval callback then reaches `nodeRepl.config.createElicitation` with a stale execution ID.
- Run `scripts\patch-computer-use-node-repl-context.ps1` without `-Install`. The documented source profile is original SHA-256 `6423BA83...702B7C` and patched SHA-256 `3600AC24...5BB60A`. Treat any other hash as unknown even when a nearby source fragment looks similar.
- Test `nodeRepl.emitImage` independently when useful. A working direct image emission plus text-only Computer Use failure points away from the outer image-return channel.
- Keep this separate from the Windows 10 `SetIsBorderRequired` / `0x80004002` helper profile, invalid window geometry, a target process that exited, and Chrome native-host state.

Action:

- Run `scripts\install-computer-use-local.ps1 -VerifyOnly`. For the exact known original transport, normal repair installs the hash-guarded source patch and stores the verified original under `.codex\backups\computer-use-node-repl-context`; `-StrictVerifyOnly` remains read-only and rejects the known unpatched state.
- Reset the current `node_repl` JavaScript kernel after installation so the next `@oai/sky` import loads the patched module. The patch captures `AsyncLocalStorage.snapshot()` for each helper request and restores that request context before running its app-approval callback.
- Validate in separate calls: enumerate a controlled window, then in at least two later calls activate it and request screenshot plus accessibility state. Require real images with the expected target title/content and normal dimensions; the existence of a PNG or a returned `Window` object is not enough.
- Re-check the foreground window immediately before capture. The current native helper can return visible pixels from an occluding foreground window when focus drifts, so activate the intended target immediately before the state request and inspect the image content rather than trusting metadata alone.
- Unknown helper transport hashes remain untouched. Do not copy this source transformation onto another `@oai/sky` build, edit WindowsApps in place, run a full MSIX repack, repair Chrome, or enter the Phone Remote Control workflow unless separate evidence requires it.

## Computer Use Acceptance From An External Executor Without node_repl

Default to the non-interactive verification in `SKILL.md`: strict runtime checks and window enumeration. Do not launch a test app, change focus, capture unrelated desktop content, or inject input as routine repair acceptance. The capture/input procedures below apply only to an explicitly authorized diagnostic and are not required to finish an ordinary repair. A missing live test is a reported evidence limit, not a reason to take over the user's desktop.

Symptoms:

- The repair ran from external PowerShell, VS Code, or another agent environment, so no Desktop `node_repl` JavaScript kernel is available to perform real acceptance.
- `-StrictVerifyOnly` passes with `runtime import ok`, but that only proves `list_windows`; no screenshot has been inspected.
- A first attempt from a plain `node.exe` process fails with `Computer Use requires app approval but elicitations are unavailable`. Adding the approval stub before importing sky then fails differently, with `sky requires node_repl; configure NODE_REPL_TRUSTED_SERVICES`, so the two errors are an ordering problem rather than two separate defects.
- With `CODEX_CLI_PATH` unset or empty and no `codex.exe` on the process `PATH`, `list_windows` fails with `failed to launch codex app-server: program not found`, `list_apps` fails identically, and Codex Desktop keeps running normally the whole time.
- `scripts\install-computer-use-local.ps1 -StrictVerifyOnly` still reports `runtime import ok` against the same runtime, because it sets `CODEX_CLI_PATH` around its own check while your shell leaves it unset.
- A `click({ window, element_index })` fails with `call get_window_state before using this window`, even though a separate short-lived process captured that same window seconds earlier.
- `get_window_state` fails with `window is minimized; call activate_window, refresh with get_window, then retry get_window_state`, while an external probe of the same window reports `IsIconic` as false, so the two readings look contradictory.
- The acceptance target minimizes itself or loses focus in the middle of a scripted run, and the driver had chosen its `element_index` by matching a substring of the accessibility tree text.

Checks:

- Drive the official runtime export directly with the current CUA runtime's own Node, not a system Node:

```
%LOCALAPPDATA%\OpenAI\Codex\runtimes\cua_node\<runtime-id>\bin\node.exe
%LOCALAPPDATA%\OpenAI\Codex\runtimes\cua_node\<runtime-id>\bin\node_modules\@oai\sky\dist\project\cua\sky_js\src\index.js
```

- Attribute `failed to launch codex app-server: ...` to the caller's environment rather than to the helper binary, because sky routes these calls through the bundled `@oai\sky\bin\windows\codex-computer-use.exe`, that helper spawns `<CODEX_CLI_PATH> app-server` as a direct child, and the failure arrives as a helper JSON-RPC error response, so the helper started correctly and only its child did not. `list_apps` fails identically, so the fault is not specific to `list_windows`.
- Read the detail after the colon, because the prefix is identical for every cause: an unset or empty variable with no `codex.exe` on `PATH` gives the fixed literal `program not found`, a wrong path gives `(os error 3)`, the WindowsApps package copy gives `(os error 5)`, and a `.ps1` shim gives `(os error 193)`. Match the `(os error N)` number rather than the surrounding Windows text, which arrives in the console locale.
- Do not trace this message through the JavaScript, because `CODEX_CLI_PATH`, `app-server`, and `failed to launch codex app-server` exist only in the native helper, and `computer_use_client.js` passes no `helperEnv`, so the helper inherits your process environment unchanged.
- Respect the module's load-order contract. `sky.js` snapshots `globalThis.nodeRepl` at module top level and has three branches: `undefined` means create a local client against the helper binary, defined without a `rpc` function means throw `sky requires node_repl`, and a real `rpc` means use the trusted RPC path. So `import` the entry and touch an export such as `sky.list_windows` while `globalThis.nodeRepl` is still `undefined`, and only assign the stub afterwards.
- Satisfy the separate approval contract. `helper_transport.js` reads `globalThis.nodeRepl` at call time and requires a non-empty `config` plus a `createElicitation` function, otherwise the helper's `approvalRequest` (for example `Allow Codex to use ChatGPT?`) surfaces as `Computer Use requires app approval but elicitations are unavailable`. Assign `globalThis.nodeRepl = { config: {}, createElicitation: async (req) => ({ action: ... }) }` after the import, accept only the intended `req.meta.tool_params.app`, decline everything else, and log every request that was answered.
- Use the real object shapes: `activate_window({ window: { app, id } })` and `get_window_state({ window, include_screenshot: true, include_text: true })`. A bare window id fails with `window.app must be a non-empty string and window.id must be an integer >= 0`. There is no screenshot method; images arrive as `state.screenshots[].url` data URLs whose media type is commonly `image/jpeg`, so parse the media type instead of assuming PNG.
- For an authorized capture test, use a stable agreed target and inspect the image content, dimensions, and origins. Separate short-lived processes can exercise independent read calls. Do not infer correctness from accessibility-tree size or automatically activate a target for a background check.
- Attribute `call get_window_state before using this window` to the helper child process rather than to your load order, because the string exists only in `codex-computer-use.exe` and searching the sky JS sources for it finds nothing. One shared precondition emits it and guards four helper RPCs, `click_element`, `scroll_element`, `set_value`, and `perform_secondary_action`, so every `element_index` call against a fresh helper fails identically and not only `click`.
- Keep its two siblings distinct: `window changed; call get_window_state before using this window` means the captured state belongs to another window, and `window bounds changed; call get_window_state before using this window` means the target moved or resized since capture.
- Require both halves of the captured state before an `element_index` click, because indexes come only from the accessibility tree while the click point comes only from the captured screenshot viewport, and a bare `get_window_state({ window })` returns `accessibility: null` since `include_text` defaults to false and `include_screenshot` to true. A helper holding no captured viewport answers `coordinate input geometry is unavailable`, which also blocks coordinate `click`, `drag`, and `scroll` while `set_value` and `perform_secondary_action` keep working.
- Anchor an `element_index` choice on the element role plus its full label rather than a loose substring match over tree lines, because the accessibility tree lists the minimize, restore, and close caption buttons as ordinary indexed elements under whatever names the machine's UI language uses.
- Read `window is minimized; call activate_window, refresh with get_window, then retry get_window_state` as a live Win32 verdict rather than a stale cache, because every `get_window_state` rebuilds the snapshot from DWM extended-frame bounds with a `GetWindowRect` fallback, `IsIconic`, the cloak attribute, and `IsWindowVisible`. The gate that fails is that the window has no usable bounds at that moment, and `IsIconic` only picks the wording, so the same state reports `window is not a usable app window` when it is false.
- Do not treat `IsIconic` returning `False` in an external PowerShell probe as proof the helper is wrong, because the two readings can describe different handles or different moments and a cross-process `ShowWindow` is not applied synchronously.
- Do not infer from a successful `click` or `type_text` that capture will work, because the input paths activate and restore their target first while `get_window_state` restores nothing.
- Treat coordinates as window-relative logical pixels, because `types\window2\Click.d.ts` documents `x`/`y` as window-relative and `Screenshot.d.ts` declares `width`/`height` in logical pixels: on a 150%-scaled display, for example, a maximized-window capture decoded to the logical work-area size rather than the physical panel size, so no DPI factor belongs in the arithmetic.
- Do not add a DPI factor because a probe process reports 100%, since a DPI-unaware process sees virtualised 96-DPI metrics whatever the real setting.
- Confirm which capture you measured before assuming its pixels map 1:1 onto those coordinates, because `state.screenshots` is an array of bounded captures of the window and of related transient UI such as a dropdown, each with its own `zIndex` and with `originX`/`originY` documented as a screen origin. Decode the image and compare its real pixel size against the reported `width` and `height`.
- Read the helper's rejection text before calling a mis-click a coordinate-space problem, because `point (x, y) is outside window bounds { ... }`, `point (x, y) is outside viewport { ... }`, `point (x, y) is over <process>, not target window <...>`, and `window bounds changed before coordinate input` each name a different fault, and passing a `screenshotId` switches the check from window bounds to that screenshot's viewport, whose origin need not be zero. A point covered by the always-on-top taskbar is refused by that hit test rather than clicked, and a maximized window is sized to the work area, so its bottom row has no margin before the refusal triggers.
- Do not read a target that minimizes itself mid-run as evidence of a stray coordinate click, because that hit test refuses a taskbar point instead of clicking it, while a loose `element_index` match can select the minimize caption button.
- The runtime also exposes input and window-management methods. Their presence does not authorize calling them: default verification uses only enumeration, and external-process execution does not make input or focus changes non-disruptive. Do not open the Desktop model picker or another app as an automatic acceptance step.
- Drop `a growing accessibility tree` from the acceptance signals listed above, because tree size tracks window geometry and current UI state rather than request count, the JavaScript client sends one helper request per `get_window_state` and only validates the reply with no retry, settle loop, or on-demand accessibility activation of its own, and repeated captures of an unchanged window can be byte-identical. Whether the helper waits internally, and whether a never-before-queried target returns a thinner first tree, were not tested. Check for the helper's own `(truncated: ..., omitted N children)` marker before blaming a depth or child limit, and confirm your own driver did not slice the tree before writing it.

Action:

- Export `CODEX_CLI_PATH` for the whole verification sequence and restore its previous value afterwards, the way `scripts\install-computer-use-local.ps1` brackets its own runtime-import check, so later steps in the same shell are not silently changed.
- Point it at the user-local `%LOCALAPPDATA%\OpenAI\Codex\bin\<cli-id>\codex.exe` whose content matches the installed package, remembering that `<cli-id>` is a different hash from `cua_node\<runtime-id>` and that sibling directories can hold unrelated tools, so glob for `codex.exe` instead of taking the first directory.
- Set the variable even when a call already succeeds without it, because with it unset the helper spawns `"codex" app-server` and lets Windows resolve `codex` through `PATH`, so a machine that happens to carry `codex.exe` on `PATH` hides the prerequisite instead of removing it. Report that `PATH` fallback as helper behaviour that explains a machine-dependent success, not as a supported setup.
- Do not expect a `codex.cmd` or `codex.ps1` shim already on `PATH` to satisfy that fallback, because the lookup matches `codex.exe` only, while a `.cmd` named explicitly in the variable does work and a `.ps1` never does.
- Do not point the variable at the WindowsApps package copy at `<MSIX install location>\app\resources\codex.exe`, which an unelevated process cannot execute, and do not treat a running Codex Desktop as coverage, because the helper never reuses Desktop's own `app-server` child.
- Keep capture and `element_index` input inside one long-lived `node.exe`, and read the separate-short-lived-process rule above as covering read calls only, because the element table lives in the helper child, which is spawned with `--parent-pid`, is shared by every sky client in that node process, is never written to disk, and dies with the node process that spawned it.
- Re-capture with `get_window_state` after anything that moves, resizes, restores, or refocuses the target, and treat earlier element indexes and any earlier `screenshotId` as invalid from that moment.
- Pass either `element_index` or both `x` and `y`, because `element_index` wins silently when both are given and the coordinates and `screenshotId` are discarded without an error.
- Recover a failed capture with the sequence the message names, calling `activate_window`, then `get_window` with the same `{ app, id }`, then `get_window_state`, because `activate_window` restores the target and re-runs the same strict check while `get_window` only re-resolves id and title and `get_window_state` never restores a window on your behalf. Keep the target restored, visible, and un-cloaked for the whole run instead of repairing it after each failure.
- Do not reinstall the helper binary, rebuild the plugin cache, or start an MSIX repack because of `window is minimized; call activate_window, refresh with get_window, then retry get_window_state`, because that message reports the target window's present bounds and `IsIconic` result, so the repair belongs to the window and never to the package. If the named recovery sequence fails a second time, confirm the target is not cloaked, hung, or a different handle from the one you probed before escalating to any package-level workflow.
- Prefer `element_index` from the latest `get_window_state` and use coordinates only for elements the accessibility tree does not expose, because the tree carries no geometry, so an index is exact while a coordinate is measured off a screenshot. When you do use coordinates, pass the matching `screenshotId` from the capture you measured, apply no DPI factor to that measurement, and keep the point out of the last rows of a maximized window or un-maximize and move the window clear of the taskbar first.
- Report enumeration as runtime/transport verification. Only report native input as verified after an explicitly authorized action and observation of its result; otherwise mark it not exercised and finish the ordinary repair without it.
- For an authorized external-process interaction test, state that Desktop's in-app approval UI was not exercised. Any local elicitation responder must be limited to the user-authorized target/actions; it must not grant authorization to itself.
- Do not attempt Chrome/browser smoke validation this way. `browser-client.mjs` requires `globalThis.nodeRepl.rpc` to be a function (`Browser use requires a trusted Node REPL browser service`), and only the Desktop Node REPL provides that trusted RPC channel. A hand-written `rpc` is not a substitute: it has no browser service behind it, and because `sky.js` selects its transport from the same property, defining `rpc` also moves the Computer Use path off the local helper client onto that fake channel and breaks the acceptance that just passed. Report the browser layer as gate-open plus configuration/manifest/cache/registry verified, and say plainly that the end-to-end tab read was not run.
- Do not treat these external-process errors as evidence of a closed Desktop gate, a bad plugin cache, or a helper binary defect, and do not start an MSIX repack because of them.

## Existing MCP Commands Point At A Retired CUA Node Runtime

Symptoms:

- After a Codex Desktop Store update, one or more already-configured local MCP servers fail to start.
- The affected `[mcp_servers.<name>].command` points under `%LOCALAPPDATA%\OpenAI\Codex\runtimes\cua_node\<old-runtime-id>\bin\node.exe`.
- That executable is missing, or its runtime directory belongs to an earlier package while the current user-local CUA runtime uses another versioned directory.

Checks:

- Back up `%USERPROFILE%\.codex\config.toml` before changing any MCP entry, then parse the file as TOML and enumerate only the MCP servers actually configured on the machine. Do not assume a fixed server list or count.
- Treat only missing commands inside the Codex-managed `%LOCALAPPDATA%\OpenAI\Codex\runtimes\cua_node` tree, or existing commands whose startup failure is reproduced and attributed to a retired Codex-managed runtime, as migration candidates. Leave an older but working runtime unchanged. Do not rewrite commands that use a system, user-managed, or project-managed Node installation.
- Require the replacement `node.exe` and adjacent `node_repl.exe` to come from the same user-local runtime directory and to match the current installed package files by length and SHA-256. Resolve the final identity of both the expected CUA runtime root and each candidate; the candidate must remain under that resolved root. Reject candidates that land in WindowsApps, `.plugin-appserver`, or an unrelated root, while allowing the whole expected runtime root to be intentionally junctioned to another local drive.
- Never execute the protected WindowsApps `node.exe` or `node_repl.exe` as a fallback. If no matching user-local runtime exists, launch Codex Desktop once to let it extract the runtime and retry; otherwise stop without changing MCP configuration.

Action:

- Update only an affected, already-configured MCP whose command is missing or whose startup failure is proven to follow the retired Codex-managed runtime. Replace only its `command` value; do not perform a file-wide runtime-ID replacement.
- Preserve the MCP name, arguments, entry script, environment, working directory, timeouts, enabled state, and credentials. Do not install or enable MCP servers, modify their source trees, or migrate a working MCP merely because a newer CUA runtime exists.
- Reparse `config.toml`, verify the MCP name set and every non-target field are unchanged, then use a user-accessible local Codex CLI whose content matches the installed package to run `codex mcp list`; never fall back to the protected WindowsApps CLI. Perform a real stdio JSON-RPC `initialize` plus `tools/list` smoke test for each migrated server. `node --version` alone is insufficient.
- If initialization succeeds but an external backend is unavailable, report that dependency separately rather than calling the MCP fully healthy. If a migrated server fails its smoke test, restore the backup or revert that target mapping.

`install-computer-use-local.ps1` does not automatically rewrite arbitrary `[mcp_servers.*].command` values. Its Chrome and Computer Use inventory supplies the current package-content matching rule, while this targeted MCP procedure adds the final-path containment check. Third-party MCP migration remains a separate configuration repair.

## Custom Provider Chain Silences Namespace And Tool Search Tool Shapes (Hop Unverified)

Symptoms:

- With a custom `model_provider`, the agent reports zero MCP tool names in a new Desktop or `codex exec` conversation and only lists built-in tools such as `exec_command`, `write_stdin`, `list_mcp_resources`, `list_mcp_resource_templates`, `read_mcp_resource`, `request_user_input`, `request_plugin_install`, `view_image`, `get_goal`, `create_goal`, and `update_goal`.
- `read_mcp_resource` against a configured server fails with `unknown MCP server '<name>'` even though `codex mcp list` shows that server enabled.
- `RUST_LOG=debug` stderr shows `codex_models_manager::manager: failed to refresh available models: ... failed to decode models response: missing field \`models\` at line ...; body: {"data":[...` followed by `codex_models_manager::model_info: Unknown model <slug> is used. This will use fallback model metadata.`
- A captured request body proves the tools left Codex: the `tools` array contains the MCP servers as `{"type":"namespace","name":...,"tools":[...]}` entries (and with catalog metadata, one `{"type":"tool_search",...}` entry). The tools are in the outbound payload, yet the model does not act on them; when told to call `tool_search` it answers that the tool is absent.
- Running the same machine, same config, same prompt with `-c model_provider=openai -c model=<catalog-slug>` makes every MCP tool appear (`js`, `js_reset`, `imagegen`, `tool_search_tool`), which rules out a broad machine-level MCP installation or registration failure, but does not by itself isolate the provider-chain hop or provider-specific Codex metadata and capability behavior, because `model_provider` is exactly what selects that metadata and capability set.
- The agent's own tool report is unreliable in both directions: in one session it named a configured server that was not in the captured request, and in another it denied tools that were present. Treat the model's tool self-report as a lead only, never as wire truth in either direction.

Evidence boundary:

- A client-side capture proves only that Codex emitted the tool definitions. It does not prove where they stop having effect. Between the capture and the model there are at least three candidate hops, indistinguishable from the client alone: the gateway may filter or rewrite non-`function` tool shapes, the model itself may not support (or may silently ignore) these OpenAI-specific shapes, or request options such as `tool_choice` plus the response path may discard them.
- HTTP 200 with no error is not evidence of forwarding: silent dropping and silent ignoring look identical from the client, and the model's verbal denial of a tool is not an acceptable substitute for a controlled call.

Checks:

- Attribute the failure layer before any repair: Desktop webview gates, CLI/Rust tool assembly, model catalog metadata, and the provider chain are four independent layers, and a Desktop-only patch cannot fix any layer below it. The full MSIX repatch and the Computer Use local repair are both out of scope for this state.
- Dump the real request body instead of trusting the model. Point `model_providers.<id>.base_url` at a local logging reverse proxy that forwards to the gateway, run one `codex exec` turn, and inspect the recorded `tools` array. The capture bounds what Codex sent; it does not attribute the loss.
- Read `%USERPROFILE%\.codex\models_cache.json` and decode the upstream `/models` response shape. Codex expects its served catalog shape with a top-level `models` key; a gateway that answers the OpenAI list-models shape (`{"data":[...]}`) fails catalog decoding with `missing field \`models\``, the slug falls back to `model_info_from_slug` metadata with `supports_search_tool: false`, and the failure repeats on every session because the served body never becomes cacheable. Unlike the tool-shape hop, this decode failure is proven by the log line itself.
- Know the two wire shapes and how metadata selects between them. `search_tool_enabled` equals `model_info.supports_search_tool && provider.capabilities().namespace_tools`; when both conditions hold (`supports_search_tool: true` and the provider's `namespace_tools` capability), every MCP namespace collapses into a single `{"type":"tool_search"}` entry plus the search executor; when `search_tool_enabled` is false, the `namespace` entries remain directly exposed. Both are OpenAI-specific Responses tool types with provider-dependent support. On the observed provider chain, both shapes were ineffective despite HTTP 200; that observation alone does not distinguish gateway filtering from upstream or model-side ignoring.
- Run a controlled probe against the gateway instead of asking the model. Send a minimal raw request containing only the candidate tool shape (one `namespace` definition, then separately one `tool_search` definition) and use `tool_choice: "required"` where the endpoint supports it; do not name the namespace or `tool_search` directly, because named `tool_choice` is not a valid selector for these shapes and would test an unrelated syntax error. If the endpoint documents another forcing form for that exact tool type, use it only after verifying that syntax independently. Preserve the exact request and response. Classify the result conservatively: a 4xx explicitly naming the tool type proves an explicit rejection somewhere on the request chain but does not localize the hop without gateway-side evidence; a 200 with no tool call proves only that the shape had no end-to-end effect (gateway filtering, upstream or model ignoring, and request or response handling remain undistinguished); a successful tool call proves the shape is usable end to end for that tested request path only. This still does not separate gateway filtering from model-side rejection - only a gateway inbound/outbound comparison (usually unavailable) does - but it replaces the model's verbal report with an artifact.
- Distinguish the two sub-modes by the captured body: fallback metadata sends one or more `namespace` entries, catalog metadata sends one `tool_search` entry. If the probe shows a shape never reaches effect, treat that shape as unusable on this chain until a new probe proves otherwise.
- Keep this separate from the Missing inputSchema Desktop thread-start failure, from account-gated bundled descriptor gaps, and from the surface lock below. Here the Desktop UI works, plugins are installed, and the pipe exists; only the outbound payload's effect at the model is in question.

Action:

- Select a provider or gateway whose controlled probe passes for the shapes Codex will send. Record the probe artifacts (request, response, tool-call result), not a UI-level impression, as the acceptance evidence.
- `model_catalog_json` repairs only the metadata layer, and when the provider also advertises the `namespace_tools` capability, it changes the wire shape from `namespace` entries to a single `tool_search` entry; it helps only when the controlled probe proves the `tool_search` shape usable on this chain. The file must parse as the served catalog shape: top-level `{"models":[...]}`, flat `truncation_policy` objects (`{"mode":"bytes","limit":10000}`, not nested), and every entry needs `base_instructions` or `model_messages.instructions_template`, otherwise config load fails with `missing field \`mode\`` or ``model `<slug>` is missing both `base_instructions` and `model_messages.instructions_template``. A working entry also restores correct context window, reasoning levels, and removes the fallback-metadata warning.
- Do not run the MSIX repatch, disable MCP servers, or repair the plugin cache for this state, and do not report the skill as broken: the captured body proves Codex emitted the tools correctly. The documented MSIX repatch and Computer Use local repair do not target this failure class. Until a gateway inbound/outbound comparison is available, record the root cause as "non-standard tool shapes do not reach effect at the model; the dropping hop is unverified" rather than as a confirmed gateway filter.

## Desktop Plugin Sync Pins CUA_REPL_ENABLED_SURFACES To Browser

Symptoms:

- `cua.getState()` succeeds and enumerates the Codex in-app browser, but native-app calls fail at the language level: `cua.getApp is not a function`, `cua.listApps is not a function`.
- `Object.keys(cua)` lists only browser members (`initialize, getState, browsers, getBrowser, createBrowserTab, getTab, listBrowsers, listTabs`) with no `computer`, `getApp`, or `listApps`, so the conversation concludes that native app control is unavailable on Windows.
- `scripts\install-computer-use-local.ps1 -StrictVerifyOnly` passes, the `codex-computer-use-*` named pipe exists, and the Desktop settings gates are open.
- The symptom reappeared after a Desktop restart on a machine whose previous repair had edited the materialized `.mcp.json` successfully. A recurrence of this shape belongs to this case rather than to a failed repair.

Root cause, read from the shipped bundle and then reproduced:

- The Desktop startup reconcile (`Ys` -> `Qo` -> `Gi` in the extracted `app.asar`, `.vite\build\main-*.js`) computes the surface list and rewrites the materialized `plugins\cache\openai-bundled\unified-computer-use\<version>\.mcp.json` in full whenever the serialized result differs from the file on disk. `CUA_REPL_ENABLED_SURFACES` is written from that computed list.
- The list is built as `h=[]; f&&d.length>0&&h.push('browser'), p&&h.push('computer')`, and `p` additionally requires `platform === 'darwin'`. With that expression no input on Windows produces the `computer` entry, so the reconcile writes `browser` and an edit to the file does not survive a restart.
- `CODEX_ELECTRON_ENABLE_WINDOWS_COMPUTER_USE=1` does not change the list: it only forces the `computerUse` / `computerUseNodeRepl` feature flags, and the surface push does not read them.
- `Gi` writes only `.mcp.json`. `scripts\launch.mjs` is not on that write path, which is what makes it the durable repair target.

Evidence:

- Two Desktop restarts on the recorded build rewrote `.mcp.json` seconds after the process started (mtimes 14:46:03 and 17:04:03 against process starts at 14:45:50 and 17:04:0x, with `config.toml` written in the same second). A backup taken from the file before the second restore contains `"CUA_REPL_ENABLED_SURFACES": "browser"`.
- Across both restarts `scripts\launch.mjs` and `resources\computer-description.md` kept their patch-time mtimes, so the reconcile does not rewrite them.

Evidence boundary:

- The rewritten value and the rewrite cadence are established for the recorded build. Which clause is responsible for excluding `computer`, and whether the Windows exclusion is intentional, is not established here; the repair forces the surface in `scripts\launch.mjs` instead of trying to reason about the exclusion.
- "The plugin cache is re-materialized only when the plugin version changes" is an inference from the recorded materialization and restarts, not a documented contract. Treat any re-materialization as a reset and re-run the verification.

Checks:

- Read the effective plugin cache file at `plugins\cache\openai-bundled\unified-computer-use\<version>\.mcp.json` under the Codex home.
- Confirm the pipe first (`\\.\pipe\codex-computer-use-*`). A live pipe plus object-level missing methods points at the surface lock; a missing pipe still belongs to the gate/transport workflows.
- Compare the `.mcp.json` mtime with the Desktop process start time. A rewrite seconds after start, with a `config.toml` mtime in the same second, matches the startup reconcile pass and explains why a manual edit does not hold.
- Distinguish this from the Windows 10 `0x80004002` screenshot backend, the cross-call `node_repl exec context not found` case, and the surface-independent observation that a real Chrome tab captures fine while an in-app-browser tab can hang `getAXState`/`getScreenshot` until the js timeout. That in-app-browser channel is a separate Desktop-frontend behaviour: fall back to driving Chrome for browser-side captures and do not fold it into this repair.
- Do not read `computer-use@openai-bundled` (skill and docs plugin) as the surface owner; the unified-computer-use plugin contributes the cua_repl server whose env decides the surface set.

Action:

- Run the repair, which patches both the surface list and the injected description (see the next case for the second patch):

```powershell
$surfaceRepair = "$SkillRoot\scripts\repair-cua-surface-lock.ps1"
powershell -NoProfile -ExecutionPolicy Bypass -File $surfaceRepair -VerifyOnly
powershell -NoProfile -ExecutionPolicy Bypass -File $surfaceRepair -Install
```

- The repair appends `"computer"` to the parsed surface set inside `scripts\launch.mjs` for the versioned cache copy and supported marketplace source copies. It leaves `.mcp.json` byte-identical: the launcher applies the surface to each new server even when the generated environment still says `browser`. Every edited file gets an adjacent `<name>.bak-*` backup. Complete patches are required for `patched`; missing required files, partial markers, and ambiguous anchors fail verification. `-VerifyOnly` is read-only and cannot be combined with install/rollback. `-Json` alone is a read-only report; alongside an explicit write mode it only controls output formatting. Rollback checks the backup against the current patch and refuses to discard later user edits.
- Do not reach for the MSIX repatch for this symptom. Correcting the surface list in Desktop's own bundle is possible (change `p&&h.push(\`computer\`)` to `(p||m)&&h.push(\`computer\`)` in the extracted main bundle), and that survives a plugin re-sync, but it does not survive the Desktop upgrade that replaces the bundle and it costs a full repack, resign, and reinstall. The `launch.mjs` repair is the lower-disruption path and only needs re-application after a plugin cache re-materialization.
- Start a fresh conversation afterwards so a new cua_repl server process reads the new environment; an existing conversation keeps its old server process and will still miss the methods.
- Require three signals: `Object.keys(cua)` contains `computer`, `getApp`, and `listApps`; `getState()` enumerates real running applications; and one real native window operation succeeds. On Windows that third signal has to come from `cua.computer.*`, because the App-object API cannot supply it — see the next case for why, and do not read its rejection as a failed repair.
- Cheap independent acceptance, usable when no Desktop JavaScript kernel is in scope:

```powershell
python "$SkillRoot\scripts\probe-cua-surface.py"
```

It starts the plugin's own cua_repl server over stdio with `CUA_REPL_ENABLED_SURFACES` forced back to `browser`, consumes the banner with one `js` call, then reads the injected tool description, `Object.keys(cua)`, and the window/application inventories from a live kernel. Missing guidance or members, invalid/empty window results, and missing/empty application results fail acceptance. `--skip-inventory` explicitly checks only guidance and API exposure, not native enumeration. This verifies behavior under the forced environment, not a real Desktop restart, approval dialog, or screenshot. Call it from an external executor, not from the conversation under repair, because the surface is read once per cua_repl process.

Run `test-cua-surface-lock-patterns.ps1` and `python scripts/test-probe-cua-surface.py` for offline regression coverage. Descriptor-only plugin layouts without the required launcher/resources are unsupported and must remain untouched; do not treat that rejection as permission to install optional plugins or repack Desktop.
- This repair is scoped to the builds it was verified on and to the anchors it records; re-run `-VerifyOnly` after a Desktop update rather than assuming it still applies. The re-application case below covers what to do with each possible report.

## Legacy Windows Native App Bindings Were macOS-Only

Version boundary: this case records the older `@oai/cua` runtime that threw `Native app bindings are unavailable for windows.` on `cua.getApp` and `cua.listApps`. The `@oai/cua 0.2.5` bundled with Desktop `26.917.9434.0` has a Windows branch in `tinysky_alt/create_tinysky_alt.js`. Its documentation and source support `cua.listWindows()`, `cua.listApps()`, and `cua.getApp({ windowId: <real window ID> })`. The string form of `getApp` remains the macOS form. Check the installed runtime before applying this legacy description repair; the current descriptor-only plugin has no `scripts/launch.mjs` target for it. Source inspection establishes API shape, while a fresh Desktop window capture after restoring the ASAR surface gate is still required for runtime acceptance.

Symptoms:

- After the surface lock is repaired, `Object.keys(cua)` contains `computer`, `getApp`, and `listApps`, yet a Computer Use test still ends in failure.
- `cua.getApp("<app>")` rejects with `Native app bindings are unavailable for windows.`, and `cua.listApps()` rejects with the same text.
- The conversation then reports native Windows app control as unavailable, even though `cua.getState()` enumerates real applications and windows and `cua.computer.list_windows()` returns real windows.

Root cause, read from the shipped runtime and then reproduced:

- `@oai/cua`'s `tinysky_alt` implementation gates both methods on the platform the native service reports: `getApp` and `listApps` throw unless `sky.target === "mac"`. On Windows the service reports `"windows"` (confirm with `cua.computer.target`), so both reject unconditionally. The rejection comes from the shipped JavaScript, so it is not evidence of a configuration, cache, or permission problem.
- `computer` is therefore a partial surface on Windows. The native API that does work is the window-based one exposed on `cua.computer`, backed by `@oai/sky`'s `WindowsComputerUseClientBase`: `list_apps`, `list_windows`, `get_window`, `activate_window`, `get_window_state`, `launch_app`, `click`, `scroll`, `drag`, `press_key`, `type_text`, `set_value`, `perform_secondary_action`, and `start_audio_recording` / `stop_audio_recording`.
- The blocked hop is the injected tool description, not the runtime. `resources/computer-description.md` is appended to the `js` tool description by `scripts\launch.mjs`, and on the recorded build it documents one native entry point only: the macOS `cua.getApp` call. It never mentions `cua.computer.*`. A Windows conversation follows it, calls `cua.getApp`, receives the rejection above, and reports native control as unavailable.

Evidence:

- Reproduced from a live kernel started with the plugin's own environment: `cua.computer.target` is `windows`, `list_apps()` and `list_windows()` return 40 applications and 7-8 windows, and `get_window_state({ window, include_screenshot: true, include_text: true })` returns a real accessibility tree for a controlled window.
- Reproduced inside Desktop on the recorded build: a fresh conversation listed windows, activated a browser window, scrolled the page, read the screenshot, and restored the position with `Ctrl+Home`, after first hitting the `cua.getApp` rejection.

Evidence boundary:

- The method list and the `{ app, id }` payload requirement are read from the shipped client definition. `activate_window` and `get_window_state` were exercised; the remaining methods were not called here, so treat them as declared rather than as verified.
- The external probe answers the approval elicitation with a local stub. The real Desktop approval dialog was exercised only by the in-Desktop conversation.
- Whether the macOS-only gate is intentional is not established here. The documented fix is the description, so a Windows conversation stops choosing the entry point that cannot work.

Checks:

- Read `cua.computer.target` from a live kernel. `"windows"` puts the case in scope; another value means it does not apply.
- Read `resources/computer-description.md` in the plugin cache and require the complete Windows guidance block. The `CUA_WINDOWS_DESCRIPTION_PATCH` marker by itself does not establish that the guidance is present or correct.
- Distinguish the two `get_window_state` result shapes: Windows returns `{ accessibility, screenshots, window }`, not the macOS `{ text, screenshot }`. Reading `s.text` / `s.screenshot` on Windows yields `undefined`, which is a probe bug rather than a runtime failure.
- Pass the complete `{ app, id }` object from `list_windows()` or `list_apps()` to window-scoped calls. `{ id }` alone is rejected with `window.app must be a non-empty string and window.id must be an integer >= 0` (observed on `activate_window` and `get_window_state`).
- Expect an approval elicitation on the first call that targets an app (`Allow Codex to use <app>`, observed for `explorer.exe`). An external probe has to declare the `elicitation` client capability and answer `elicitation/create` with `{"action":"accept","content":{}}`, otherwise the helper fails with `nodeRepl.createElicitation is unavailable because the MCP client does not support form elicitation`; that error describes the probe, not the product.
- Do not attribute in-app-browser `iab` capture timeouts to this case. `getAXState` / `getScreenshot` on an in-app-browser tab can hang until the js timeout; drive Chrome instead.

Action:

- Run the same repair, which patches the description in addition to the surface list:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "$SkillRoot\scripts\repair-cua-surface-lock.ps1" -VerifyOnly
powershell -NoProfile -ExecutionPolicy Bypass -File "$SkillRoot\scripts\repair-cua-surface-lock.ps1" -Install
```

The patch replaces the single macOS example with a platform branch: the model reads `cua.computer.target` first, keeps `cua.getApp` for `"mac"`, and for `"windows"` gets the `list_windows` / `activate_window` / `get_window_state` sequence, the helper-method list, the `{ app, id }` requirement, the Windows return shape, and the per-app approval expectation.

- Start a fresh conversation so a new cua_repl process reads the patched description; the description is read once at server start.
- Accept a real Windows operation as the signal: `scripts\probe-cua-surface.py` reports `windows guidance present` plus a `windows api` line of `<target>/<n>` with `n > 0`, and a live conversation can list windows and read a window's accessibility state.
- Record the rejection as a property of the App-object API on Windows in the conclusion, and report native control as working through the window API, rather than reporting native control as unavailable.

## Re-applying The Computer Use Cache Repair After A Desktop Upgrade

Both repairs edit files inside the plugin cache, so the question is which events rewrite that cache. Recorded on Desktop `26.903.8094.0` with `unified-computer-use` `26.903.61454`:

- Same-version Desktop restarts left both patched files alone. Two restarts rewrote `.mcp.json` (see the evidence in the surface lock case) while `scripts\launch.mjs` and `resources\computer-description.md` kept their patch-time mtimes, which is consistent with the reconcile writing only `.mcp.json`.
- The cache copy is populated from the marketplace source, so a re-materialization restores the shipped version of both files and of both source copies together. In practice that is a Desktop upgrade that moves the plugin version directory, plus any manual cache rebuild.

This means the `.mcp.json` value is not a health indicator: `browser` there is the expected result of a Desktop start. Judge health with `-VerifyOnly`, which reads the two patched files.

So the answer to "do I have to re-adapt after every Desktop update" is: re-apply, not re-adapt. While the report says `original-patchable`, no analysis is needed:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "$SkillRoot\scripts\repair-cua-surface-lock.ps1" -VerifyOnly
powershell -NoProfile -ExecutionPolicy Bypass -File "$SkillRoot\scripts\repair-cua-surface-lock.ps1" -Install
```

Run `-Install` only when `-VerifyOnly` fails. The repair globs every `unified-computer-use\<version>` directory, so a plugin version bump needs no edit to the script.

When `-VerifyOnly` reports `unsupported` for a profile, the shipped file changed shape and needs reading before anything is written:

- Read the shipped file first. A build that stops excluding `computer` on Windows, or a description that already documents `cua.computer.*`, needs no patch at all; leave the file alone and treat that profile as satisfied.
- The surface patch stays correct if the exclusion is fixed: appending `"computer"` to a set that already contains it is a no-op, so an already-correct file reports `unsupported` and is left untouched.
- Only re-derive the anchor when the shipped file still needs the patch but no longer matches the recorded one, and never widen the pattern to force a match on a file whose new shape has not been read.

The cache-level repair is preferred over patching Desktop's bundle for the reasons given in the surface lock case; it is the version-agnostic path, and it is the one that a re-run of `-VerifyOnly` keeps honest.

## Third-Party Config Rewriter Removes Computer Use Features And Plugin Sections

Version boundary: the feature-key loss below records the 2026-09-06 case. On CLI `0.155.0-alpha.16.4`, `codex features list` reports `computer_use` as `stable true`, `js_repl` as `removed false`, and `non_prefixed_mcp_tool_names` as `under development false`. A fresh Desktop `26.917.9434.0` session completed Windows window binding, screenshot, and keyboard input with no explicit `computer_use` key and `js_repl = false`. Restore a missing `unified-computer-use` plugin table when `cua_repl` disappears, but do not restore historical feature keys solely because a config rewriter omitted them.

Symptoms:

- Right after an external config-rewriting tool (for example a provider switcher such as CC Switch) rewrote `config.toml` to point at a new model provider, Computer Use stops working in new Desktop conversations.
- `codex mcp list` no longer lists `cua_repl` at all, although `computer-use@openai-bundled` still shows as enabled and the plugin caches, marketplaces, and patched files are untouched.
- `-StrictVerifyOnly` keeps passing because the plugin files it verifies are all present; only the config-driven contributions are gone.

Checks:

- Diff `config.toml` against the most recent backup under `.codex\backups\config\`. The rewriter rebuilt the file from its own template and dropped whole tables rather than individual keys. The observed minimum loss is `[plugins."unified-computer-use@openai-bundled"]` and `[plugins."deep-research@openai-bundled"]` (both with `enabled = true`), plus `computer_use`, `js_repl`, and `non_prefixed_mcp_tool_names` inside `[features]`.
- Attribute the missing server to the plugin contribution layer: the `unified-computer-use` plugin is what contributes the `cua_repl` MCP server; the `computer-use@openai-bundled` plugin only ships the skill and docs. Seeing the visible plugin as enabled proves nothing about the contributor.
- Do not re-run the MSIX repatch or the plugin cache repair for this state. Those workflows preserve or re-materialize the same rewritten config, so the dropped sections stay dropped and the failure survives every repair.
- Keep this separate from the surface lock case: here the server itself is gone from `codex mcp list`, while the surface lock leaves the server present with a reduced API surface.

Action:

- Restore only the dropped tables from the backup by editing the live file: append the missing `[plugins."..."]` tables with `enabled = true` and re-add the three `[features]` keys. Do not copy the whole backup over the live file, because the rewriter also wrote the new provider settings you want to keep.
- Require `codex mcp list` to show `cua_repl` again before any Desktop-side test, then run one fresh conversation.
- Re-apply the surface value check from the CUA surface lock case afterwards, because the same rewrite window may also have re-materialized the plugin cache with `browser`.
- After any provider switch performed by such a tool, treat a three-point diff of `config.toml` against the pre-switch backup as routine: the `[features]` keys, the plugin contribution tables, and the materialized surface value.

## Computer Use Screenshot Fails With 0x80004002 On Windows 10

Symptoms:

- App/window enumeration works, but the first real screenshot fails with `SetIsBorderRequired failed: The requested interface is not supported (0x80004002)`.
- Skipping only the border-interface call changes the failure into `FrameArrived timed out`.
- The machine is Windows 10 and the failing binary is the user-level CUA `codex-computer-use.exe`, not the Desktop ASAR or `resources\codex.exe`.

Checks:

- Run `scripts\install-computer-use-local.ps1 -StrictVerifyOnly` and keep the exact helper error.
- Resolve the selected helper under `%LOCALAPPDATA%\OpenAI\Codex\runtimes\cua_node`, then calculate its SHA-256 and read the adjacent `@oai/sky\package.json` version.
- Use `scripts\patch-computer-use-helper-win10.ps1` without `-Install` to classify the helper as `original-patchable`, `patched`, or `unsupported`.
- Treat the Windows 10 build check, the exact `SetIsBorderRequired / 0x80004002` failure, the `@oai/sky` version, and the complete helper hash as separate requirements. A matching hash on Windows 11 is classification evidence only and does not authorize installation.
- `-ComputeCandidateHash` is a read-only regression path for an exact original helper fixture. It can prove that the guarded regions reconstruct the documented output hash on a non-Windows-10 test host, but `-Install` must still reject that host and leave the helper unchanged.
- If a browser capture stops because the runtime cannot determine the current URL with enough confidence, the native screenshot helper was not reached. Repeat later with a controlled non-browser window instead of attributing that policy stop to this profile.
- Do not treat this native screenshot failure as a missing plugin/cache path or a Desktop feature gate.

Action:

- Read `references/win10-computer-use-screenshot-backend.md` before writing the helper.
- For an exact documented original helper hash (`@oai/sky 0.4.20`, `0.5.2`, or `0.6.6`), run the hash-guarded patcher with `-Install`, then rerun `install-computer-use-local.ps1 -VerifyOnly` and `-StrictVerifyOnly`. Desktop `26.707.12708.0`, `26.721.4979.0`, and `26.803.10989.0` are the respective end-to-end validation baselines, not the compatibility boundary.
- Validate through the real Computer Use client against a controlled non-browser window with recognizable, non-sensitive content. Use independent calls for enumeration, activation, and capture; inspect the returned pixels and dimensions, then add repeated static captures, dynamic captures spaced about two seconds apart, accessibility text, `list_windows`, and post-warm-up resource counts.
- The `0.6.6` / Desktop `26.803.10989.0` baseline passed a cold Explorer capture, two batches of ten static captures, stable helper resources after twenty captures, and three distinct Task Manager performance frames. This validates only the documented complete helper hash pair; it is not a generic version rule.
- Use the patcher's `-Rollback` mode to restore the verified original backup.
- If the helper hash is unknown, stop. Do not reuse offsets, restore an older Codex Desktop package, copy a helper from another version, or edit `C:\Program Files\WindowsApps`.

## Sandbox Setup Refresh Fails With OS Error 740

Symptoms:

- Computer Use or node-based helpers fail with `windows sandbox failed: spawn setup refresh`.
- Sandbox logs show `codex-windows-sandbox-setup.exe` failed with OS error 740.

Checks:

- Inspect `%USERPROFILE%\.codex\.sandbox\sandbox.<date>.log`.
- Verify the configured sandbox mode in `%USERPROFILE%\.codex\config.toml`.

Action:

- Set `[windows] sandbox = "unelevated"`.
- Check `codex sandbox --help` before verification.
- If the help lists a `windows` command, verify with `codex sandbox windows "C:\Windows\System32\cmd.exe" /c echo OK`.
- Only builds whose help accepts a direct command form should use `codex sandbox "C:\Windows\System32\cmd.exe" /c echo OK`.

## Self-Update Fails

Symptoms:

- `git -C "$SkillRoot" fetch` cannot reach GitHub, or `$SkillRoot` has no `.git` directory at all.

Action:

- Do not block the repair.
- Continue with the currently installed local skill.
- Mention that self-update was skipped, then rely on local scripts and local evidence.
- When `.git` is missing, note that this copy was not installed with `git clone`, so it can never self-update; suggest reinstalling with `git clone` for future runs.

## Self-Update Reports A New Commit But The Working Tree Stays Behind

Symptoms:

- `git fetch` reports new commits, but `git pull --ff-only` fails and the installed `README.md` / `README.en.md` still describe the previous acceptance criteria.
- A verification step that the upstream commit added is missing from the installed checklist, so a real defect is never checked and the run is reported as complete.

Checks:

- `git -C "$SkillRoot" status --short` — the only things that block a fast-forward are uncommitted edits to a file the update also changes, and local commits. Uncommitted edits elsewhere in the tree do not block the pull.
- `git -C "$SkillRoot" pull --ff-only` — the failure message names the blocking file, or reports diverging branches when the block is a local commit.
- `git -C "$SkillRoot" log --oneline 'HEAD..@{u}'` — confirm which commits are still missing. Keep the single quotes; PowerShell parses a bare `@{u}` as a hashtable.
- `git -C "$SkillRoot" rev-parse HEAD` — the commit actually installed, rather than what any marker claims.

Action:

- For a blocking uncommitted edit: `git stash`, then `git pull --ff-only`, then `git stash pop`. When the local edit and the upstream change touch the same lines, `stash pop` reports a conflict and leaves conflict markers; resolve them by hand.
- For a local commit: `git pull --rebase` replays it on top of the update.
- Never use `git reset --hard` or `git checkout -- .` to force the pull through, because local helper profiles and repair guards live in those edits.
- Re-read the acceptance checklists from `README.md` / `README.en.md` after the working tree is genuinely up to date.

## Manual ASAR Extraction Leaves Temp Directory

Symptoms:

- A manual `asar extract` verification succeeds, but deleting the extracted temp tree fails.
- PowerShell reports a missing nested file such as `InfoPlist.strings` while deleting extracted `node_modules`.

Action:

- First verify the target directory is under the intended temp root and has the expected `codex-*` prefix.
- If normal `Remove-Item -Recurse -Force` fails, use .NET deletion with a Windows long-path prefix: `[System.IO.Directory]::Delete("\\?\C:\path\to\temp-dir", $true)`.
- Do not use this cleanup pattern on an unverified or computed path.

## Desktop 26.1007 Uses Service-Tier Access Objects

On Desktop `26.1007.2314.0`, a full or Model Experience dry run can stop at `could not find patch target: fastModeTarget` even though the request path is present. The merged `app-initial-*.js` delegates the requirements-to-speed conversion to a shared helper: the request helper returns an access object or `null`, and the React hook returns `{serviceTierAccess, isLoading}`. The literal `featureRequirements?.fast_mode` and `isServiceTierAllowed` anchors are therefore absent from that asset.

The patcher recognizes the complete auth/host/critical-requirements/cache/converter request shape and the corresponding React hook. It removes only their ChatGPT/PAT-only conditions, preserving the shared converter, independent Fast/Ultrafast restrictions, request/cache arguments, loading state, and memo invalidation. Duplicate request or UI targets and incomplete UI markers fail before writing. Legacy boolean gates remain supported.

Run `scripts/test-service-tier-access-patterns.ps1 -TemporaryRoot <D-drive-test-root> -CurrentAsset <unmodified-app-initial-asset>` and `scripts/test-fast-mode-gate-patterns.ps1 -TemporaryRoot <D-drive-test-root>`. The exact 26.1007 asset passed 479 guard/behavior checks, including full-file change isolation and idempotence; the legacy suite passed 60 behavioral cases. A current-package full dry run and a real `/v1/responses` wire capture returned `service_tier=priority`. These results establish patch and request-wire compatibility. Desktop picker behavior, browser commands, and native interaction still need their own post-install evidence.

Desktop `26.1016.6573.0` and `26.1016.8120.0` add `amazonBedrock` as a third recognized authentication mode in both complete service-tier access conditions. The request matcher accepts that optional third comparison only for the same auth local, and the UI matcher accepts either complete two- or three-mode condition followed by the assignment delimiter. Unknown extra conditions, mismatched locals, mixed targets and partial markers are rejected. The shared requirements converter, independent Fast/Ultrafast restrictions, cache arguments and React loading/memo behavior remain unchanged. Run the same two regression suites with the current unmodified asset before the full package dry run.

## Post-update checks and browser split-config targeting

For subsequent updates, use the repository's `scripts/codex-after-update.ps1`
to distinguish an unverified replacement package from plugin version drift or
pending acceptance. `-CheckApp` diagnoses the current complete non-phone bundle;
repair switches are explicit. The launcher resolves models from active
model/list rather than reverting to old hard-coded model names. See
`references/post-update-verification.md` for the status contract.

### Browser split-config patch hits a neighboring Computer Use hook

On the installed `26.1023.6621.1` merged app-initial asset, the earlier V3
in-app config regex matched Computer Use's preceding authMethod-shaped local
declaration. A browser config marker existed there while the actual browser
hook still read its original config; another patch run then changed the real
browser hook. Marker presence and first-run `patched` were therefore insufficient
to prove a complete, stable browser patch.

The V3 match now binds `featureName:browser_use` or `browser_use_external` to
its exact options local and corresponding config call. Scoped duplicates and
mismatched locals are rejected; a historical marker in a neighboring function
does not hide the missing browser target. Browser hook tests include that
neighbor unchanged, both configs repaired in one pass, repeat-run stability,
duplicates, mismatched locals and the exact installed asset. This is a source
and static-asset improvement; it does not claim a new Desktop deployment.

## Native Desktop 26.1023 hides Ultra after model/list

On Store package `26.1023.6621.0`, the catalog and `model/list` can advertise
`ultra`, `priority`, and `ultrafast` while Desktop hides those controls. Fast
still needs the request/UI authentication repair. Native Ultra no longer uses
the historical account-settings slider hook: the model query in `app-initial`
and the host capability initialization separately consult gate `1186680773`.

The native Ultra patch recognizes both complete call sites before writing. For
custom providers only, it admits the catalog's Ultra capability while preserving
the caller's include-Ultra value, enabled reasoning efforts, model capabilities,
and the official provider gate. Both sites must be pristine or both patched;
duplicates, unknown conditions, missing peers and partial markers are rejected.
Run `scripts/test-native-ultra-reasoning.ps1 -TemporaryRoot <local-test-root>
-CurrentAssetsDir <original-assets-directory>` and a full dry run. Successful
fixture and syntax checks are separate from installed Desktop acceptance.

The local `26.1023.6621.0 -> 26.1023.6621.1` deployment completed with
`verified-complete`: exact-package Desktop window launch, installed ASAR
integrity, both native Ultra markers, default `gpt-6.1-sol` model/list tiers
`priority,ultrafast`, and a captured request containing `service_tier=priority`.
All eight publishable bundled plugins passed strict version/runtime checks;
fresh Desktop native enumeration returned four windows, and Chrome plus the
in-app browser read public HTTPS page titles and meaningful AX content. The
persisted locale was `zh-CN`. Mode/language menus were not directly operated or
visually checked; native screenshot/input and upstream Ultrafast scheduling
were not exercised. Successful-run build/recovery artifacts were removed after
acceptance, with configuration backups and logs retained.

## Recoverable preparation fails on a harmless npm warning

Under Windows PowerShell 5.1, capturing a patcher with `2>&1` while
`ErrorActionPreference=Stop` can convert `npm warn deprecated asar@3.2.0` into
a terminating error before any deployment. The recoverable runner prepares the
package in a hidden independent PowerShell process with separate stdout/stderr
files and checks its actual exit code. `test-package-preparation-transport.ps1`
verifies warning preservation, nonzero exit rejection, arrays, booleans and
paths. Model-list probe transport and post-install runtime refresh reuse the
reviewed upstream PR #112 behavior; that PR's unrelated Edge changes are not
required for this local Chrome setup.

## Store update leaves old reserved marketplace and installed plugin versions

The stable mirror can match a new package while Desktop's actual
`.tmp/bundled-marketplaces/openai-bundled` descriptors and CLI installed version
records still refer to the preceding build. On `26.1023.6621.0` this mixed
`26.1023.50603` and `26.1023.51421`, left unified Computer Use referencing a
removed runtime, and caused full plugin verification to fail.

The local repair synchronizes only already published, publishable reserved
mirror entries from the installed package, with backups. It then upgrades only
already installed stale plugin records. A disabled plugin remains disabled,
including when registration fails; unrelated TOML keys are preserved and
optional plugins are not installed. Require `test-bundled-plugin-upgrade-repair.ps1`,
`test-bundled-plugin-version-drift.ps1`, and a post-restart
`-StrictVerifyOnly -VerifyAllBundledPluginsAvailable` pass. The mirror inventory,
CLI records, runtime initialization, and actual Desktop browser/native readiness
are distinct acceptance checks.

## Model Picker Shows Only One Fast Level (Missing Ultrafast Tier)

Symptoms:

- The Desktop model picker offers only the `Fast` speed tier for `gpt-5.6-sol`, while the official build ships two (`Fast` and `Ultrafast`).
- The Fast Mode MSIX patch is verified healthy, so no ASAR gate explains the missing tier, and the wire capture still reports `service_tier=priority`.

Checks:

- The official `codex-rs/models-manager/models.json` adds `{"id": "ultrafast", "name": "Ultrafast"}` to `gpt-5.6-sol` `service_tiers`; a custom catalog configured through `model_catalog_json` that predates this entry silently removes the second tier because the picker builds tier options from the served `serviceTiers`.
- Compare the file `config.toml` actually references with the official entry before editing anything. Unreferenced sibling catalogs and other providers' catalogs are not load paths.
- Verify the served data with the app-server protocol: run `codex app-server`, send `initialize`, then the `initialized` notification, then `{"jsonrpc":"2.0","id":2,"method":"model/list","params":{}}`, and inspect `serviceTiers` for the model. `params` is required; omitting it fails with `missing field params`.

Action:

- Back up the custom catalog, then backfill the missing `service_tiers` entry with the exact official shape. This is a config-layer fix; do not repack the MSIX for it.
- Restart Codex Desktop so the app-server reloads `model_catalog_json`, then re-run the `model/list` probe and require both tiers in the response before reporting success.
- Do not touch unrelated catalogs: a `cc-switch-model-catalog.json` holding other providers (for example grok) is out of scope, and a stale `models_cache.json` can still be referenced by the installed CLI binary even when its mtime is old, so verify references before deleting anything.

## Chrome Custom-Provider Request-Header Authentication Dependency

On plugin `26.917.71314` / CLI `0.155.0-alpha.16.4`, Chrome discovery and sidebar model chat can work while automation session/tab commands fail with `Codex auth token is unavailable`. They are different paths. The browser service's `sendSessionRequest` waits on the official identity-backed `codex_browser_use_agent_request_header` policy before sending an extension command. The in-app backend and `getInfo` do not take that same branch. A custom provider may legitimately set `requires_openai_auth=false`; do not infer that sidebar chat needs a ChatGPT login from this automation failure.

`scripts/patch-chrome-custom-provider-headers.cjs` selects profiles by the complete original or reversibly reconstructed original SHA-256, never a version prefix. It checks output syntax, requires exact original backups before replacement, rejects unknown/partial/mixed files, and refuses WindowsApps writes.

| Service profile | Original SHA-256 | Patched SHA-256 | Acceptance |
| --- | --- | --- | --- |
| `26.1002.52244` | `3a7d77918831295f830fece168474f35a058e89a4f1d2a85e30f57c6d32c4d76` | `20a28cd3e53bb6a67f91d52630055aa4b39928872aa383bbc21f05944da1b659` | Desktop `26.1002.7124.0` exact package source; offline behavior and cache-scope checks; post-deployment browser acceptance pending |
| `browser-desktop-0.1.1-9c7fb0d8` | `9c7fb0d8123de8959501269de45a0fb0cbab2e454a52bf677e2893fef3f48def` | `8612c2dbbfc995dadcc138e62c8c3b9f17930e6fd9fe6a89d4cbe587ee3d987b` | Desktop 26.1002 independent runtime; offline behavior and cache-scope checks; post-deployment browser acceptance pending |
| `26.930.61225` | `aeef2c040ad76dc426b875a652a0ee9c16432f9ad70e458653b6d712f489c93a` | `6b8b0831ff70dce1c4a23eb0abc0ba01a1affcd253905edffa03c333e5c86614` | Desktop `26.930.7945.1`; 52 guard/behavior and 44 cache-scope checks; Chrome/in-app AX reads, local text entry and clicks passed; Chrome request header observed |
| `26.930.41038` | `07068af5f53237edbb25f41e29991658fb3c3d1bfdadda44a324991f80b9bf82` | `531a4a8cdf81bdbd9c424393154dba6e01ca878d87dc2815b2ecd06102ab695d` | Desktop `26.930.4958.1`; 53 guard/behavior checks; Chrome and in-app browser navigation and AX reads passed after restart |
| `26.930.31730` | `925ff1452dfb9b917d96a17ab1d3b792dd492f00050d0b5542bf7e9c1c1b8e55` | `17dba7729c8d48bf3fbad01ba0d7ab883a7d6ee99636210c243b6f2a732bd573` | Desktop `26.930.3930`; 53 guard/behavior checks; navigation/read accepted on the repaired local build |
| `26.930.21537` | `c476237f0818fdcdec971a002211ae165219b2e80b3bad3c0f4035a63fa7a114` | `b4a6fd7e3eece5bef3f255a43064c52910bdaeb995f084e52c522fe08b5ce529` | Desktop `26.930.2377`; 53 offline guard/behavior checks |
| `26.928.21956` | `da0bce5e1ae47efbc20491c2d7da950cb794919e3fcbf7b93db31a235eee82d1` | `fce2fa3e2e2690b5376584c0c84d367eea809c0c0bca55a104d387c5f64c84d2` | Desktop `26.928.2636.0`; 53 offline guard/behavior checks and 41 plugin/runtime cache-scope checks; live Chrome acceptance remains separate |
| `26.928.20755` | `5d3d95d5b8878e73f09a05e110be549c7e69125fcc2c14aaea1e9855aa05e77a` | `c3d24d3245316565655d8354873865aaa952510bc496a2cf74f78d14cdefde4e` | Offline guard/behavior and cache/runtime-scope regressions; live acceptance remains separate |
| `browser-desktop-0.1.1-64b3e675` | `64b3e6758957d209c58755c9d198237021124f14060b14edb4f9b74288851667` | `83af4f1d8e6eb65f4112bea5a70524e28942e5cde5fbeeae1dd8525805efd16a` | Desktop 26.928 standalone runtime; offline regressions only |
| `browser-desktop-0.1.1-fc0660ba` | `fc0660ba45e6c10b532d8faa0c1bac704d987dad3d4b74478f49fdd82bf90086` | `f3464d8411bcbb445286cfaab704091dde577d5198528eb2cb09a5067591829e` | Issue #78 exact source; offline regressions only |
| `26.924.51851` | `d8988307ecd056703914c3bcb8294469e6cbb65bdf45c790bf6df219d4edb735` | `126ebfa5ae3711db69228639c5107d5c8547e5076dceb5f73bbce028fc97e074` | Offline guard/behavior regression; separate from the standalone runtime |
| `26.924.22138` | `b40b10c44f2397b3137c40060ace432cc2487e6075b07551a6944f81bea3bb91` | `06f3b80f6baef0e061e920bde3d5905205fded2205ed7b6f64424658219a6c8a` | Local offline guard/behavior and cache-scope regressions; live browser acceptance remains separate |
| `26.924.20706` | `bb9cb10fbe3e20514964ebedfc9151b2464b71d1c52765e81e662c88ea10b267` | `f88d7541c16f5155c2e58c4e0fc05db0cbb4b9cd5db04bdc942fd76d8f73cdc3` | Author-reported offline regressions reviewed in PR #73; not locally live-tested |
| `26.917.71314` | `2f5dbc3004622917776e033cc179d94fe778ca9ffc7b7375738471947474bcff` | `8886deea23c8ececd5156c2ee4300431307bda9b5e8910f8d82b5241cf4f38da` | Offline regressions and real Windows Chrome acceptance |
| `26.908.40834` | `3b173421bc39677842ac1005be84c9c60c15e4c574598fc5b1324eac05b03ecd` | `fc4a2f947c3d950f8cbebe4066e12f98018f8890b5a7ad9cc3ad8bb4676622e3` | Offline regressions only |
| `26.908.70816` | `dc969a0d9062bb21ea124c672dd05fdc1034cfe314cf31357a192474426903b3` | `b2b181286f2e9b4429678cea71d2954f891a4b21db7430c7740a134f47d3286d` | Offline regressions only |

The overlay catches only the exact missing-token error from the request-header policy. It then reads current config through the existing runtime API and permits only a non-`openai` provider whose own `requires_openai_auth` is explicitly boolean false, a Chrome extension client, and a supported boolean request-header capability. Its fallback is `agent_request_header_enabled=true`, never false. Normal policy results, other errors, Edge, the in-app backend, unsupported capabilities, missing configuration, and unreadable configuration keep their original behavior. The remaining origin, network, history, download, and other permission code is unchanged.

`install-computer-use-local.ps1` first probes each installed package's unmodified browser/chrome service. An unsupported official source explicitly skips only this overlay, so a future plugin version does not block unrelated base repairs; the log must not be reported as a successful Chrome auth repair. For a supported source, every existing marketplace, current-version cache, stable-cache, and mutable-mirror copy must match that source or its exact complete patch. A corrupt or mixed-version cache fails before any overlay write, even if its bytes match another supported profile. The patcher's read-only `--probe-source` reports unknown unmarked sources as `unsupported`; ordinary inspect/apply still rejects them, and partial patched sources always fail.

Desktop 26.924+ can load `@oai/browser-desktop/service` from the independent `cua_node/<runtime>/bin/node_modules` tree instead of a plugin cache. The launcher selects it by default when the browser surface is enabled and no trusted-service override is supplied. Repair and verification therefore also use the current runtime inventory and the packaged runtime's own source hash; package version `0.1.1` alone is not an identity. Plugin and standalone service hashes are different. Do not scan or modify stale runtime directories, and do not let an absent or unsupported plugin descriptor skip a supported standalone runtime.

Desktop `26.928.2636.0` / CLI `0.159.2` ships plugin service `26.928.21956` and the separate `browser-desktop-0.1.1-64b3e675` runtime service. An unsupported plugin-source warning does not establish that the standalone runtime is unsupported. Verify both exact sources. On Windows 11 with `@oai/sky 0.7.5`, the legacy `node_repl` skill can enumerate windows, capture visible content and send benign input while unified `cua_repl` still exposes only browser methods. That native success does not establish unified-surface acceptance: the installed Store ASAR still needs the separately validated `-OnlyComputerUseSurface` workflow. The existing structural gates matched `main-DkWgQSQe.js` and passed syntax validation without an ASAR patcher change. Record real Chrome navigation and unified native acceptance after installation and relaunch separately from these offline and legacy-native checks.

Desktop `26.1002.7124.0` uses policies `C_` in the plugin and `Cv` in the independent runtime. Both await caller-identity initialization before checking `codex_browser_use_agent_request_header`; an unavailable official auth token can still reject that promise. The independent complete-hash profiles preserve the newer `requestHeaderEnabled`/extension-enabled short circuit and only add the existing narrowly scoped custom-provider fallback. A configured trusted-path failure can occur earlier than this policy, so resolve the package/cache contract and test the real browser after deployment before claiming auth repair.

After the transactional update to `26.928.2636.3`, resumed Desktop acceptance exposed `computer`, `getApp`, `listApps` and `listWindows`; real Notepad capture, keyboard input and visible text entry passed. The post-install local repair, strict runtime checks and installer exit code passed too. Modern Notepad's accessibility state was unavailable, so visible target screenshots were used for acceptance. Concurrent human foreground changes had to stop briefly before validating text input. This is Windows native acceptance, not Chrome extension acceptance: Chrome was discoverable but `createBrowserTab` still failed with `nodeRepl.fetch request failed`. The runtime's request-header policy awaits remote identity initialization (`/backend-api/aura/identity`) and then Statsig; the generic fetch error alone does not establish which network/auth hop failed. Do not broaden the exact missing-token fallback to arbitrary fetch or policy errors on that evidence.

The overlay does not install optional plugins or edit config. `-StrictVerifyOnly` verifies without writing. After confirming the matching failure/profile, use the normal `-VerifyOnly` local repair path to refresh caches and reapply the overlay after plugin registration. Reset the current JavaScript kernel, rerun strict verification, and validate real Chrome operations. Keep `browser-client.mjs` byte-identical to the package. Do not disable ambient networking or security modes as a substitute; the ambient-network switch alone still fails the identity precondition.

Tests: run `node scripts/test-chrome-custom-provider-headers.cjs <original-service> <temporary-root>` for each profile. The suite covers exact hashes, partial/mixed patches, request-header policy guards, browser behavior, backup, protected-package refusal, and idempotence. `test-chrome-header-cache-scope.ps1 -OriginalService <original-service> -OtherSupportedService <different-profile-original> -RuntimeService <standalone-source> -OtherRuntimeService <different-standalone-source> -TemporaryRoot <directory>` covers plugin/runtime scope, unsupported official sources, missing current runtime files, mixed-profile rejection, whole-batch preflight, backup, read-only verification, and idempotence in isolated fixtures. Do not substitute the live-mutating `test-bundled-plugin-scope.ps1` during a no-restart publication check.

Real no-login acceptance on Windows with Desktop `26.917.9434.1` and service `26.917.71314` verified session naming, tab listing, Example Domain navigation, a local form input/click, and the actual `x-browser-agent` HTTP header at the controlled local server. Only a tool-kernel reset was needed; Desktop/provider/phone auth were not changed. The two `26.908` profiles passed the same offline guard/behavior tests against their exact source files; the original issue's Desktop `26.908.9136.0` was not reinstalled or live-tested. Do not present that offline coverage as old-Desktop end-to-end proof or claim unknown future builds are supported.

Desktop `26.924.2738.0` ships service `26.924.22138`, not `26.924.20706`. Its exact source passes 48 guard/behavior checks and 26 isolated cache-scope checks against the older `26.917.71314` profile. The live browser-client contract test also accepts the reconstructed service overlay while requiring the packaged client bytes. These checks do not prove browser execution: on an unpatched Store install with external cache junctions, the separate Desktop trusted-path generator can still reject the service before any Chrome command runs. Repair that proven ASAR gate through the guarded external-executor workflow, then retest actual navigation and input.

## Desktop 26.1007 Browser Request-Header Policy Cannot Load

Chrome can be discovered after the extension connects while `createBrowserTab` fails with `Unable to load browser request-header policy. Retry the browser command.` This was reproduced on Desktop `26.1007.2314.1`, CLI `0.162.0-alpha.17.2`, bundled plugins `26.1007.21434`, including a fresh JavaScript kernel with Chrome already running. Treat discovery, native Windows control, and browser command acceptance as separate checks.

The installed plugin service has SHA-256 `2bd293312ee752cfc49876601dcc66ed80e9fdf4e588876aa46592e1b0de612f`; the independent `browser-desktop` service has SHA-256 `8c83e93bdca10cdffa9f7af80db7775ddf1d993186dbf4b8b3d32d11e9bd9666`. Both remain unsupported by the exact missing-token overlay. In the independent source, the policy first awaits caller identity, then waits for the latest Statsig readiness promise. It requires a successful load, a Ready client, and a recognized gate result before returning the request-header value. The observed error identifies the readiness branch; it does not establish which transport, authentication, or service response caused initialization to fail. A separate unauthenticated endpoint probe is not the actual policy request and cannot establish its cause.

Do not register a new hash profile merely because the old overlay's text anchors match, broaden the exact missing-token catch to this generic error, force a gate result, or disable request headers. Capture the current host/worker proxy evidence and the real browser error; keep the policy failure separate from package repair. On the contributor's host, the existing combined surface/proxy patch installed without recovery, all four native API members returned, background enumeration found 4 windows / 40 apps, and complete root/backend/CUA host/worker environments retained the standard proxy variables. All 25 sampled app connections used the dedicated proxy. Native screenshots/input were not exercised. Chrome remained blocked by this policy error, and the in-app browser independently returned `ERR_CONNECTION_CLOSED`.

A later cold start also regenerated `mcp_servers.node_repl.env.NODE_REPL_TRUSTED_CODE_PATHS` with the Codex home and current runtime module root, omitting the exact stable marketplace entry required by the strict verifier. Preserve those generated roots, back up and validate TOML before restoring the exact required entry, then rerun scoped strict verification. That configuration repair does not establish Chrome policy acceptance or persistence through another cold start. Do not infer a broken native transport from this exact-entry assertion, and retain the stronger external-root/ASAR checks when the marketplace resolves outside the Codex home.

## Desktop 26.1007 Filters Optional Bundled Marketplace Entries

After the patched Desktop `26.1007.2314.1` starts, the package and stable mirror can contain nine publishable descriptors while `plugin list --marketplace openai-bundled --available --json` exposes only seven. `deep-research` is present, but Code Review is gated by `features.codeReviewPlugin` and unified Computer Use by `features.browserUseTinysky` plus the browser/native surface flags. This is an additional discovery failure; a passing local-runtime check without `-VerifyAllBundledPluginsAvailable` does not cover it.

The bundled-marketplace patcher recognizes the complete optional descriptor predicates and restores their availability, preserving engine selection, authentication and other descriptors. It explicitly sets `installWhenMissing:false` on these two entries: the shared catalog otherwise defaults both to automatic installation. Already installed/enabled state remains under the user's control. Absent optional descriptors are compatible with older layouts. Unknown predicates, duplicates, partial marker states, additional conditions and unknown descriptor properties fail before any write. Run `node scripts/test-bundled-marketplace-copy.cjs`, then a targeted `-OnlyBundledMarketplaceCopy -DryRun`. After the authorized in-place update, require all publishable package descriptors to appear with their current versions as installed or available; do not install an optional plugin to satisfy this assertion.

Desktop `26.1007.2314.2` post-install acceptance passed strict all-bundled verification and structured discovery of all nine publishable entries. The four installed/enabled entries remained `browser`, `chrome`, `computer-use` and `latex`; the other five remained uninstalled/disabled. Real in-app Browser and Chrome local navigation, DOM reads, Chinese form input, submission and inspected screenshots passed, as did HTTPS navigation and native background enumeration. Native Windows screenshot/input and Windows 10 guest acceptance were not exercised by this check.

## Windows PowerShell 5.1 Rejects Valid TOML Passed Through Native Stdin

If local repair reports `TOML syntax validation failed; configuration was not written.` even for a minimal valid document, verify the transport before changing the configuration. Windows PowerShell 5.1 can prefix the bytes piped to Python with `efbbbf` despite a no-BOM `$OutputEncoding`. The previous validator decoded native stdin with `utf-8`, so `tomllib` rejected the transport prefix; the real configuration can remain valid and unchanged.

The shared validator now decodes stdin with `utf-8-sig`. The independent JSON transport in the round-trip regression uses the same decoding, while the oracle still checks that generated TOML files have no BOM and that malformed candidates do not reach backup/write. Run `test-toml-config-writing.ps1 -TemporaryRoot <dir>` with Python 3.11+ under both Windows PowerShell 5.1 and pwsh; each host passed 108 cases and 349 checks. The real `-VerifyOnly` local repair also passed on Windows PowerShell 5.1 after this fix. Do not interpret this local validator failure as evidence that a newly installed ASAR cannot launch, or fold it into the client launch rollback predicate.

## Replacement Installation Removes Codex Then Fails With 0x80073D28

The package can have a valid signature and fully validated ASAR while still requiring administrator privileges for `windows.service`, `packagedServices`, or `localSystemServices`. On `26.917.9434.0`, a non-elevated external installer removed the Store package, then `Add-AppxPackage` rejected registration of its LocalSystem sandbox service with `0x80073D28`. The old uninstall-first function had no rollback. Do not attribute this to a model patch or treat an artifact check as a deployment preflight.

Use `lib/msix-safe-install.ps1`: build a higher package revision, validate deployment prerequisites first, and call `Add-AppxPackage -ForceApplicationShutdown` without `Remove-AppxPackage`. After preflight and independent-executor checks, the helper requests window closure, waits up to 15 seconds, then stops remaining processes from the exact installed directory in the installer's session. It rechecks the process path and start time before stopping, waits up to 10 more seconds for exit, and rejects deployment if identified package processes remain. A failed deployment must not trigger a remove-and-retry fallback. Verify normal Windows UAC elevation in an independent executor before service-bearing deployment. A child `Start-Process` can die with Desktop; verify ancestry rather than assuming that a hidden window is independent.

This explicit exit check targets the residual-process condition reported with `0x800700E9` / `0x80073CF9`, where AppX reports `TerminateApplications` success but Electron processes still hold the installed package open. Preserve the failed deployment events and current registration before retrying; these error codes can have other causes. Same-name processes outside the package, sibling package directories, other sessions and unidentified executable paths are not manual termination targets. Windows retains the final package-in-use checks; launch and runtime acceptance are still required after successful deployment.

Keep original program bytes in a signed higher-revision recovery MSIX until actual launch and runtime acceptance pass. The normal three patcher entrypoints perform guarded in-place deployment but do not automatically build a recovery MSIX or run a startup-recovery transaction. An external executor may call `Invoke-RecoverableMsixInstall` with a separately prepared recovery package and a real `ValidateInstalledPackage` callback. If startup validation fails after a successful update, that helper deploys the prepared recovery package once, in place. Keep logs for both update and recovery; never claim success from `Add-AppxPackage` or signing alone. Run `scripts/test-msix-safe-install.ps1` under Windows PowerShell 5.1 and PowerShell 7 for the no-uninstall contract, manifest/version preservation, non-admin rejection, identity/signature gates, same/other-version Desktop ancestry, graceful/residual process exit, path/session/PID-reuse boundaries, shutdown timeout, deployment failure, and simulated startup recovery. These fixture tests are not live installation proof.

The installer does not enumerate or delete Explorer tray entries. A responsive window or a successful icon-rectangle query does not establish a live tray owner; report a missing tray icon separately rather than claiming the process-exit check repairs it. Undocumented Explorer interfaces require independent platform acceptance before inclusion in a default installation path.

## Elevated Explorer Activation Returns Without Starting Desktop

On Desktop `26.1027.3384.0`, the recoverable installer prepared a valid `.1` patched package and a `.2` original-content recovery package, but both post-install launch checks timed out. Both callbacks used `Start-Process explorer.exe shell:AppsFolder\<AUMID>` from the elevated external PowerShell. The same registered `.2` package subsequently started normally through its ordinary user-session AUMID, so a signed package or a failed Explorer launch alone does not prove ASAR or application failure.

Use `lib/appx-launch.ps1` for the manifest-bound launch. It resolves the Desktop application's AUMID and executable, then invokes the system `IApplicationActivationManager` COM API through a static C# wrapper in the bitness-matched Windows PowerShell. Perform the COM cast in C#, not with a PowerShell cast of the ComImport class; an interface method declared extern on the class can also fail to load in Windows PowerShell 5.1. This does not bypass UAC, deployment preflight, ancestry, package integrity, or the recovery package. The recoverable runner retains exact-package process and model/runtime acceptance; the process probe prefers a visible matching-package window, rechecks liveness after enumeration, and also accepts a valid background-only launch. A process with an unreadable or different path never satisfies acceptance. Before the second repair attempt, the shared helper passed real activation and visible-process checks in both ordinary and elevated session-1 probes against the same `.4` original-content package; this is launch-helper evidence, not deployment acceptance.

The shared native PowerShell resolver uses `Sysnative` from a 32-bit process on 64-bit Windows, because `System32` would be redirected to 32-bit `SysWOW64`. The outer elevated installer bootstrap uses the same resolver. Collect child output as an array and validate a complete nonzero `uint32` PID; indexing a scalar single-line string truncates it to its first character.

Run `scripts/test-appx-launch.ps1 -TemporaryRoot <local-test-root>` under Windows PowerShell 5.1 and PowerShell 7. It checks manifest/AUMID binding, ambiguous and non-full-trust entries, the pinned COM declaration, complete PID and malformed-output handling, matching-process selection, background-only startup, and unreadable-path rejection. A 64-bit test run also launches the fixture through a real 32-bit PowerShell parent without activating an app. These tests cover launch detection and transport, not an actual package deployment. The complete non-phone patcher and recoverable runner both use this helper so future updates do not restore the elevated Explorer path.

## Signing Preparation Misses an Existing Code-Signing Certificate

A fresh PowerShell process can read raw certificates through `X509Store` before the Certificate provider has supplied its `EnhancedKeyUsageList` adapter. Checking only that property can reject an existing usable signing key, create an unnecessary replacement and open another trust prompt. Read the typed `X509EnhancedKeyUsageExtension` and require the explicit code-signing OID; keep the existing subject, private-key and expiration filters. Do not treat missing EKU or TLS-only EKU as code signing.

Run `scripts/test-signing-certificate-eku.ps1` in fresh Windows PowerShell 5.1 and PowerShell 7 processes. It checks real EKU-extension fixtures and the current certificate store read-only without creating keys, changing trust or deploying packages. If an earlier preparation stopped at a trust prompt, inspect that build before retrying and reuse the existing trusted key; do not accept a new certificate merely to get past this lookup failure. Signing success remains separate from package installation and runtime acceptance.

## MSIX Signature Reports Unknown Format When TEMP Does Not Exist

An external executor that changes `TEMP` and `TMP` must create the selected directory before setting those variables or checking an MSIX signature. On Windows PowerShell 5.1 with Desktop `26.1002.7124.0`, the same signed update and recovery packages returned `Valid` under the normal temporary directory, then `UnknownError` with a trust-provider unsupported-format message when the executor pointed both variables at a missing D-drive directory. Creating that exact directory restored `Valid` for both packages without changing their bytes, signer, publisher, or certificate trust.

For this specific error, compare the executor's actual temporary directory and existence with the successful diagnostic context before rebuilding or changing certificates. Create the task-owned staging directory with `New-Item -ItemType Directory -Force -ErrorAction Stop`, then set process-local `TEMP`/`TMP`. Repeat the unchanged signature, publisher, payload, privilege, and version checks in the independent executor. The misleading signature error is not an approval-policy rejection; do not relax signature validation, uninstall the working app, or assume that a successful check in a different environment proves the deployment environment is ready.

## Patched Package Installs But Codex Desktop Never Starts

Symptoms:

- The MSIX repack, signing, and `Add-AppxPackage` all report success, and every patch marker the patcher checks is reported as applied.
- Launching Codex does nothing: no window, and the process exits immediately. `Get-Process ChatGPT` finds nothing a second later.
- Captured stderr contains `FATAL:asar_util.cc:143 Integrity check failed for asar archive (<expected> vs <actual>)`, where `<expected>` is the hash embedded in the launcher executable and `<actual>` is the hash of the repacked `app.asar`.
- The patcher log contains a single skipped-integrity line such as `Codex.exe ASAR integrity JSON not present; skipping executable integrity update`.

Cause:

- Electron validates `resources\app.asar` at startup against a SHA-256 table embedded in the launcher executable as ASCII text: `[{"file":"resources\app.asar","alg":"SHA256","value":"<64 hex>"}]`. Repacking the archive without rewriting that value is fatal, and `--disable-features=AsarIntegrityCheck` does not bypass it.
- The launcher file name is build-dependent. Builds before 26.9xx shipped `Codex.exe` as the Electron main binary; 26.9xx ships `ChatGPT.exe` and keeps `Codex.exe` only as a thin CLI shim with no integrity table. A patcher that hard-codes the launcher name finds no table, skips the update, and ships a package that cannot start.

Checks:

- Scan every executable in the package `app` root, not one name, and not recursively: `resources\codex.exe` is a large CLI binary that never hosts the table. `scripts\lib\asar-integrity.ps1` implements this as `Get-AsarIntegrityHostCandidates` plus `Test-AsarIntegrityTargets`.
- Compute the archive hash over the ASAR JSON header only: skip the 16-byte pickle prefix, read the header length from `BitConverter::ToUInt32(prefix, 12)`, and hash exactly that many following bytes. Hashing the whole file or including the pickle size fields yields a value that never matches.
- Do not use the Electron fuse wire (sentinel `dL7pKGdnNz796PbbjQWNKmHXBZaB9tsX`) to decide whether validation is active. Recent Codex builds carry the integrity table without an inspectable fuse sentinel, so a missing sentinel is not evidence that the check is off.
- On a pristine Store package the embedded value must already equal the computed value. If it does not, the hashing logic is wrong; fix that before repacking anything.

Action:

- Repair with `Update-ElectronAsarIntegrity <app-root>` after every `asar pack`, then re-read the executable and assert each embedded value equals the freshly computed archive hash. All three MSIX patchers dot-source the shared library so this behavior cannot drift between them.
- Never let an unrecognized table format degrade into a skip. When an executable references `app.asar` but exposes no `{file,alg,value}` record, fail before repacking; shipping is worse than stopping.
- Clear the read-only attribute before writing the launcher back. `robocopy /MIR` preserves it from `WindowsApps`, so an in-place write otherwise throws.
- Replace the hash in place at the offset the regex capture group reports, keeping the byte length identical. A length change would shift every following PE offset.
- Run `scripts\test-asar-integrity.ps1 -TemporaryRoot <dir>` after touching any of this. It covers launcher discovery by content, the header-hash algorithm, tamper detection, repair, idempotence, multi-archive tables, read-only launchers, and the loud-failure path. Add `-CheckInstalledPackage` to also assert the installed package is self-consistent.
- Accept `Desktop actually starts` as the only acceptance criterion for a repack. Patch-marker counts, `service_tier=priority` wire captures, and `install-computer-use-local.ps1 -StrictVerifyOnly` all pass on a package that dies at startup.

## Strict Cache Verification Fails After Unified CUA Removes the Legacy Skill

On Desktop `26.915.4065.0`, a real unified CUA session can enumerate native windows, capture screenshots, and read Chrome and in-app browser tabs while `install-computer-use-local.ps1 -StrictVerifyOnly` fails with `missing:skills\computer-use\SKILL.md`. Desktop's CUA skill reconciliation removes the legacy skill directories when the corresponding `CUA_REPL_ENABLED_SURFACES` entry is enabled. Reinstalling the cache restores a file Desktop will remove again.

The verifier accepts only the complete absence of the legacy `skills\computer-use` directory when the CLI reports exactly one installed, enabled unified Computer Use plugin, its versioned descriptor matches, and its generated MCP manifest enables `js` and the `computer` surface with the current runtime launcher and trusted sky service. A partial skill directory, modified file, missing documentation outside that directory, disabled plugin, stale runtime path, or missing launcher still fails. The native runtime import and browser trust checks still run. Verification never recreates the retired directory.

Run `scripts/test-managed-computer-use-skill.ps1 -TemporaryRoot <temporary-root>` and strict verification after a Desktop session has reconciled the plugins. Validate screenshots and browser tabs through the real Desktop `cua_repl` session separately; a passing cache check alone does not prove those operations.

## Desktop 26.917 Removes The Separate Computer Use Node REPL Flag

The full or surface-only dry run can report `expected exactly one Windows CUA surface-gating target; found 0` even though both Darwin-only gates remain. In Desktop `26.917.6896.0`, `computerUseNodeRepl` is absent from the bundle. Requiring that property during target discovery hides the valid target; adding it back in the Windows expression leaves the computer surface permanently false.

Accept the separate modern layout only when the complete shared readiness predicate is present once. It requires `browserUseTinysky`, a non-WSL runtime, both Node executable paths, `mcpToolExposure`, and an installed, enabled, available unified CUA plugin. The minified capability helper can be renamed: Desktop `26.917.6896.0` uses `n.Gu`, while `26.917.8451.0` and `26.917.9434.0` use `n.Wu`. Match the import/export identifiers structurally in both the finder and embedded patcher without dropping any condition. Preserve that readiness value plus `computerUse` on Windows; preserve the service-app checks on Darwin. Older layouts still require their existing `computerUseNodeRepl` property. Complete previous patches with a missing or stale flag are migrated after verifying the host layout independently of the inserted patch expression. Do not remove readiness checks or rewrite generated `.mcp.json` to compensate.

The surface fixture suite covers 304 modern platform/readiness combinations for the original and renamed helpers, plus the existing 120 legacy combinations, migration, idempotency, corrupt or duplicate readiness anchors, target selection, and unchanged refusal of partial or ambiguous patches. The original contributor validated a full dry-run, signing, installation, real native screenshots, and browser reads on `26.917.6896.0`. The subsequent `n.Wu` compatibility correction was checked against the actual `26.917.9434.0` bundle with syntax and repeat-run validation; this is separate from Desktop installation or screenshot acceptance.

## Desktop 26.1021 Ships Native Windows CUA and Moves the Power Slider

On the exact Store package `26.1021.2667.0`, `main-Dk6YMjS1.js` already admits Windows in the CUA surface expression. It requires shared readiness, `computerUse`, and the installed computer plugin's `enabled` result; Darwin additionally requires `serviceAppPath`. The surviving Darwin-only condition belongs to legacy skill reconciliation. The surface patcher recognizes the complete native expression together with the unchanged readiness predicate and returns `already-open-native-windows` without writing either condition. Mixed markers, duplicate gates, missing conditions and mismatched locals are rejected.

The Power slider moved into `app-primary` and no longer carries `harborEnabled` or `ModelPickerPowerSliderImpl`. Discovery also recognizes the existing `composer.modelPicker.power` plus `PowerSlider` witnesses when the harbor gate is absent. The existing Power patcher leaves that asset unchanged. Goal discovery skips translation-only label files before running command-gate expressions, avoiding expensive unmatched regex scans while retaining legacy gate witnesses.

Run `test-computer-use-surface-patterns.ps1` and `test-native-layout-discovery.ps1 -TemporaryRoot <local-test-root> -CurrentExtractDir <extracted-asar>`. The latter reads the current asset set and checks the native slider remains byte-identical. These checks and a full DryRun establish compatibility of the selected bundle; installed-package and runtime acceptance remain separate.

## Desktop 26.1027 Splits the Main Bundle and Yoda-Minifies the Gates

On the exact Store package `26.1027.3384.0`, `.vite\build` no longer ships `main-*.js`; the Electron main code lives in `early-bootstrap.js` plus numbered `early-bootstrap-<n>-<hash>.js` chunks. The minifier reverses string comparisons and double-quotes literals. Windows CUA is still native (`h=u&&t.computerUse&&c.enabled&&("win32"===o.platform||"darwin"===o.platform&&null!=c.paths.serviceAppPath)`), the plugin exposure guard becomes `if(!r.installed||null==n||i&&"darwin"!==e.platform)return null;`, and the shared readiness predicate uses `null!=`, `(0,ns.JFB)(e,"mcpToolExposure")` and `"AVAILABLE"===s.plugin.availability`. Discovery and the embedded surface patcher accept both quoting styles and still report `already-open-native-windows` without rewriting the asset. A Yoda-shaped bundle without the native Windows branch fails closed instead of being patched. `NODE_REPL_TRUSTED_CODE_PATHS` and `CODEX_WINDOWS_REGISTERED_CORE` are double-quoted for the same reason.

This build also retires the `sites` bundled plugin: the package marketplace ships eight descriptors and only the uninstall helper remains, in the reversed form `null!=t&&"object"==typeof t&&...Object.hasOwn(t,"sites@openai-bundled")`. The native Windows copy fallback survives but loads through a lazy chunk (`r.e(523).then(r.bind(r,9496))`) with no `windows-file-copy-` filename, so detection must also accept `"win32"!==X().platform)return void await Y().cp(...)`.

The fixture suite adds a recognized native case, a refused Darwin-only Yoda variant, and idempotent repeats. On `26.1027.3384.0` the full DryRun reports `already-open-native-windows` and `patched` for every remaining gate.

## CUA Requests Time Out After Proxy Variables Are Removed

On Desktop `26.1023.6621.1`, the root and current CUA/Node REPL hosts had complete environment reads with no standard proxy variables despite an enabled explicit Windows proxy. Adding a proxy fallback to the extracted `@oai/cua-repl/bin/cua-repl.mjs` before launch and restarting Desktop restored Chrome and in-app-browser tab creation and GitHub AX reading. The local installer now manages that fallback automatically, and the recoverable installer runs it before shutdown. Use `install-computer-use-local.ps1 -OnlyRuntimeProxy` for a targeted repair and add `-StrictVerifyOnly` for read-only verification. It discovers the current explicit HTTP proxy rather than embedding this host's address, preserves supplied environment values and `--import` preload files, and rejects unknown entry shapes before writing. Originals are stored under `.codex/backups/cua-runtime-proxy`. Reapply after runtime extraction/update; reconnect or restart after a changed entry and validate both browser surfaces. A CONNECT/static pass alone is insufficient. PAC and authenticated/non-HTTP proxies remain unsupported.

On Desktop `26.1027.6604.1`, post-install local verification rejected enabled Windows PAC even though the Desktop root, app-server, CUA and Node REPL processes already inherited explicit HTTP/HTTPS proxies. A complete pair of valid, unauthenticated HTTP proxy URLs now takes precedence over system fallback discovery, leaving the runtime launcher unchanged. Partial or unsupported environment values still fail, and enabled/indeterminate PAC without that pair remains unsupported. Verify current process inheritance and both browser surfaces separately; this selection rule alone does not establish routing or browser success.

On Desktop `26.915.4065.0`, native app enumeration can work and Chrome can connect while tab creation or listing fails with `nodeRepl.fetch request failed`. Compare the actual `cua_repl` child process environment with its app-server parent. Checking `codex-computer-use-swift.exe` alone does not test the process that performs the request.

The Node REPL config builder replaces `env_vars` during Desktop reconciliation. A manual edit to the materialized plugin manifest or `config.toml` can therefore disappear on restart. The repair adds the existing standard HTTP/HTTPS/ALL/NO proxy variable names to the Windows native builder, preserving existing entries and deduplicating them. Unset variables, credentials under other names, macOS, Linux, and WSL paths are left unchanged. Proxy values are inherited at launch and are never embedded in the bundle.

Use `python scripts/probe-node-repl-proxy-env.py --pid <root-pid> --pid <current-cua-child-pid>` with x64 Python on x64 Windows to compare proxy variable names without printing their values. Identify the real persistent Desktop root and current `node_repl.exe` or `node.exe ... cua-repl.mjs` children first. The probe reads aligned UTF-16 entries across readable memory regions up to 4 MiB. Success requires the double-null terminator and stable environment pointers; partial/unreadable memory, malformed data or the limit produce `complete=false` and exit 1, with no absence claim. Presence alone does not prove proxy connectivity or browser policy acceptance.

On Desktop `26.1120.5083.0`, the materialized `mcpServers.cua_repl` command uses the package's `node_repl.exe --require-browser-access`. Match the live command and its app-server parent against the manifest. A filter for `node.exe ... cua-repl.mjs` can miss this unified CUA host. Include its `trusted-worker.js` child in the request-side environment check and track the isolated JavaScript kernel separately. On this layout, `-StrictVerifyOnly` can stop at `no current user-local Codex CLI matches` even when the Desktop backend and `CODEX_CLI_PATH` both use the current package. Confirm those live paths before applying the [package-backed runtime diagnosis](#desktop-selects-a-package-backed-cua-runtime).

When the root has the required proxy but its native CUA child loses it, run `scripts/patch_codex_fast_mode_windows_msix.ps1 -OnlyNodeReplProxyEnv -DryRun`. If both the native CUA surface and proxy inheritance are broken, use `-OnlyComputerUseSurfaceAndProxyEnv -DryRun`. These opt-in modes patch only their selected ASAR targets and reject unrelated repair switches. Use the existing signed MSIX and independent installer workflow if deployment is actually needed; a missing proxy in the root requires launch-environment diagnosis instead.

For a proxy-only build, preserve the original ASAR layout. Desktop `26.1117.3838.0`
has eight unpacked native entries. Repacking an extracted tree with plain
`asar pack` can move them inside the archive even when their extracted bytes
compare equal. The proxy-only packer now checks that exactly the selected
JavaScript entry changed. Before deployment, compare its resulting ASAR with
the Store source, including unpacked flags, link targets and integrity records.

Run `node scripts/test-node-repl-proxy-env.cjs`, `powershell -NoProfile -File scripts/test-node-repl-proxy-targeted-mode.ps1` and `python -B scripts/test-probe-node-repl-proxy-env.py`. They verify behavior, scope/idempotence/no-write failure paths and synthetic plus task-owned process reads. They do not establish a newly installed Desktop's proxy routing. After a real deployment, verify the CUA child environment and a controlled browser tab. Restarting only its JavaScript kernel does not restart the MCP process.

## Desktop 26.1027 webpack proxy anchor

Store Desktop `26.1027.3384.0` / CLI `0.166.0-alpha.5.1` moves the native Node REPL config builder into `.vite/build/early-bootstrap.js` and emits `"CODEX_WINDOWS_REGISTERED_CORE"` instead of a backtick literal. The surrounding Windows/non-WSL/CLI guards and Set-based allowlist remain equivalent. The previous targeted discovery reports zero targets despite complete live reads showing proxy variables in the Desktop/backend but absent from CUA/Node REPL hosts.

Target discovery and the proxy patcher now accept matching backtick, double-quote or single-quote delimiters while retaining the exact registered-core local binding and unique-anchor checks. Mismatched delimiters, wrong locals, duplicate targets and incomplete markers still fail closed. The resulting patch uses the existing canonical marker and is idempotent. This is a proxy-only compatibility update; the shipped native CUA readiness, installed-plugin guards, updater and model controls remain outside its scope.

The actual Store bundle passed targeted DryRun and syntax validation. Behavior fixtures cover quote equivalence and malformed bindings, and production orchestration fixtures run all three quote styles in Windows PowerShell 5.1 and PowerShell 7. These checks establish preparation compatibility, not installed routing or native screenshot/input acceptance. Recheck fresh child environments and browser operations after deployment. The system-proxy launcher approach in PR #113 addresses a different configuration; it does not replace process-level inheritance when the system proxy is intentionally disabled.

The contributor subsequently installed the proxy-only candidate as `26.1027.3384.1` without recovery. A complete 22,423-entry ASAR comparison found only `early-bootstrap.js` changed; installed ASAR/launcher hashes matched the validated candidate. Fresh Desktop reads passed for eleven core request hosts and eight custom Node children; all 66 sampled connections used the dedicated proxy with the system proxy off. Local IPC, isolated kernels and the artifact daemon were reported separately. Scoped strict verification and provider/CDN reachability passed. Native enumeration returned four windows and forty apps after one initial `list_apps` timeout; native screenshots/input were not exercised. In-app-browser HTTPS navigation and AX succeeded after a pre-repair timeout. Chrome extension/native-host checks and local-page navigation/AX passed, but two navigations to the same public HTTPS page timed out. An independent direct request timed out while an explicit-proxy request returned HTTP 200, consistent with a separate Chrome network-route limitation; this does not establish Chrome HTTPS acceptance. The optional all-bundled check still reported `deep-research` undiscoverable. These are contributor-host results, not guarantees for other versions or networks.

## Desktop 26.1103.3517 native CUA and proxy inheritance

On the exact Store source `26.1103.3517.0` / CLI `0.167.0-alpha.3.2`, the dedicated launcher still supplies the root and backend proxy environment with the Windows system proxy off. Complete live process reads found two CUA MCP and six Node REPL hosts without standard proxy variables, while the root, two backend processes and sixteen custom Node children retained them. Native `getApp`, `listApps` and `listWindows` were available, and read-only enumeration returned forty apps and five windows. The initial 136 connection samples all used the dedicated proxy; the missing CUA environment remains a defect despite that finite sample.

The current bundled AX/cache repair (`install-computer-use-local.ps1 -VerifyOnly`) and separate core `-StrictVerifyOnly` succeeded, including helper enumeration. The optional all-bundled check still found `deep-research` undiscoverable. A full `codex-after-update.ps1 -CheckApp` returned `unsupported`; the direct full DryRun preserved the native Windows CUA guard (`already-open-native-windows`) but stopped at `could not find custom model visibility filter in extracted assets`. Do not apply the pinned 26.1029 complete gate profile to this changed layout. The opt-in `-OnlyNodeReplProxyEnv -DryRun` found the unique builder in `.vite/build/early-bootstrap.js`, reported `patched`, and passed syntax and ASAR-integrity checks. The proxy behavior and targeted-mode fixture suites also passed. A fresh source-bound candidate matched all 19,791 ASAR entries with only `early-bootstrap.js` changed; comparison across 3,761 enumerated source files found only `app.asar` plus its integrity-bearing `ChatGPT.exe` changed among program payloads. This supports a narrow proxy-only candidate, not a full-model or Deep Research repair. Post-install environment, browser and native acceptance require separate evidence.

The contributor then installed the proxy-only candidate as `26.1103.3517.1` without recovery. Installed ASAR/launcher hashes matched the staged files. Fresh complete environment reads covered eleven core request processes and eight custom Node children; all retained standard proxy names. All 114 sampled Desktop-tree connections went through the dedicated proxy, with zero direct and the system proxy off. Core strict verification and provider reachability passed. Native enumeration returned forty apps/five windows; the in-app browser read an official public HTTPS page, and the Chrome extension read a domestic public HTTPS page. Chrome navigation to the same official page still timed out, consistent with an independent direct request timing out while an explicit-proxy request returned HTTP 200. An initial browser inventory logged a Statsig timeout before a later zero-error inventory. These are finite host observations; native screenshot/input, full gate repair and Deep Research discoverability were not established. The initial-to-final config diff was limited to bundled-marketplace metadata and Node REPL environment/trusted paths; selected provider/model, custom MCP, plugin states and protected auth/launcher files were unchanged.

## Desktop Selects a Package-Backed CUA Runtime

Desktop `26.1103.7773.0` could materialize the unified CUA command, Node REPL command, module roots and `CODEX_CLI_PATH` directly under the current package's `app/resources`. Live native enumeration and in-app-browser HTTPS/AX reading succeeded, while the old extracted-only verifier stopped at `no current user-local CUA Node runtime matches`. Repeatedly launching Desktop does not establish that the older extraction contract applies.

Compare the actual running backend/CUA/Node REPL executable paths with the exact current package and the active materialized manifest before choosing a repair. The current verifier recognizes a backend descended from that Desktop and validates the package-backed CUA manifest and pinned Chrome App Execution Alias without rewriting either. Run `-StrictVerifyOnly` first. A mixed layout or an unrecognized host contract still fails closed. If optional discovery is in scope, additionally run `-StrictVerifyOnly -VerifyAllBundledPluginsAvailable`; a missing optional descriptor is not a native transport failure and must not trigger installation of that plugin.

This is a per-launch layout diagnosis, not a permanent rule for all later versions. Desktop `26.1106.6628.0` was observed using extracted backend/CUA paths again while an artifact-session daemon ran from an independent `OpenAI.CodexPrimaryRuntime.v26-1110-778-0` package. After a proxy-only repack and restart as `.1`, Desktop selected package-backed backend/CUA paths; the unchanged legacy strict verifier then rejected the generated package-local CLI pin as `Non-current custom CODEX_CLI_PATH (node_repl)`. Successful shell execution, native enumeration and browser reading do not turn that strict result into a pass, and the pin error alone does not justify replacing a working native path. Keep the exact `OpenAI.Codex` identity for Desktop selection; do not select the highest version from a broad `*Codex*` inventory or treat every packaged Node process as CUA. When current paths satisfy the extracted-runtime contract, use the normal local-cache verification workflow and report its actual result instead of carrying forward a previous launch's unsupported status. Preserve the independent runtime packages and attribute environment/connection observations to each process's actual role.

Verify the requested layers separately with fresh Desktop API enumeration, complete process-environment reads and owner-attributed connection samples. When browser checks are requested, check Chrome and the in-app browser independently. Report the verifier result and the operations actually exercised. Enumeration does not establish screenshot/input acceptance, and working browser navigation does not establish complete proxy inheritance. The extracted-runtime proxy overlay is not applicable to the package-backed runtime.

When the Desktop parent retains explicit proxies but the current CUA children lose them, the existing `-OnlyNodeReplProxyEnv -DryRun` can still identify the unique builder in `early-bootstrap.js`. Require the normal syntax, ASAR integrity and complete payload-scope checks, signed recovery package and independent installer. After deployment, verify fresh child environments and routing again. Preserve the package-backed runtime and native surface during that targeted repair. Do not run the legacy local repair automatically after installing this layout merely to obtain a passing strict result.

On Desktop `26.1218.20922.0`, inspect only the `cua_repl` transport fields you need from `codex mcp list --json`. In an isolated plugin test with the packaged CLI, plugin-level `env_vars` did not extend the transport. A top-level `[mcp_servers.cua_repl]` with only `env_vars` failed with `invalid transport`. Adding the command replaced the plugin's arguments and environment. Preserve Desktop's generated browser access arguments and dynamic environment when diagnosing proxy inheritance.

## Custom stdio MCP Launchers Do Not Inherit The Default Proxy

A dedicated Desktop launcher, a healthy backend `.env`, and the CUA proxy patch can all pass while separately configured stdio MCP servers have no standard proxy variables. A connection filter restricted to `ChatGPT.exe` and `codex.exe` misses their Node launchers and servers. Identify the current Desktop process tree, attribute direct sockets to their actual owners, and use the complete-read environment probe on those processes before diagnosing the fault. A registry-mirror connection is a separate observation from a model API or CUA connection; record it instead of silently excluding it from an MCP-wide claim.

The official [configuration reference](https://learn.chatgpt.com/docs/config-file/config-reference) defines `mcp_servers.<id>.env_vars` as an additional environment-variable allowlist for stdio servers. When the parent has the intended proxy variables and an enabled local server lacks them, back up `config.toml` and merge the required names into that server's existing allowlist, preserving `env`, credentials, arguments, disabled servers, structured entries, and deliberate per-server overrides. For example:

```toml
[mcp_servers.existing_server]
# Keep the existing command, args and other configuration.
env_vars = ["HTTP_PROXY", "HTTPS_PROXY", "ALL_PROXY", "NO_PROXY", "http_proxy", "https_proxy", "all_proxy", "no_proxy"]
```

This is a user-config repair, not a reason to repack MSIX, install another MCP, change the system proxy, or replace a domestic package registry. Validate the candidate TOML before writing and compare the parsed result with the intended narrow change. Restart the affected server through a supported lifecycle or cold-start Desktop when its existing processes do not refresh; editing config does not retrofit a running process environment.

An npm launcher can use the proxy while the Node server it starts connects directly, even when both inherit `HTTP_PROXY`, `HTTPS_PROXY` and `NO_PROXY`. Check which PID owns the connection during a real tool call. For a server using built-in `fetch` on a [Node version with environment proxy support](https://nodejs.org/docs/latest-v24.x/api/http.html#built-in-proxy-support), test `NODE_USE_ENV_PROXY=1` in a fresh server process. If effective, pass the flag through that server's `env_vars` when all launchers set it. Otherwise set `NODE_USE_ENV_PROXY = "1"` in that server's existing `env` table, preserving explicit overrides. Verify the new server PID and its sockets separately from npm. This setting does not cover every networking library or Desktop's generated CUA configuration.

On one Windows host with Desktop `26.1013.4894.1` / CLI `0.163.0-alpha.10.2`, all eleven sampled core environments passed after the combined CUA repair, but six custom MCP npm launchers had no proxy variables and held direct connections to the configured domestic registry mirror. Adding the standard allowlist to four already-enabled custom stdio servers and cold-starting Desktop restored inheritance. Fourteen core/custom launcher/server environments then passed complete reads, and all eighty sampled Desktop-tree connections used the dedicated proxy with the system proxy off. This is finite environment/routing evidence, not a guarantee that every future request from every library honors those variables. Native screenshot/input was not exercised.

## Desktop 26.930.7945 and 26.1002.6548 Process and Proxy Checks

Desktop `26.930.7945.0` ships CLI `0.160.1`, bundled plugins `26.930.61225`, and Sky `0.7.5`. Identify the current Electron root, app-server, CUA MCP, Node REPL host, and trusted worker before diagnosing proxy inheritance; unrelated Node processes are not evidence of a CUA proxy fault. PR #90's connection counts and dedicated-launcher observations describe the contributor's host and were not independently reproduced here.

The existing combined `-OnlyComputerUseSurfaceAndProxyEnv` mode targets `main-gtVueRkt.js` and `src-C1dW0Du8.js`. The contributor reported combined-mode preparation and fixture validation, without installing that candidate. Separately, the maintainer installed a full repair as `26.930.7945.1`, verified its package bytes and strict runtime checks, and completed Chrome/in-app browser AX, text entry, and click checks. Do not conflate that full repair with a deployed combined-only candidate. Default native acceptance now follows the background-only workflow in `SKILL.md`.

The plugin browser service `aeef2c040ad76dc426b875a652a0ee9c16432f9ad70e458653b6d712f489c93a` is now covered by the exact `26.930.61225` custom-provider header profile above. The contributor's earlier unsupported-profile observation is historical, not current guidance. Sky `0.7.5` does not need the old request-context overlay; the standalone browser runtime is verified against its own source independently of the plugin profile.

The complete environment probe can return optional `WS_PROXY` and `WSS_PROXY` in addition to `HTTP_PROXY`, `HTTPS_PROXY`, `ALL_PROXY`, and `NO_PROXY`. Consumers must first require `complete=true`, then check the required names as a subset of `proxyKeysPresent`. A total-count-equals-four check incorrectly rejects a healthy six-name result. The complete-read regression includes this case. Presence still does not establish network connectivity or browser policy acceptance.

Desktop `26.1002.6548.0` ships CLI `0.162.0-alpha.2`, bundled plugins `26.1002.51308`, and Sky `0.7.6`. On the contributor's host the dedicated launcher retained the root proxy, while the unified CUA MCP and Node REPL hosts had complete environment reads with no standard proxy names. The generated surface was `browser`, and the live CUA session had no native API members. Refreshing stale AX/cache assets with `-VerifyOnly` restored `-StrictVerifyOnly` and real helper enumeration, but did not repair the Desktop surface or child environment. The existing combined mode finds `main-p91kJShj.js` and `src-BPM2XJL0.js` without pattern changes; dry-run, syntax, proxy/surface regression and an actual 20,814-entry ASAR content comparison passed, with only those two assets changed.

The contributor then installed that combined candidate as `26.1002.6548.1` without recovery; the independent installer and ordinary-permission launcher both exited 0. Fresh Desktop checks restored native API members and enumerated 7 windows / 40 apps, with complete standard proxy environment reads for the root, backend, CUA hosts and trusted workers. All 21 sampled app connections used the dedicated proxy. Native screenshot/input was not exercised. Chrome discovery, navigation and AX reading passed after launching Chrome. The in-app browser instead reported `ERR_CONNECTION_CLOSED`; its generated data error page then blocked subsequent operations under the existing URL policy. Keep this unresolved IAB result separate from the passing native transport and Chrome checks; do not relax that policy.

For this build the plugin browser service source is `0e1188675552812f68a2e487f6464a357c378e9534cbde2eb6f6e218dc1d1c46`, and the independent browser-desktop runtime source is `9c7fb0d8123de8959501269de45a0fb0cbab2e454a52bf677e2893fef3f48def`. Both are outside the current exact header profiles, so only that overlay is skipped; do not claim browser authentication repair from a passing runtime check. Sky `0.7.6` needs no legacy request-context overlay. On this host the optional all-bundled availability assertion also reports `deep-research` as undiscoverable while all four requested browser/native plugins are installed and enabled. Record that separately from the passing scoped strict check; it is not evidence that the required CUA cache is broken, and its cause has not been established.

## Windows Screenshot Shows an Occluding App

On Desktop `26.1013.4894.1` with `@oai/cua 0.2.6` and Sky `0.7.8`, a real QQ main window had a process-backed app identifier and a usable accessibility tree, but a separate `getScreenshot()` call displayed an overlapping Codex window with part of QQ still visible underneath. No coordinate input was sent using that wrong image. This reproduced the symptom outside a game and without the reported Codex app-identifier mismatch; missing game AX or incorrect app attribution alone therefore does not explain every occurrence.

During an already-authorized interaction diagnostic:

1. Check the current window inventory and bind the exact intended HWND. If an old window closes or a post/dialog opens a new window, enumerate again and bind that returned window instead of reusing the old handle.
2. Read the target's fresh accessibility state and confirm an exposed `Raise` secondary action. Derive its element index from that state; do not assume a root index or action exists.
3. Keep the verified Raise action and capture adjacent in one JavaScript call:

   ```javascript
   await app.performSecondaryAction(observedRaiseIndex, "Raise");
   await app.getAXStateAndScreenshot();
   ```

4. Inspect the actual image together with the accessibility state before using coordinates. If it still shows another app, stop input and retain the failure. Do not choose click locations from the occluding app or repeatedly capture the same obscured target.

On the observed QQ window, this sequence returned the intended image and allowed verified category selection, post navigation, detail-window rebinding, keyboard close, and text expansion. A prior `coordinate input geometry is unavailable` error was recovered by observing the intended foreground window and taking a fresh screenshot before the next input. An error alone does not establish that input reached another app.

`Accessibility state unavailable for window …` is a status string in the recorded Windows binding, not an exception proving that `getApp` returned no object. A screenshot can remain available when AX is absent. Conversely, a correct AX tree does not establish that screenshot pixels show the same window. If AX is absent, do not invent a Raise element; use only documented activation capabilities available in that runtime and within the user's authorized diagnostic scope.

The observations support a foreground/occlusion dependency, not a proven internal capture mechanism: no atomic before/after foreground log or native capture-backend trace was collected, and wrong-image screenshots remained in conversation tool output rather than standalone evidence files. This is an operational workaround, not an MSIX, helper, or runtime-code repair, and it does not establish correct game capture or input. Keep the separate offline window-identity mutation finding distinct; no candidate metadata guard was installed or credited for this recovery. Do not patch unknown helper binaries or repack Desktop merely because this symptom occurs.

## Windows CUA Entry Instructions Use an Unsupported App Name

The current runtime can ship `instructions/windows/computer.md` with the macOS-style `cua.getApp("Example App")` example. Windows requires `cua.listWindows()` followed by `cua.getApp({ windowId })`. `scripts/lib/windows-cua-runtime.ps1` corrects only that exact old text, preserves already-correct instructions, and refuses an unknown shape. The local repair saves the original instructions under the Codex backup directory; full MSIX repair also updates the staged copy. A screenshot acceptance must raise the selected window and compare the visible content with its accessibility tree.

## Signing Certificate Provider Is Missing

A clean Windows PowerShell host can lack the `Cert:` provider even though an existing signing certificate is present. The patcher enumerates `CurrentUser/My` through `X509Store` before invoking certificate creation. It still requires matching subject, a private key, valid expiry, and the code-signing usage. A successful package build must pass signature verification and package inspection before installation.

## Split Desktop Fast Replay When The Configured Model Lacks Priority

On Desktop `26.1215.5372.10`, the configured model `deepseek-v4-1-flash-1017` (`model_provider=custom`, `service_tier=default`) is visible in the provider catalog but advertises no `serviceTiers`, while `gpt-6.2-sol` (default), `gpt-6.3-astra`, and `gpt-6.2-astra` advertise `priority`. Requiring `priority` on the configured model would reject a valid non-phone repair without changing any user setting.

Keep the configured model unchanged and verify both facts separately: use a visible `priority`-capable catalog model (the configured model when capable, otherwise the default capable model, else the first visible capable model) to exercise the six UI and seven request replay paths, and require an explicit Fast pick on the configured model to be rejected with `does not advertise`. Record `configuredModel`, `configuredServiceTiers`, `configuredSupportsPriority`, and `desktopFast.configuredExplicitFast` alongside `replayModel`. A hidden or missing configured model, or a catalog with no visible `priority`-capable model, still fails closed. This verifies the bundle gates and model-tier contract without claiming the configured model supports Fast or sending a test turn.
