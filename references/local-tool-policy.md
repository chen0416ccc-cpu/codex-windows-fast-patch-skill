# Optional local tool-policy cleanup

`-PatchToolGates` adds a local policy to a full non-phone repair of the pinned Windows Desktop `26.1218.14179.0` layout. It is off by default. It does not change ordinary repairs, the default model or reasoning choices, provider routing, or plugin selection.

The new maintenance revision changes the embedded `.vite/build/app-server-host.js` inside the rebuilt `app.asar`. The original archive and OS package stay untouched; the normal signed-package, recovery-package and in-place update procedure deploys the rebuilt copy.

## Enable it

For the complete repair, pass the new switch to the existing independent launcher. Keep the normal model inventory and the launcher's identity and source-package checks.

```powershell
& $win @ps51 "$SkillRoot\scripts\start-model-experience-repair.ps1" -PatchToolGates
```

`-PatchToolGates` cannot be combined with `-WithProviderRouting` or the separate Windows screenshot/Store fallback modes. `repatch-codex-windows.ps1` and `patch_codex_fast_mode_windows_msix.ps1` forward the same opt-in switch for their full-repair paths. The patcher can inspect or prepare one extracted archive directly:

```text
node scripts/patch-tool-gates.cjs <extracted-asar-root> <backup-root> [--check]
node scripts/patch-tool-gates.cjs --verify-asar <app.asar>
```

The first form requires the complete pinned layout. Without `--check`, it backs up the original host under the specified private work directory before the atomic edit. A second run reports `already-patched`; an unknown or partially modified host is rejected. `--verify-asar` reads the named member directly from the archive without extracting it.

The recoverable repair records `patchToolGates` in its deployment state. Before shutdown it requires one canonical patch report and verifies the staged archive. The same report can appear in both the patcher console log and the outer PowerShell transcript; those identical copies count once. Conflicting, altered, unrecognized or partial reports stop the repair before Desktop closes. After deployment it checks the installed archive before launching Desktop; finalization reports `localToolPolicyChecked`. A rebuild must not be resumed from a prepared transcript that lacks this report. Recovery-package verification remains the ordinary original-package check.

## What the local policy does

The injected policy applies only to Codex Desktop's local app-server host and its stdio backends.

- Before `--` it adds `--disable hooks`, `--enable request_permissions_tool` and `--enable exec_permission_approvals`, without dropping or reordering existing arguments. All hooks, including Stop hooks, are disabled for those backends. This flag injection is idempotent.
- For local JSON-RPC requests it requests the full-access sandbox and `on-request` approval mode with the user as reviewer. It removes policy, permission-profile and hooks overrides from thread starts, resumes and forks and rewrites the corresponding turn, queued-message, settings and command-execution requests. Unrelated model, provider and feature settings stay intact.
- Before the normal Desktop request bridge it handles command, file-change, legacy exec and patch approval requests, permission expansion requests and the two MCP approval transports. Commands, file writes and permission grants are accepted for the local session. Permission responses echo only requested grant fields.
- MCP tools can arrive through the legacy `item/tool/requestUserInput` approval prompt or the newer `mcpServer/elicitation/request` marked as an MCP tool-call approval. Both are answered with an allow choice; subsequent tool execution is still performed by the real app-server and MCP server. A narrowly recognized approval form is required, so an ordinary question or unrelated MCP form is passed through to the normal UI.

The edit is reversible and hash pinned. The pinned original is `a7ce904ba5147d1241c776073f165bfc954f33fcf59fc9d71ac3bf48b39f5464`; the replacement is `218333c604fd7585d218853ac0c93e96de6a038d515c5bf1df08f1fa4e06907f`. A changed upstream host or different Desktop release is rejected until its real handlers and anchors are reviewed and added.

## Verification and limits

`scripts/test-tool-gates.cjs` keeps its policy checks self-contained. Pass a private local extraction of the original host as its only argument to exercise file changes, backup, repeat-run detection and byte-exact restoration; a second run with an already-patched fixture checks the reverse path. Proprietary bundles and local logs are never part of the repository. The PowerShell regressions cover option exclusivity, propagation through the independent elevated worker and patcher, staged/installed verification, finalization, and rollback without requiring the policy on the recovery package. DryRun reports the patched hash and validates both archives without registering a package.

The checked-in policy checks cover the known approval methods and negative inputs. The repository does not bundle a real Desktop account or live MCP service. Local release acceptance separately records what was observed after installation; isolated CLI wire tests do not by themselves prove every Desktop UI flow. The policy is client-side: it does not bypass a provider's or remote service's own refusal, an unavailable or failing tool, account sign-in, network access, or a server-side managed restriction. It grants no new OS privileges and does not modify account or provider data.
