# Windows 10 Computer Use Screenshot Backend

> These are hash-specific native helper compatibility profiles, not a generic binary patch. They support only the exact `@oai/sky` helper SHA-256 pairs listed below. Unknown hashes must remain untouched.

Commands below refer to the skill directory as `$SkillRoot`. Resolve it with the probe in the `Skill Root` section of `SKILL.md` before running any of them.

## Optional HWND capture overlay

Run a read-only status check first. Automatic selection follows the registered Desktop and its active app-server and REPL. An idle package-backed REPL uses the registered package. A missing or ambiguous runtime requires an explicit verified `-HelperPath`. Never choose a cached helper by modification time. Installed WindowsApps files are read-only.

Sky 0.8.0 and 0.8.1 support experimental candidate generation on the exact inputs listed below. Their live occlusion, coordinate and resource checks remain outstanding. Keep these profiles opt-in and supply an explicit verified `-HelperPath` when installing to a writable copy. Obtain explicit permission before native capture or input.

For ordinary overlapping windows, Windows 10 build 19045 supports true WGC window capture without an OS upgrade. The tested Sky 0.7.21 helper instead calls `CreateForMonitor`, caches by HMONITOR, and crops the desktop image to window coordinates. The opt-in `-WindowCapture` overlay changes the cache key to HWND, calls `IGraphicsCaptureItemInterop::CreateForWindow`, and uses a window-local crop origin. Existing input validation, callback/MTA compatibility, encoding, and session cleanup paths remain in place.

The Sky 0.7.21 overlay accepts only compatibility-patched SHA-256 `0D89485AE06573C5F65DB35C6E3999C338F2F1B08BEABEA9F9EB429C448E41CD` and produces `BAF8C5542B41B167EA04BA46C864C445F1365BBC096F1C9646748FCFF3E106E3`. The vendor input for that compatibility profile is `804E124859CA964DE65DCE5DBAACCC984CBE04EEB4A211CF142E3083A5886692`. Apply the ordinary compatibility patch first if starting from that vendor file. Unknown hashes are rejected.

```powershell
$patcher = "$SkillRoot\scripts\patch-computer-use-helper-win10.ps1"
powershell -NoProfile -ExecutionPolicy Bypass -File $patcher -WindowCapture
powershell -NoProfile -ExecutionPolicy Bypass -File $patcher -WindowCapture -Install
# Remove only the window overlay, preserving the Win10 compatibility baseline:
powershell -NoProfile -ExecutionPolicy Bypass -File $patcher -WindowCapture -Rollback
```

Ordinary status and `-Install` recognize and preserve an installed window overlay. Installation creates a hash-verified baseline backup. The lifecycle regression is `scripts/test-win10-window-capture-patch.ps1 -HelperPath <compatibility-patched-fixture>`; runtime content validation is separate.

| File offset | Change |
| --- | --- |
| `0x3CD4F` | Store HWND in the capture cache key / interop argument slot. |
| `0x3CDEC` | Set window-local crop x/y to zero. |
| `0x3D21E` | Select interop vtable slot `+0x18` (window), replacing `+0x20` (monitor). |
| `0x1387EF` | Update the error label without changing its length. |

The four guarded regions change 18 bytes; file size, PE headers, and the prior MTA/unwind patch are unchanged. Live CUA tests on Desktop 26.1111.9664.1 / Windows 10 19045.7417 verified a blue target under a red occluder, changing frames while covered, independent content from two windows, static frames, maximize/restore, movement, coordinate input, close/recreate, and a fresh helper's first occluded capture. A 1203.8-second observation collected 241 samples from the same main helper; private memory settled near 53.8 MiB and handles at 773-782 in the final two minutes. This does not establish indefinite cache stability. Minimized windows are explicitly rejected and must be restored. Mixed DPI, multiple displays, protected content, and Desktop restart are separate acceptance cases; the profile's end-to-end Desktop validation field remains unset.

## When to use this profile

Use this profile only when all of the following are true:

- The machine is Windows 10, normally build `19045`.
- Computer Use can enumerate apps or windows, but screenshot capture fails with `SetIsBorderRequired failed: The requested interface is not supported (0x80004002)`.
- The selected runtime helper is `codex-computer-use.exe` from the user-level CUA runtime, not a file under `C:\Program Files\WindowsApps`.
- Its SHA-256 is either the supported original hash or the already-patched hash. The Desktop package number is evidence, but the complete helper hash is the compatibility boundary.

| `@oai/sky` | End-to-end validated Desktop | Original SHA-256 | Patched SHA-256 |
| --- | --- | --- | --- |
| `0.4.20` | `26.707.12708.0` | `F2B2F56FCD1699B0FA32DEC3214A56A1D36B937A2ECF58CC822AB4A904551E03` | `71A13CBC4BB333F0707D2311C99DBA54D8B24D1BBB9F7CE25C3B9386577FFDDA` |
| `0.5.2` | `26.721.4979.0` | `2C4CAC168200520C2752058177EA9FE7D1CCF9A26B7287DDDFF669D41CA9AF16` | `D816B14A80370697380BA702863DA9528AA5B73ED34C2B189ACE2BF9E103BEFF` |
| `0.6.6` | `26.803.10989.0` | `BE488E66C38E12FA46850EE48C1F5E44ECDB0A3A64042E064E3A1A1DA286AC42` | `34D6EB4F23630AD6E7211898AA7678472C9ED7ACFD972C78B7D9E575A1C5C640` |
| `0.6.11` | `26.810.6296.0` | `DE07F17A7206588687A8F722E4EBFC5A4FB1BD87F91DF2C60BB5C777C6D5CDCD` | `40530E628C91EF510F81A02FD3394C18E0D322C3D68D4A0277F0B0C56A2D43CC` |
| `0.6.11` | `26.810.7004.0` | `7A95D14EBF992955D8AB8E6C57A75545ED7D18E864B0F5C1B9FE7F47685BD897` | `E84A4ECB473CF9D3B4B65BB27A298DE6602AD8A1A11B21EE0BA7BC9209FE4DA9` |
| `0.6.16` | `26.814.5167.0` | `E40BE6145157885F0E155A4247DF3B64BD5D3455A04E276503B0E2821B3EA39E` | `F35CA6D89959EDEFB4DF46A5ECC6202091AB3C63E885E6CD6CF9824D92B66EB7` |
| `0.6.16-202608171739-pr-1311460-c66628846294` | `26.814.5517.0` | `BEB498C287889D807DCCB0E1FAD8A39ED9BE6BDF084D10313B5D52BA26C1E370` | `AF7D14EE6E2B850E06798EC14117D29F1C839DB5C135A7F515DE37074DB66A23` |
| `0.6.17-202608171537-pr-1300023-7efba775c041` | `26.818.2872.0` | `29D5E113A5D24A1DD3F3CCA4245CE5AE82A56E88AF5AFCD8E0AE4CC2E5C94992` | `DC83663FBF8DEF6749296B84EAE66054D2C07530CC42A87CA4503ECF86AD3767` |
| `0.6.17-202608171537-pr-1300023-7efba775c041` | `26.818.3698.0` | `DB8F4486D527C91B80266FAF77FDC38266B1D3960EFBBA35D0A6AAB4CAAF6AEE` | `6495168DC16A35CDC33230E6512D64E660B56D13E99FE239426D228B9F86E157` |

One `@oai/sky` version can ship more than one helper binary across Desktop builds, so the table is keyed by the complete hash pair, not by the version string alone. Both `0.6.11` rows use the same five guarded regions at the same offsets; `0.6.16` and `0.6.17` keep the same callback paths and guarded bytes, but each build family has distinct whole-file hashes. Identical reported versions can still cover different binaries, so a version comparison cannot tell them apart.

The `0.4.20` original helper was also observed in Desktop `26.715.2305.0` by package inspection. That observation did not create a separate end-to-end profile. The patcher is `scripts/patch-computer-use-helper-win10.ps1`.

Do not use this profile for a plugin import error, missing helper path, stale native-host manifest, disabled Desktop feature gate, or an unsupported helper hash. Those cases still follow the normal Computer Use Only or MSIX routing in `SKILL.md`.

## Root cause

Two independent Windows 10 compatibility failures were confirmed.

1. The helper treats `IGraphicsCaptureSession3::IsBorderRequired` as mandatory. Windows 10 does not expose that optional interface, so `QueryInterface` returns `E_NOINTERFACE` (`0x80004002`) and the helper aborts an otherwise valid capture session.
2. Skipping the optional border call exposes a second failure. The `FrameArrived` delegate starts `SoftwareBitmap.CreateCopyFromSurfaceAsync`, installs its completion handler, and then waits synchronously. On Windows 10 the asynchronous surface copy cannot complete until the `FrameArrived` callback returns, so the callback and copy operation deadlock each other.

Debug evidence showed that session setup itself was healthy: `StartCapture`, `add_FrameArrived`, `FrameArrived`, and `TryGetNextFrame` all returned successfully before the synchronous wait stalled.

## Patch design

The patch keeps the existing frame acquisition, SoftwareBitmap conversion, JPEG encoding, result channel, and error handling. It changes only the Windows 10-incompatible boundaries:

- Failure to obtain the optional border-control interface continues into normal capture setup.
- The callback vtable points to a small wrapper in an existing executable padding region.
- The wrapper uses a byte in the existing closure as a one-shot scheduling flag, retains the delegate, creates one worker thread, and returns immediately.
- The worker initializes WinRT as MTA, calls the original callback body, uninitializes WinRT, releases the delegate, and exits.
- Re-entry while a request is already scheduled follows the original normal return path instead of the error path.

No executable is stored in this repository. The patcher reconstructs the validated result from guarded byte ranges and refuses to write unless the complete input and output hashes match the profile.

| `@oai/sky` | File offset | Virtual address | Purpose |
| --- | --- | --- | --- |
| `0.4.20` | `0x000BB5D1` | `0x1400BC1D1` | Skip the optional border-interface failure path. |
| `0.4.20` | `0x000BFA4F` | `0x1400C064F` | Send the busy/re-entry branch to the normal return tail. |
| `0.4.20` | `0x000BFA60` | `0x1400C0660` | Continue after the existing one-shot flag check. |
| `0.4.20` | `0x0012C94E-0x0012C9FC` | `0x14012D54E-0x14012D5FC` | Wrapper, thread creation/failure cleanup, and MTA worker. |
| `0.4.20` | `0x0013C050` | `0x14013D650` | Redirect the `FrameArrived` delegate vtable entry to the wrapper. |
| `0.5.2` | `0x000BC7C1` | `0x1400BD3C1` | Skip the optional border-interface failure path. |
| `0.5.2` | `0x000C0C3F` | `0x1400C183F` | Send the busy/re-entry branch to the normal return tail. |
| `0.5.2` | `0x000C0C50` | `0x1400C1850` | Continue after the existing one-shot flag check. |
| `0.5.2` | `0x0012DF37-0x0012DFE5` | `0x14012EB37-0x14012EBE5` | Wrapper, thread creation/failure cleanup, and MTA worker. |
| `0.5.2` | `0x0013D918` | `0x14013E918` | Redirect the `FrameArrived` delegate vtable entry to the wrapper. |
| `0.6.6` | `0x00047E01` | `0x140048A01` | Skip the optional border-interface failure path. |
| `0.6.6` | `0x0004CF86` | `0x14004DB86` | Send the busy/re-entry branch to the normal return tail. |
| `0.6.6` | `0x0004CF97` | `0x14004DB97` | Continue after the existing one-shot flag check. |
| `0.6.6` | `0x0014868F-0x0014873D` | `0x14014928F-0x14014933D` | Wrapper, thread creation/failure cleanup, and MTA worker. |
| `0.6.6` | `0x0014B128` | `0x14014C928` | Redirect the `FrameArrived` delegate vtable entry to the wrapper. |
| `0.6.11` | `0x00047E01` | `0x140048A01` | Skip the optional border-interface failure path. |
| `0.6.11` | `0x0004CF86` | `0x14004DB86` | Send the busy/re-entry branch to the normal return tail. |
| `0.6.11` | `0x0004CF97` | `0x14004DB97` | Continue after the existing one-shot flag check. |
| `0.6.11` | `0x0014868F-0x0014873D` | `0x14014928F-0x14014933D` | Wrapper, thread creation/failure cleanup, and MTA worker. |
| `0.6.11` | `0x0014B128` | `0x14014C928` | Redirect the `FrameArrived` delegate vtable entry to the wrapper. |
| `0.6.16` | `0x00047E01` | `0x140048A01` | Skip the optional border-interface failure path. |
| `0.6.16` | `0x0004CF86` | `0x14004DB86` | Send the busy/re-entry branch to the normal return tail. |
| `0.6.16` | `0x0004CF97` | `0x14004DB97` | Continue after the existing one-shot flag check. |
| `0.6.16` | `0x001486AF-0x0014875D` | `0x1401492AF-0x14014935D` | Wrapper, thread creation/failure cleanup, and MTA worker. |
| `0.6.16` | `0x0014B128` | `0x14014C928` | Redirect the `FrameArrived` delegate vtable entry to the wrapper. |

The `0.6.16` rows apply unchanged to the `0.6.16-202608171739-pr-1311460-c66628846294` helper shipped with Desktop `26.814.5517.0`, and to both `0.6.17-202608171537-pr-1300023-7efba775c041` helpers shipped with Desktop `26.818.2872.0` and `26.818.3698.0`: same offsets, same original bytes, same patched bytes.

## Apply and verify

First run the script without a write mode. It reports `original-patchable`, `patched`, or `unsupported`:

```powershell
$patcher = "$SkillRoot\scripts\patch-computer-use-helper-win10.ps1"
powershell -NoProfile -ExecutionPolicy Bypass -File $patcher
```

For an exact original helper fixture, `-ComputeCandidateHash` performs the guarded byte transformation in memory and returns the complete candidate SHA-256 without writing the helper. This regression path is intentionally usable on a non-Windows-10 development host; it does not bypass the Windows 10 gate for `-Install`:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File $patcher -HelperPath "<fixture-helper>" -ComputeCandidateHash
```

Install only after the reported path, version, build, and hash match the supported profile:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File $patcher -Install
```

The installer writes a verified original backup under:

```text
%USERPROFILE%\.codex\backups\computer-use-helper\<desktop-version>-sky-<sky-version>-<original-hash-prefix>\codex-computer-use.exe.original
```

Then run the existing local plugin checks:

```powershell
$localRepair = "$SkillRoot\scripts\install-computer-use-local.ps1"
powershell -NoProfile -ExecutionPolicy Bypass -File $localRepair -VerifyOnly
powershell -NoProfile -ExecutionPolicy Bypass -File $localRepair -StrictVerifyOnly
```

Finally validate the real Computer Use route, not a separate screenshot utility:

- First Explorer screenshot after a helper restart.
- Repeated screenshots of the same static window.
- A dynamic Task Manager performance view with captures spaced about two seconds apart.
- Accessibility text and `list_windows`.
- Thread and handle counts after warm-up and after repeated batches.

## Roll back

Rollback is also hash guarded. It accepts only the validated patched helper and the matching original backup:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File $patcher -Rollback
```

After rollback, the helper SHA-256 must be the original profile hash. A later Store or runtime update with a different helper hash requires a fresh analysis; do not migrate these offsets by assumption.

## Validated evidence

The helper profile passed the following Windows 10 tests on Desktop `26.707.12708.0`:

| Test | Result |
| --- | --- |
| Cold Explorer capture | Passed; first capture about `629 ms`. |
| Repeated static capture | Two batches of ten, all successful; subsequent captures about `31-96 ms`. |
| Resource stability | Warm-up baseline `24` threads / `506` handles; batches settled at `18/501` and `19/503`, with no linear growth. |
| Dynamic capture | Three Task Manager performance frames two seconds apart produced three distinct image-data hashes. |
| Accessibility | Explorer tree length `8708`, including the expected folder name. |
| Window enumeration | Explorer and Task Manager both returned by `list_windows`. |
| Local plugin verification | `client import ok`, `helper transport ok`, and `verification ok`. |

### `@oai/sky 0.5.2` / Desktop 26.721 validation

Desktop `26.721.4979.0` introduced `@oai/sky 0.5.2` with original helper SHA-256 `2C4CAC168200520C2752058177EA9FE7D1CCF9A26B7287DDDFF669D41CA9AF16`. The old offsets were not reused. Migration evidence was rebuilt on Windows 10 build `19045`:

- The exact `0.4.20` original/patched pair differed by `169` bytes. The `0.5.2` `FrameArrived` callback and normal-return tail matched the old implementation and moved by `+0x11F0`; the vtable uniquely pointed to the new callback.
- The optional-interface path, callback guards, import slots, and executable tail padding were independently located in `0.5.2`. The reconstructed offline result remained a valid x64 PE, differed by the same `169` bytes, and produced complete output SHA-256 `D816B14A80370697380BA702863DA9528AA5B73ED34C2B189ACE2BF9E103BEFF`.
- Disassembly of the reconstructed wrapper resolved to the new `CreateThread`, `CloseHandle`, `RoInitialize`, and `RoUninitialize` IAT slots and the new original callback address. No `WindowsApps` file was edited in place.
- An isolated lifecycle test passed `original -> patched -> idempotent install -> rollback -> idempotent rollback`. The live install stored the original at `.codex\backups\computer-use-helper\26.721.4979.0-sky-0.5.2-2C4CAC16\codex-computer-use.exe.original`, then verified the complete patched hash. A transient first install attempt encountered a still-closing helper image lock and left the live hash unchanged; the patcher now waits up to five seconds for each stopped helper process before replacement.
- `install-computer-use-local.ps1 -VerifyOnly` and `-StrictVerifyOnly` both returned `client import ok`, `helper transport ok`, and `verification ok`, without replacing the patched helper.

| Test | Result |
| --- | --- |
| Cold Explorer capture | Passed through the plugin's `computer-use-client.mjs`; `945x639` image returned and the previous `SetIsBorderRequired / 0x80004002` error disappeared. |
| Repeated static capture | Two batches of ten succeeded. Captures were about `25-50 ms`; all ten data URLs within each unchanged foreground batch had an identical SHA-256. |
| Screenshot resource stability | Main helper baseline after the first capture was `59` threads / `658` handles, plus the expected one-thread cursor-manager child at `162` handles. After twenty static captures and a two-second settle it was `55/665` plus `1/162`, with no linear growth. |
| Dynamic capture | Three Task Manager performance frames spaced two seconds apart completed in `32-39 ms` and produced three distinct SHA-256 values. A further ten screenshot-only captures completed in `24-37 ms`. |
| Accessibility | Explorer tree length `5723`, including the expected folder name. |
| Window enumeration | Explorer and Task Manager were returned by `list_windows`; the test-created Task Manager window was closed afterward. |
| Session cleanup | Both the main helper and cursor-manager child exited when the Computer Use validation session ended; no helper process remained. |

The compatibility-only profiles capture a monitor-backed window region. Activate their target before deterministic content validation; overlapping windows can appear in that region. The separately guarded HWND overlay above addresses this behavior for its exact Sky 0.7.21 helper.

### `@oai/sky 0.6.6` / Desktop 26.803 validation

Desktop `26.803.10989.0` ships `@oai/sky 0.6.6` with original helper SHA-256 `BE488E66C38E12FA46850EE48C1F5E44ECDB0A3A64042E064E3A1A1DA286AC42`. The prior profiles were not reused. A fresh Windows 10 build `19045` analysis located the new optional-interface path, callback guards, import slots, executable padding, and vtable target:

- The exact guarded rewrite changes five regions: optional-border path at file offset `0x47E01` (`4889c34189d6eb50` -> `e980000000909090`), busy return at `0x4CF86` (`0f85f5340000` -> `0f85d8340000`), one-shot flag at `0x4CF97` (`740d` -> `eb0d`), a 175-byte MTA wrapper at `0x14868F`, and the callback vtable pointer at `0x14B128` (`43db044001000000` -> `8f92144001000000`).
- IDA/radare2 resolution confirmed the wrapper's `CreateThread`, `CloseHandle`, `RoInitialize`, and `RoUninitialize` IAT calls and the original `FrameArrived` callback at `0x14004DB43`. The wrapper VA is `0x14014928F`; no executable under `WindowsApps` was modified.
- On Windows 10, the isolated regression script `scripts/test-computer-use-helper-win10-patch.ps1` passed `original -> patched -> idempotent install -> rollback -> idempotent rollback`, complete input/output SHA-256 checks, and rejection of an unknown hash. On newer Windows builds, the same script verifies the in-memory candidate hash, proves that `-Install` is rejected without changing the fixture, and still checks unknown-hash rejection. The live Windows 10 install stored the original at `.codex\backups\computer-use-helper\26.803.10989.0-sky-0.6.6-BE488E66\codex-computer-use.exe.original`.
- After installation, `install-computer-use-local.ps1 -StrictVerifyOnly -VerifyAllBundledPluginsAvailable` returned `runtime import ok` and `verification ok`. A persistent Node REPL was reset; `sky.list_windows()` ran in one call, then independent calls activated an enumerated Explorer test window and returned a `1125x639` screenshot. The inspected image showed the expected folder contents, and the repeated independent screenshot also returned normally. The former `SetIsBorderRequired / 0x80004002` failure did not recur.
- Cold capture completed in about `452 ms`; two later batches of ten unchanged Explorer captures all succeeded in about `31-48 ms`, with one stable SHA-256 per batch. Accessibility text length was `3419`.
- Main-helper resources were `58` threads / `661` handles after the first capture and `55/662` after twenty static captures plus a two-second settle. The cursor-manager child remained at one thread / `166` handles, with no linear growth.
- In a fresh helper session, three CPU Performance-page Task Manager captures spaced about `2.1` seconds apart were each `666x593`, completed in `50-51 ms`, and produced three distinct SHA-256 values: `42764DC1...A68C1`, `6AB486EA...B787`, and `6845A929...7A361`. The test-created Task Manager window was closed afterward.

This profile has a complete hash guard plus real cold, repeated-static, dynamic-image-change, accessibility, enumeration, and post-warm-up resource-stability validation. It has not been promoted to a generic cross-version rule; any later helper update must be analyzed and validated independently. Unknown hashes remain untouched.

### `@oai/sky 0.6.11` / Desktop 26.810 validation

Desktop `26.810.6296.0` ships `@oai/sky 0.6.11` with original helper SHA-256 `DE07F17A7206588687A8F722E4EBFC5A4FB1BD87F91DF2C60BB5C777C6D5CDCD`. On Windows 10 build `19045`, window enumeration succeeded but screenshot capture reproduced `SetIsBorderRequired failed: 不支持此接口 (0x80004002)`.

- The `0.6.11` helper has the same `1,895,728`-byte image size as the validated `0.6.6` helper. Binary comparison found `5,596` changed bytes in `126` ranges, limited to the PE header and version/signing resources; the five guarded code/data regions above are byte-identical.
- IDA confirmed the same optional-interface failure path, original `FrameArrived` callback at `0x14004DB43`, one-shot/busy guards, vtable entry, executable padding, and unchanged IAT slots for `CreateThread`, `CloseHandle`, `RoInitialize`, and `RoUninitialize`.
- Applying the five guarded transformations in memory produced complete candidate SHA-256 `40530E628C91EF510F81A02FD3394C18E0D322C3D68D4A0277F0B0C56A2D43CC`. The isolated regression passed install, idempotent install, rollback, idempotent rollback, and unknown-hash rejection for both `0.6.11` and the prior `0.6.6` fixture.
- Live installation stored the original at `.codex\backups\computer-use-helper\26.810.6296.0-sky-0.6.11-DE07F17A\codex-computer-use.exe.original`. Both local verification modes passed afterward.

| Test | Result |
| --- | --- |
| Cold Explorer capture | Passed; `1125x639` image returned and the previous `0x80004002` error disappeared. |
| Repeated static capture | Ten identical Explorer frames completed in `32-47 ms`, followed by twenty more captures in `30-53 ms` (`35 ms` average). |
| Dynamic capture | Three Task Manager frames spaced two seconds apart completed; the second and third frames differed from their predecessor. |
| Accessibility | Explorer tree length `6588`, including the expected folder name. |
| Resource stability | After warm-up and repeated batches the main helper remained near `54-55` threads and `788-794` handles; no linear growth was observed. |
| Window enumeration | Explorer and Task Manager were both returned by `list_windows`; the test-created Task Manager window was closed afterward. |

As with every prior profile, this is an exact input/output hash pair. A later helper hash must be analyzed independently even when the guarded regions appear unchanged.

### `@oai/sky 0.6.11` helper `7A95D14E` / Desktop 26.810.7004.0 validation

Desktop `26.810.7004.0` ships `@oai/sky 0.6.11` again, but with a different helper binary: original SHA-256 `7A95D14EBF992955D8AB8E6C57A75545ED7D18E864B0F5C1B9FE7F47685BD897`. The version string alone was therefore not sufficient to select a profile, and the prior `DE07F17A` profile was correctly rejected as an unsupported hash before any patch attempt.

- Both helpers are `1,895,728` bytes. Binary comparison found `4,266` changed bytes across `75` ranges. Mapping every changed offset onto the PE section table placed `2` bytes in the PE header and `4,264` bytes in the overlay, with zero differences in `.text`, `.rdata`, `.data`, `.pdata`, `.fptable`, and `.reloc`. The new helper is code-identical to the validated one; the differences are the PE timestamp, version resource, and Authenticode signature.
- All five guarded regions were re-read from the new binary and matched the profile's original bytes exactly at the same offsets.
- Applying the five guarded transformations in memory produced complete candidate SHA-256 `E84A4ECB473CF9D3B4B65BB27A298DE6602AD8A1A11B21EE0BA7BC9209FE4DA9`, which the live install then reproduced exactly.
- Live installation stored the original at `.codex\backups\computer-use-helper\26.810.7004.0-sky-0.6.11-7A95D14E\codex-computer-use.exe.original`.
- The isolated regression passed `original -> patched -> idempotent install -> rollback -> idempotent rollback` plus unknown-hash rejection.

| Test | Result |
| --- | --- |
| Cold Explorer capture | Passed; `1125x639` image returned and no `0x80004002` error appeared. |
| Repeated static capture | Ten identical Explorer frames; first capture `476 ms` cold, remaining nine `31-45 ms`. |
| Dynamic capture | Eight Task Manager Performance-tab frames spaced `1.1 s` apart were all distinct (`8/8`), proving live frames rather than a cached first frame. |
| Accessibility | Explorer tree length `8234`; Task Manager tree resolved the tab control and `性能` tab item. |
| Resource stability | One helper process across `20` post-warm-up captures: threads `21 -> 23 -> 23`, handles `527 -> 542 -> 544`; both plateaued with no linear growth. |
| Window enumeration | Explorer, Task Manager, VS Code, and Clash Verge returned by `list_windows`; test-created windows were closed afterward. |

Because the Processes tab does not repaint while backgrounded, a dynamic-capture check must activate the window and select a continuously animating view; otherwise identical frames are expected and prove nothing about the `FrameArrived` patch.

### `@oai/sky 0.6.16` / Desktop 26.814.5167.0 validation

Desktop `26.814.5167.0` ships `@oai/sky 0.6.16` with a new `1,895,728`-byte helper. The original helper SHA-256 is `E40BE6145157885F0E155A4247DF3B64BD5D3455A04E276503B0E2821B3EA39E`; the previous profile was not reused by version number alone. Static analysis revalidated the optional-interface path, busy/one-shot guards, import slots, original `FrameArrived` callback, and a separate executable padding region at file offset `0x1486AF` (virtual address `0x1401492AF`). The vtable entry at `0x14B128` redirects from `43db044001000000` to `af92144001000000`.

- The guarded in-memory rewrite produces complete candidate SHA-256 `F35CA6D89959EDEFB4DF46A5ECC6202091AB3C63E885E6CD6CF9824D92B66EB7`. Integration testing independently reproduced that hash from a second exact-hash fixture without modifying the live helper.
- The wrapper retains the existing `CreateThread`, `CloseHandle`, `RoInitialize`, and `RoUninitialize` import slots and the original callback at `0x14004DB43`. No executable under `WindowsApps` is modified.
- The contributor's Windows 10 regression passed `original -> patched -> idempotent install -> rollback -> idempotent rollback`, complete input/output hash checks, and unknown-hash rejection. Integration testing on Windows build `26200` reproduced the candidate hash from a D-drive fixture, confirmed that the platform guard rejected `-Install` without changing the fixture, and repeated unknown-hash rejection. The contributed live run stored its original backup under `.codex\backups\computer-use-helper\26.814.5167.0-sky-0.6.16-E40BE614`.

The contributor's Windows 10 validation reported:

| Test | Result |
| --- | --- |
| Cold Explorer capture | Passed through the real Computer Use route; `1125x639` image returned and no `SetIsBorderRequired / 0x80004002` error recurred. |
| Repeated static capture | Ten unchanged Explorer captures succeeded; all underlying image data URLs had the same SHA-256 `49dd0400f32004013d8cd2854799d140e8d4b554a28dfd19bb57bafa265e9368`. |
| Dynamic capture | Eight Task Manager Performance-tab frames spaced about `1.2 s` apart were all distinct (`8/8`); each was `666x593`. |
| Accessibility | Task Manager text exposed the tab control with the `性能` item and live CPU, memory, disk, network, and GPU nodes; the captured tree was `4764` characters. |
| Resource stability | During twenty warm-up captures, the single main helper stayed at `51` threads / `784` handles across repeated half-second samples; no linear growth was observed. |
| Window enumeration | Explorer and Task Manager were returned by `list_windows`; the validation session used the existing helper and cursor-manager child. |

As with every other profile, this is an exact input/output hash pair. A later helper hash requires independent PE/code analysis and real static/dynamic Computer Use validation.

### `@oai/sky 0.6.17-202608171537-pr-1300023-7efba775c041` helper `29D5E113` / Desktop 26.818.2872.0 validation

Desktop `26.818.2872.0` reports `@oai/sky 0.6.17-202608171537-pr-1300023-7efba775c041` and ships a helper whose complete SHA-256 is `29D5E113A5D24A1DD3F3CCA4245CE5AE82A56E88AF5AFCD8E0AE4CC2E5C94992`. The `0.6.16` profiles were not reused, because the patcher requires the reported version string to equal the profile's declared `SkyVersion` and the whole-file hash to match. Region analysis found the five guarded regions unchanged from both `0.6.16` profiles: same file offsets, same original bytes, and the same patched bytes, including the `0x14B128` vtable redirect from `43db044001000000` to `af92144001000000`. Three consecutive Desktop builds now share one guarded-code layout while each ships a distinct whole-file hash.

- The guarded rewrite produces complete candidate SHA-256 `DC83663FBF8DEF6749296B84EAE66054D2C07530CC42A87CA4503ECF86AD3767`.
- The original backup is stored under `.codex\backups\computer-use-helper\26.818.2872.0-sky-0.6.17-202608171537-pr-1300023-7efba775c041-29D5E113`, so no two helper profiles share a backup directory.
- No executable under `WindowsApps` is modified. The helper lives in the user-level `cua_node` runtime at `bin\node_modules\@oai\sky\bin\windows\codex-computer-use.exe`.
- `scripts/test-computer-use-helper-win10-patch.ps1 -SkyVersion 0.6.17-29D5E113` passed `original -> patched -> idempotent install -> rollback -> idempotent rollback` with complete input/output hash checks and unknown-hash rejection, reporting `ALL_TESTS_PASSED`. Re-running the harness for `0.6.16` and `0.6.11-7A95D14E` still reports `ALL_TESTS_PASSED`.
- A read-only run of the patcher reports `State: patched`, `EndToEndValidatedDesktopVersion` equal to `CurrentDesktopVersion` (`26.818.2872.0`), and Windows build `19045`.

Windows 10 validation on build `19045` reported:

| Test | Result |
| --- | --- |
| Runtime import | `runtime import ok` with `method=list_windows` returning the animated capture target. |
| Static capture | Eight captures, all eight frames unique; no cached first frame was returned. |
| Dynamic capture | Twenty captures of a continuously animating view, all twenty frames unique; twenty-eight unique frames across both batches. |
| Resource stability | Helper worker threads went `57 -> 59` and then stayed at `59` for every later capture; handles went `693 -> 699` and then oscillated between `697` and `699`; working set stayed at `56 MB`; the broker process stayed flat at `4` threads / `164` handles. No linear growth. |
| Error signature | No `SetIsBorderRequired`, `0x80004002`, or `E_NOINTERFACE` occurred in any capture, and the helper wrote nothing to stderr. |

Two capture-target constraints were confirmed while building that evidence, and both are independent of this patch:

- Computer Use refuses to act on a browser window on Windows and ends the turn with `could not determine the current browser URL on Windows with enough confidence to enforce policy`. A dynamic-capture target must therefore be a non-browser window.
- `list_windows` does not enumerate a window hosted by `powershell.exe`; it attributes windows to the owning image and reports an unknown owner as `process:<full path>`. A dynamic-capture fixture must be a real executable.

As with every other profile, this is an exact input/output hash pair. A later helper hash requires independent PE/code analysis and real static/dynamic Computer Use validation.

### `@oai/sky 0.6.17-202608171537-pr-1300023-7efba775c041` helper `DB8F4486` / Desktop 26.818.3698.0 validation

Desktop `26.818.3698.0` reports the same `@oai/sky 0.6.17-202608171537-pr-1300023-7efba775c041` version string as Desktop `26.818.2872.0` but ships a different helper binary, complete SHA-256 `DB8F4486D527C91B80266FAF77FDC38266B1D3960EFBBA35D0A6AAB4CAAF6AEE`. The `29D5E113` profile was correctly rejected as an unsupported hash before any patch attempt, which is the first case where two Desktop builds report an identical version string and still require separate profiles. PE analysis proved the new helper is code-identical:

- Both helpers are `1,895,728` bytes with an identical section table (`.text` raw `0x400-0x148800`, `.rdata` `0x148800-0x1B5A00`, `.data`, `.pdata`, `.fptable`, `.reloc` ending at `0x1CB000`).
- Binary comparison found `966` changed bytes across `47` ranges. Mapping every changed offset onto the PE section table placed `2` bytes in the PE header (the optional-header `CheckSum` field at file offset `0x158`) and `964` bytes in the overlay, with zero differences in `.text`, `.rdata`, `.data`, `.pdata`, `.fptable`, and `.reloc`. Unlike the `7A95D14E` migration, even the version resource is unchanged: the only differences are the PE checksum and the Authenticode signature, so this build is a re-signed copy of the validated code.
- All five guarded regions were re-read from the new binary and matched the profile's original bytes exactly at the same offsets, including the `0x14B128` vtable redirect from `43db044001000000` to `af92144001000000`.
- Applying the profile's patched bytes to the `29D5E113` original reproduced its published candidate hash `DC83663FBF8DEF6749296B84EAE66054D2C07530CC42A87CA4503ECF86AD3767` exactly, which validates the transformation before it is applied to the new binary.
- The guarded rewrite produces complete candidate SHA-256 `6495168DC16A35CDC33230E6512D64E660B56D13E99FE239426D228B9F86E157`.
- The original backup directory is keyed by the helper hash prefix, so the `29D5E113` and `DB8F4486` profiles never share a backup directory even though their version strings are identical.
- `scripts/test-computer-use-helper-win10-patch.ps1 -SkyVersion 0.6.17-DB8F4486` passed `original -> patched -> idempotent install -> rollback -> idempotent rollback` with complete input/output hash checks and unknown-hash rejection, reporting `ALL_TESTS_PASSED`. Re-running the harness for `0.6.17-29D5E113`, `0.6.16`, and `0.6.11-7A95D14E` still reports `ALL_TESTS_PASSED`.

As with every other profile, this is an exact input/output hash pair. Code-identity evidence justifies reusing the guarded regions; it does not remove the hash guard.

### Desktop 26.715 upgrade-repair regressions

The Store upgrade to Desktop `26.715.2305.0` (`codex-cli 0.145.0-alpha.18`) was also checked after a full MSIX repatch on Windows 10 build `19045`:

- The live package was restored from `SignatureKind=Store` to `SignatureKind=Developer`, and a second full dry run reported every patch target as `already-patched`.
- Fast Mode wire verification reached `/v1/responses` with `service_tier=priority`.
- The Fast verifier used the copied work-package CLI because the installed WindowsApps CLI was not directly executable under the package ACL; no manual `PATH` override was required after the verifier fallback was added.
- The selected `@oai/sky 0.4.20` runtime helper remained at the documented patched SHA-256; no binary rewrite or cross-version helper copy was needed.
- `install-computer-use-local.ps1 -StrictVerifyOnly` passed with `client import ok`, `helper transport ok`, and a `1920x1080` screenshot transport.
- Current-startup Desktop logs reported `computer-use native pipe startup ready`, browser availability as `reason=local-patched`, and all seven bundled plugins in the runtime marketplace, without the documented negative marketplace/helper-path markers.

The later Store upgrade to Desktop `26.715.3651.0` (the same `codex-cli 0.145.0-alpha.18`) was rechecked on 2026-07-18. No new ASAR patch target was required:

- The package was restored from `SignatureKind=Store` to `SignatureKind=Developer`; the signed patched MSIX SHA-256 was `3E010051AA8E21CF92E6531FE5EEE9B0941A890C8FB7AA5AFC639165E3D28A8C`, and a full idempotency dry run reported every target as `already-patched`.
- A missing `computer-use` cache manifest and a five-plugin runtime marketplace were repaired locally. After restart, all seven bundled plugins were installed and enabled, browser availability reported `reason=local-patched`, the native pipe was ready, and no documented marketplace/helper-path/integrity failure marker appeared.
- Fast wire verification again reached `/v1/responses` with `service_tier=priority`; strict Computer Use verification returned a `1920x1080` screenshot while the helper retained the documented patched SHA-256.
- Chrome extension, native-host manifest, launch dry run, and the Windows sandbox smoke test passed.

These are upgrade-repair regression checks for the `0.4.20` profile. The deeper end-to-end helper validations were performed on Desktop `26.707.12708.0` for `0.4.20`, Desktop `26.721.4979.0` for `0.5.2`, Desktop `26.803.10989.0` for `0.6.6`, Desktop `26.810.6296.0` and `26.810.7004.0` for the two `0.6.11` hashes, and Desktop `26.814.5167.0` for `0.6.16`; each complete helper hash pair, not a Desktop version by itself, remains the compatibility boundary.

Repeated static captures can appear as alternating complete/black composites in the conversation renderer. In the validated run, every underlying static image data URL had the same length and SHA-256, so that presentation artifact was not a corrupted helper frame.

### `@oai/sky 0.6.32` helper `BAD605EF` / Desktop 26.908.4834.0 validation

Desktop `26.908.4834.0` ships `@oai/sky 0.6.32` with a new `1,549,616`-byte helper, complete SHA-256 `BAD605EF7A800D2E2EBE2D9205DB6F9AB73EF193524392F5CAA1FA2E1A0DAE2C`. On Windows 10 build `19045`, this build reproduces the same screenshot failure signature (`SetIsBorderRequired failed: 不支持此接口 (0x80004002)`). The prior `0.6.26` profile was not reused by version number alone: the required `SkyVersion` match fails (`0.6.32` vs `0.6.26`), and the patcher correctly reported `State: unsupported` for the new hash. The `0.6.32` helper is the same `1,549,616`-byte image size as the validated `935D23E1` (`0.6.26`) helper.

- The same five guarded regions that distinguish the `0.6.26` profile were re-read from the `0.6.32` binary and matched the profile's original bytes byte-for-byte at the same file offsets:
  - `optional-border-interface` at `0x0003D7AC` (`4889c64189d6eb4c`),
  - `frame-arrived-busy-return` at `0x000413D0` (`0f855b310000`),
  - `frame-arrived-once-flag` at `0x000413E1` (`740d`),
  - `mta-worker-wrapper` at `0x00126700` (169 zero bytes),
  - `frame-arrived-vtable` at `0x0012C4B8` (`9b1f044001000000`).
- The wrapper virtual address is `0x140127300` (raw offset `0x00126700` with the `+0xC00` image-base offset). Capstone disassembly resolved the same four IAT slots used by the validated profiles (`CreateThread`, `CloseHandle`, `RoInitialize`, `RoUninitialize`) and the single `call` back into the original `FrameArrived` callback at `0x140041F9B`; the vtable entry confirms the callback address. PE section geometry confirms the wrapper falls into executable `.text` tail padding, so no section-header rewrite is needed.
- The guarded rewrite produces complete candidate SHA-256 `977D265B145232BA30B2916D8DED6D9B30037A084CF8A90EBBEDACEC91FCBEAC`; the patcher's `-ComputeCandidateHash` reproduced it exactly.
- The contributor reported a local install on Windows 10 build `19045` that stored the original at `.codex\backups\computer-use-helper\26.908.4834.0-sky-0.6.32-BAD605EF\codex-computer-use.exe.original`, then verified the complete patched hash. `State: patched` establishes an install/hash result; it does not by itself establish screenshot acceptance.

This profile is an exact input/output hash pair derived from the validated `0.6.26` guarded-code layout. In [PR #57](https://github.com/chen0416ccc-cpu/codex-windows-fast-patch-skill/pull/57), the contributor reported the following Windows 10 build `19045` checks through the official `@oai/sky 0.6.32` runtime driven from short-lived external `node.exe` processes (separate processes per batch, stable non-minimized targets). These are partial, contributor-reported capture results, not results produced by the repository regression harness:

| Test | Contributor-reported result |
| --- | --- |
| Runtime import | `list_windows` through the patched helper returned `19` windows, including Explorer-owned targets. |
| Cold Notepad capture | First `activate_window` + `get_window_state` with screenshot in a fresh process completed in `740 ms`; returned `image/jpeg`, `1072x772`, `27363` bytes, SHA-256 `98bb2ae0...f731e435`. |
| Repeated static capture | `10/10` identical frames in `105-140 ms` each after the cold first frame, all with the same SHA-256 as the cold frame. |
| Input-driven image change | Frames before and after a `type_text` content change produced two distinct SHA-256 values (`356a6cb2...` -> `23265d49...`). This covers an input-driven update, not a continuously animating target. |
| Resource stability | A `15`-capture batch in one process stayed flat at `27` threads / `734` handles / `122 MB` across repeated samples; all `15` frames identical (`1864BA60...` x15). |
| Session cleanup | No `codex-computer-use.exe` helper process remained after the validation sessions ended. |
| Error signature | No `SetIsBorderRequired`, `0x80004002`, or `E_NOINTERFACE` occurred in any capture on this build. |

The contributor reports that frame bytes, image properties, and hashes were checked programmatically and that the operator visually inspected the written `.img` files. The maintainer's Windows 11 regression does not independently reproduce those Windows 10 observations.

`EndToEndValidatedDesktopVersion` remains `null`: the report does not yet include the continuously animating native-window capture required by `SKILL.md`. To complete that missing check on Windows 10 build `19045`, activate a stable non-minimized, non-browser target such as Task Manager's Performance view, then capture at least three frames about two seconds apart through the same official helper process. Decode and visually inspect each image for the intended target and changing content, and record the runtime/helper identity, complete helper and frame hashes, dimensions, timings, and any capture errors in a sanitized result. Hash changes alone do not replace content inspection. Record the expected accessibility state when requested, and retain the cold/static/resource checks above as separately attributed evidence.

Official external-process capture is a supported substitute for the helper acceptance path; it is not a substitute for all Desktop validation. As documented in the external-executor case in `references/restriction-debug-cases.md`, this route uses a local elicitation responder and does not exercise the real Desktop in-app approval UI or trusted in-Desktop `node_repl`/browser-service path. Report those boundaries explicitly. Completing the missing helper capture check can support a later profile promotion without claiming that these separate Desktop layers were exercised.

The profile has an explicit regression entry:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "$SkillRoot\scripts\test-computer-use-helper-win10-patch.ps1" -SkyVersion '0.6.32-BAD605EF'
```

The regression validates the exact original and candidate hashes, unknown-hash rejection, and the platform guard using a temporary helper copy. On Windows 11 it must reject installation and leave that copy unchanged; it does not perform or claim Windows 10 capture acceptance. It also asserts that the pending end-to-end validation field remains empty.

### `@oai/sky 0.7.1` / Desktop 26.917 validation

Desktop `26.917.6896.0` re-signs the `0.7.1` helper without changing its code. The new profile is selected by the complete `SkyVersion` and hash pair:

- Original SHA-256: `B49B868226C9EB6AB0C1A00903F7B3C7188F5ECC8C59A23488F83DC6DDF1EBC4`.
- Patched SHA-256: `53B9DC200AFA8A1227A93F43BB5BB52EA69734BCE831339A33531762FF0AD785`.
- Compared with the existing `D09A2F3F` profile, all ten section headers and every raw section body are byte-identical; only two checksum bytes and 4,226 certificate-overlay bytes differ. All five guarded regions match before applying the existing 132-byte MTA wrapper; the result changes 134 bytes and preserves file size.
- Windows 10 build 19045 reproduced `SetIsBorderRequired / 0x80004002` through the official `@oai/sky` runtime before repair. After repair, a cold Explorer screenshot returned `1125x719` pixels with matching accessibility text. A later independent call refreshed Explorer with `F5` and captured it successfully.
- Twenty unchanged Explorer captures succeeded in 31-403 ms and produced one identical image hash. An indexed click selected Task Manager's Performance tab; four spaced captures returned four different `666x593` frames whose CPU charts were visually inspected.
- The main helper changed from 53 threads / 823 handles to 54 / 831 after the capture batch; its cursor child remained at 1 / 182. This bounded sample does not establish long-duration resource stability.
- The isolated profile harness passed installation, idempotent installation, rollback, idempotent rollback, output/backup hash checks and rejection of an unknown input hash. Run it with `-SkyVersion 0.7.1-B49B8682`.

### `@oai/sky 0.7.1` helper `D09A2F3F` / Desktop 26.915.4065.0

Windows 10 build `19045` reproduces `SetIsBorderRequired failed` and `0x80004002` with the complete original SHA-256 `D09A2F3F4C144BE9C180509F5CD67D60F4B0B6FBB62E0F5A1EE131F4B653C512`. The guarded patch produces `F406A337F4EA6D794DB2E804DFBE880CE06BF8FBAEC565212411474D02E9545D`.

This is a new code layout. The five raw offsets are `0x3D82D`, `0x41451`, `0x41462`, `0x126778`, and `0x12C4C8`. The 132-byte MTA wrapper fits the available executable padding without overwriting the PE runtime trailer. The callback vtable points at the new wrapper. Earlier 169-byte wrappers must not be copied to this build.

Acceptance on Desktop `26.915.4065.0` used the official sky runtime and the exact helper above. Twenty Explorer captures succeeded, with 517 ms for the cold frame and 32-52 ms for subsequent frames. The resource samples stayed stable after initialization. A separate six-frame Task Manager Performance batch returned six distinct complete images; the live runtime then returned four further Performance frames over six seconds, with visible CPU graph changes. Each of those four decoded images was inspected together with the captured accessibility state. No `SetIsBorderRequired` or `0x80004002` error occurred. The helper embedded in the signed MSIX and the extracted runtime have the same complete patched hash.

The regression exercises original detection, candidate hash, install, idempotence, rollback, and unknown-hash rejection using an isolated copy. This native helper acceptance does not assert that a browser tab or the separate Swift control service was exercised.

After reproducing the Windows 10 `SetIsBorderRequired / 0x80004002` failure, pass `-PatchWindows10ScreenshotHelper` to the full MSIX patcher or wrapper to patch the staged helper before packaging. Without that explicit switch, the staged helper is left unchanged, including unknown hashes. An explicit request retains the full input/output hash guards and rejects unknown helpers. Targeted Model Experience, marketplace, and CUA-surface repairs reject this separate binary operation.

### `@oai/sky 0.7.1` helpers `9493AF2C` / Desktop 26.917.9434.0 and `2AA2A7A9` / Desktop 26.917.8451.0

Desktop `26.917.9434.0` and `26.917.8451.0` re-sign the `D09A2F3F` code again. Each new profile is selected by the complete `SkyVersion` and hash pair:

| Desktop | Original SHA-256 | Patched SHA-256 |
| --- | --- | --- |
| `26.917.9434.0` | `9493AF2CEBD3C11E2E38CE692F6CCD8E00F4320BDBBCF14F242D036A9736635F` | `AA7DA8D22911398790EED442A22F7D747339FF89E2DD4DB49931A611E6EEDB79` |
| `26.917.8451.0` | `2AA2A7A93F5CF48399987CA0959DE5588293E6C7F04B68860812FA3D5412598C` | `D958F97F3B0D694A8472E17DE64113831A72E8F6B7D031D405A45F39949B3999` |

- Both helpers are `1,550,128` bytes, like `D09A2F3F` and `B49B8682`. Compared with `D09A2F3F`, all ten section headers and every raw section body are byte-identical; only the two PE CheckSum bytes and 4,232 (`9493AF2C`) or 5,371 (`2AA2A7A9`) certificate-overlay bytes differ. The same comparison reproduces the 4,226 overlay bytes recorded for `B49B8682`.
- All five guarded regions match the `D09A2F3F` original bytes at the same offsets, and the existing 132-byte MTA wrapper applies unchanged. The rewrite changes 134 bytes, all inside those regions, and preserves file size. Applying the regions to each original reproduces the recorded patched hash, and the result is byte-identical to the patched helper from a separate full-package build.
- On Windows 10 build `19045`, the isolated profile harness passed for both labels (`-SkyVersion 0.7.1-9493AF2C` and `-SkyVersion 0.7.1-2AA2A7A9`): original detection, candidate hash, installation, idempotent installation, rollback, idempotent rollback, backup hash and rejection of an unknown input hash. It also asserts that the pending end-to-end validation field remains empty.
- The patched `AA7DA8D2` helper, driven directly over its stdio protocol from one external process, returned a screenshot for 25 of 25 `get_window_state` calls against a Visual Studio Code window, with a 0.4-second pause between calls. Screenshot payload lengths varied (14 distinct values), and no `SetIsBorderRequired`, `0x80004002` or other stderr output occurred. The same driver on the original `9493AF2C` helper failed all 10 calls, each with `SetIsBorderRequired` / `0x80004002`.

An independent local interactive smoke test was run on Windows 10 Pro 22H2 build `19045.6466` against the installed `@oai/sky 0.7.1` helper with original hash `9493AF2C` and patched hash `AA7DA8D2`:

- Before repair, a screenshot-inclusive state request reproduced `SetIsBorderRequired failed: No such interface supported (0x80004002)`.
- After repair, a fresh `@oai/sky` session captured a real Notepad window successfully, returning one screenshot (`1068x595`) together with its accessibility tree.
- `type_text` inserted `Codex CUA local test`; a subsequent state request returned the updated accessibility value and a rendered screenshot.
- A screenshot-backed coordinate click opened Notepad's `Format` menu, and `Escape` closed it successfully.
- No helper process remained after the test session.

This smoke test demonstrates screenshot capture, text input, and coordinate mouse input on this host. It does not promote `EndToEndValidatedDesktopVersion`: it did not include a continuously animating native target, a long-duration resource soak, or the separate `2AA2A7A9` helper.

`EndToEndValidatedDesktopVersion` remains `null` for both profiles. The soak frames were not decoded and visually inspected, and a code editor is not the continuously animating native target that `SKILL.md` requires. No capture ran against the `2AA2A7A9` helper. In that session `list_windows` returned neither a console window nor the running Task Manager, so no animated native target was captured.

When driving the helper outside Desktop, point `CODEX_HOME` at a disposable directory. Run against a real Codex home, the helper rewrote the `notify` hook in `config.toml` to its own executable path and re-serialized the whole file, so a test copy silently replaced the hook that Desktop had configured. Pointed at an empty directory, it created `config.toml`, the goals, logs, memories, queue and state SQLite databases, `installation_id` and `skills` there.

### `@oai/sky 0.7.4` and `0.7.5` callback timeout

These builds already check whether the border property is available. On Windows 10, screenshot requests timed out in the synchronous `FrameArrived` copy path after enumeration and activation succeeded.

| Sky profile | Original SHA-256 | Patched SHA-256 |
| --- | --- | --- |
| `0.7.4-219BFB75` | `219BFB756D96BCE3EA6C0FFBEFB690C7FE3682E12117D330F46BC21BD1E2C576` | `FFA903091DA4FA9A8ABC13C632ECBA6529D9908ABA6D3F28A4E369E61F8DA814` |
| `0.7.4-8010E5ED` | `8010E5ED48DFD9C06B73B564E020ED1CCE5914071A46725C8702360E4C71DD9C` | `057170CDC8F87B005B66BF90AC9E14BB9CA644FAC7621110B1147138DB7C0D19` |
| `0.7.5-ABDD75DF` | `ABDD75DF576B3CBCC7ED170DE1B4F27A65C81E25768A9B0B46D682FB586FB483` | `13C46D415AC4E69AA0E27F0B9DE3A18057ED16FFBC791E4D3B1DF65935DFFA65` |
| `0.7.5-25D792D0` | `25D792D0661D0E10D04D2CA3AABAE491FAE69F045CF27CF3AB9E906D7AD82910` | `28A3B973239DA2BAAAB220BC083FBBFFE960E5EC8BECF4B49F7B3E3DF625CA48` |

The originals have identical ten section headers and raw section bodies. Differences are confined to signing metadata, timestamps and checksums. Each profile independently guards its entire input and output hashes.

The patch redirects the callback to an MTA worker and changes the busy/once branches. A 512-byte RX `.cuw10` section maps certificate-overlay bytes at raw `0x176e00`, RVA `0x17e000`. The invalidated certificate directory is cleared; the outer MSIX must be signed after repacking.

The callback and worker have separate prologs and epilogs. Static `RUNTIME_FUNCTION` entries cover `[0x17e000,0x17e072)` and `[0x17e080,0x17e0b2)`, referencing `UNWIND_INFO` at `0x17e0c0` and `0x17e0c8`. The exception directory and `.pdata` virtual size include both sorted entries. Thirteen guarded regions cover code and PE metadata.

The previous wrapper omitted x64 unwind metadata. Its hashes are intentionally unsupported by this revision. For migration, restore the exact original from a verified backup with the previous patcher, then apply this revision; never relabel the old output as current or bypass the hash guard. A package rebuild can instead start from the verified official package.

The original three isolated profile harnesses passed candidate hashes, installation, idempotence, rollback, backup preservation and unknown-input rejection. `test-computer-use-helper-win10-unwind.py` additionally maps each candidate without resolving imports or running its entry point. Windows `RtlLookupFunctionEntry` and `RtlVirtualUnwind` restore RIP, RSP and RBX at 47 instruction boundaries. Real callback success, CreateThread failure, busy and worker executions supply ten live caller frames, checking stack alignment and stack arguments. API/COM stubs exist only in the private test mapping; input files are unchanged. This checks native stack walking, not language-level exception dispatch or a long-duration resource soak.

The revised `0.7.5-ABDD75DF` helper was installed in Desktop package `26.928.1915.3`. The packaged and user-runtime helpers match the complete patched hash. Fresh Desktop CUA calls returned two visually inspected `1104x719` Explorer screenshots in independent calls and accepted F5 input. A coordinate click opened Task Manager's Performance tab; three independent, visually inspected `666x593` frames showed changing CPU charts and advancing uptime. Native unwind validation also passed against the actual user-runtime helper. The two `0.7.4` profiles remain unset.

Desktop `26.928.2636.0` ships the `0.7.5` helper `25D792D0`. The preserved original independently passes complete candidate-hash and native unwind checks using the same thirteen guarded regions as `ABDD75DF`. PR #83 reports Windows 10 captures and input on `26.928.2636.1`; that is contributor-reported acceptance, not an independent maintainer run. Both installed-validation fields remain null until independently confirmed. Run `test-computer-use-helper-win10-patch.ps1 -SkyVersion 0.7.5-25D792D0 -HelperPath <exact-original-helper>`; Windows 11 checks do not establish Windows 10 installation, rollback or screenshot acceptance.

A package revision can retain the same runtime extraction directory and leave its old helper cached. Strict local plugin verification alone did not detect this difference. Compare the complete packaged and runtime helper hashes after deployment; if the runtime is the previous patch, use the verified original-backup rollback and reinstall procedure above before acceptance.

### `@oai/sky 0.7.5` helper `6EEAF314` / Desktop 26.930.3930.0

Issue #88 reports `FrameArrived timed out` on Windows 10 after window enumeration succeeds. Comparing preserved official-content helpers confirms that `6EEAF314A15936E549E47532E8DC62A01920BD38D65E7797E1C812E62199A741` and `ABDD75DF` have identical ten section headers and raw section bodies. Both files are 1,551,152 bytes; differences are limited to checksum bytes at `0xD8` and `0xD9` and 4,286 certificate-overlay bytes. The new checksum guard is `9f801800`; the other twelve original guards and all replacement regions are unchanged.

The separate full-hash profile produces `2683A00FAFA247DCD1EDBD0DFF994360D09D2269DC7E8904AB83DE1F34051598`. Run `test-computer-use-helper-win10-patch.ps1 -SkyVersion 0.7.5-6EEAF314 -HelperPath <exact-original-helper>` against a preserved original. On Windows 11 the regression checks the candidate, unknown-input rejection and live platform guard; it does not run the Windows 10 install/rollback branch. The isolated candidate passes native lookup/unwind at 47 instruction boundaries and ten live caller frames without executing the EXE entry point.

`ValidatedDesktopVersion` and `EndToEndValidatedDesktopVersion` remain null. Real Windows 10 screenshot/input and animated-target acceptance, installation/rollback and longer resource testing remain pending. Do not install this Windows 10 patch on a Windows 11 host or treat a different helper hash as supported.

### `@oai/sky 0.7.6` helper `F78948E6` / Desktop 26.1002.6548.0

Issue #93 reports `FrameArrived timed out` on Windows 10 build `19045` while enumeration, accessibility, activation and keyboard input work. Coordinate mouse input then reports `coordinate input geometry is unavailable`; capture must succeed before coordinate geometry and mouse behavior can be validated.

The exact helper was independently extracted from Microsoft's public package distribution for `OpenAI.Codex_26.1002.6548.0_x64__2p2nqsd0c76g0`. Its OpenAI Authenticode signature is valid, its size is 1,551,152 bytes, and its complete original SHA-256 is `F78948E680EB005AEC483269AC19B7139C30685E07A2C18CB2AC5EF651B0F0FD`. Comparing it with the verified `25D792D0` original confirms identical ten PE section headers and every raw section body. Differences are limited to three COFF timestamp bytes, two checksum bytes and 5,587 certificate-overlay bytes; the capture code, imports and frame vtable are unchanged.

The independent thirteen-region profile keeps the MTA worker, busy/once changes and native unwind records described above. Its checksum guard is `41561800`, and the certificate-overlay guard uses this exact sample's bytes. The complete candidate SHA-256 is `202FC10AF903D0CB8277EFB6EA36733F78BB5CB698F0C164A4536042629E8291`. Unknown hashes and Windows 11 installation remain rejected.

Run `test-computer-use-helper-win10-patch.ps1 -SkyVersion 0.7.6-F78948E6 -HelperPath <exact-original-helper>`. The Windows PowerShell 5.1 and PowerShell 7 regressions pass candidate-hash verification, unknown-input refusal and the live Windows 11 installation guard without changing the source helper. The isolated candidate also passes `test-computer-use-helper-win10-unwind.py`: 47 instruction boundaries and ten live caller frames across callback success, thread-creation failure, busy and worker cases, without running the EXE entry point.

`ValidatedDesktopVersion` and `EndToEndValidatedDesktopVersion` remain null. This resolves the missing exact-hash profile; real Windows 10 screenshot/input acceptance, installation/rollback and resource testing remain pending. Keep issue #93 open until runtime evidence confirms the reported failures are resolved. Do not count the Windows 11 candidate/unwind checks as Windows 10 capture proof.

### `@oai/sky 0.7.6` helper `58FFF5E2` / issue #94

This exact-hash profile maps original `58FFF5E2359AA09528F48EF37651B9013B204F99E2FD381F0D3D980CF9D2E88D` to candidate `A7EF05E4DABAD5E9ED22709C3A7928A21D40689DB274276206EF25E87456670C`. All thirteen region offsets and replacement bytes match the existing `63C98C4D` profile. Original-byte guards differ only for the PE checksum, certificate directory and certificate bytes replaced by the MTA wrapper; the shared platform, complete-hash, backup and rollback checks are unchanged.

The contributor reports Windows 10 build 19045, Desktop `26.1007.21434` / build 13901 and Sky `0.7.6`: exact candidate reconstruction, isolated install/backup/rollback, unknown-input rejection, repeated Notepad capture and indexed Format-menu interaction, including after a Desktop restart. These are contributor observations, not independent maintainer runtime acceptance. Full Windows reboot, game capture, animated-target inspection and a resource soak remain unverified. The patched helper does not retain the original digital signature. `ValidatedDesktopVersion` and `EndToEndValidatedDesktopVersion` remain null; keep issue #94 open pending adequate runtime evidence.

Run `test-computer-use-helper-win10-patch.ps1 -SkyVersion 0.7.6-58FFF5E2 -HelperPath <exact-original-helper>` for candidate and platform-guard checks, and the guarded lifecycle tests on Windows 10. Without the exact sample, `-SkyVersion 0.7.6-58FFF5E2 -ProfileOnly` validates only catalogue hashes, region structure and correspondence with `63C98C4D`; it does not verify a complete binary hash or execution. The native unwind test accepts the exact patched hash for separate offline validation.

### `@oai/sky 0.7.6` helper `63C98C4D` / issue #93 follow-up

The follow-up reports Windows 10 Home 22H2 build `19045.6466`, a Codex build label of `26.1002.52244` / `13536`, and the same screenshot timeout, including Notepad. Its exact helper also exists in a Windows 11 user-level CUA runtime: original SHA-256 `63C98C4DD5D707DF3240A04DA1FBF7FE47FF0622CF757EE886EEE96434D4E17A`, size 1,550,288 bytes, and a valid OpenAI OpCo, LLC Authenticode signature. That runtime observation does not independently establish the reported Desktop package version.

All ten PE section headers and every raw section body match the independently acquired `F78948E6` original. The COFF timestamp is identical; differences comprise three checksum bytes, two certificate-directory bytes and 9,196 certificate-overlay bytes, including the different overlay lengths. Capture code, imports, frame vtable and existing exception records are unchanged. The checksum guard is `4cba1700`, the certificate directory guard is `006e1700d0390000`, and this profile guards its own first 512 certificate-overlay bytes before replacing them with the MTA wrapper and unwind metadata.

The independent thirteen-region rewrite changes 552 bytes without changing file size and produces complete SHA-256 `5BAE07883BA804D9EB23BFBFFBC99FD83247896F6CFE66109A8F6C4C5EE13B94`. Windows PowerShell 5.1 and PowerShell 7 regressions pass candidate-hash checks, unknown-input rejection and the Windows 11 installation guard. The candidate passes native unwind at 47 instruction boundaries and ten live caller frames without running the EXE entry point. Run `test-computer-use-helper-win10-patch.ps1 -SkyVersion 0.7.6-63C98C4D -HelperPath <exact-original-helper>`.

`ValidatedDesktopVersion` and `EndToEndValidatedDesktopVersion` remain null for this profile. The missing hash support is fixed; Windows 10 screenshot/input acceptance and install/rollback remain pending. The [Windows 11 host validation workflow](win10-validation-on-win11.md) provides a guest/reporter diagnostic with a dedicated native test window, isolated helper copies, before/after capture and optional input. Keep issue #93 open until real Windows 10 evidence resolves its reported failures.

### `@oai/sky 0.7.12` helpers / Desktop 26.1016

Store builds `26.1016.6573.0`, `26.1016.8120.0` and `26.1016.8622.0` contain distinct signed helpers with identical ten PE section bodies and the existing thirteen capture/unwind regions. Each profile guards its own checksum/certificate bytes and complete input/output hashes:

| Profile | Original SHA-256 | Candidate SHA-256 |
| --- | --- | --- |
| `0.7.12-6FCC7C64` | `6FCC7C6482DFD9B8E0CFC07F55B89D526779948B9B3EDA30EB2495573A36CC08` | `7C4DC7060A6081506C1614EA0831523EF1D68201CF34E6BD7DE7FB787D63DFA2` |
| `0.7.12-A8533C3D` | `A8533C3D5F12114ABA5DB329AA2F591BDB66A8DE6C9741F436940158042D53AB` | `40B6ED3F0534EF1BF9D9F79ADF13365ECD75DF5DDE387D8A1F0287ED72338FE8` |
| `0.7.12-AA6EB7E9` | `AA6EB7E98D62888495F002168C3249D694912A81A029F32A1473F07E52B51679` | `02469CD31ABF82544A9EF21139C8302266CA4CAEF13D864D49C81C637D0AE326` |

Run `test-computer-use-helper-win10-patch.ps1 -SkyVersion <profile> -HelperPath <preserved-original>` for candidate, guarded install, idempotence, rollback, backup preservation and unknown-input checks. The Windows 11 install guard remains in force. `ValidatedDesktopVersion` and `EndToEndValidatedDesktopVersion` remain null: contributor-reported current-Desktop capture/input samples are separate from independent full Windows 10 acceptance and a resource soak.

### `@oai/sky 0.7.13` and `0.7.17` / Desktop 26.1029

The `0.7.13` helper retains the older callback layout; `0.7.17` moves the wrapper section, exception table and imported thread/COM calls. All these profiles pin all thirteen guarded regions and complete hashes. The native unwind test derives the import slots from the pinned wrapper instructions and retains the earlier `0.7.12` profiles.

| Profile | Original SHA-256 | Candidate SHA-256 |
| --- | --- | --- |
| `0.7.13-8A64A6A0` | `8A64A6A0FDEA2540F6D74D42EA826E928AD8F5C8891EEBE1CCCBBC8F6A70C2AE` | `8DCC49CB8CE2D341112681F7B96D09BF129F711A74C3C7AAD747D3403032CED0` |
| `0.7.17-FC0447EF` | `FC0447EFB1AA5A0C527AE88C2ADA9FF7DDC398501BF451275218F1F866424BA8` | `C1B08268538E704ACFB4AFE6A8FE91D26B8D7DC9E0FD8D30E92A792964F6A151` |
| `0.7.17-1F0DDEE3` | `1F0DDEE3E5955469D35A75A0E28CC491CCC5F46191F116547E671CA93F97331C` | `7EA9A40431C84E40A4AF51230C1C50588D9CE90019EB651D5A61563E7A10B59A` |

`1F0DDEE3` ships in Desktop `26.1029.9216.0`. All nine PE sections are byte-identical to `FC0447EF`; only the COFF timestamp, PE checksum and Authenticode signature differ. Its profile reuses the same thirteen regions with that build's checksum and signature bytes as originals, and the patched output differs from `C1B08268` only in the timestamp before the unused signature tail.

Isolated Windows 10 install, repeat install, rollback, repeat rollback, exact backup and unknown-input checks passed for both profiles. Their candidates each passed 47 unwind instruction boundaries and ten real caller frames without executing the helper entry point.

On installed Desktop `26.1029.7803.3`, the packaged and extracted `0.7.17` helpers matched the candidate hash. The actual Desktop CUA channel returned inspected native settings screenshots with six archived chats and no load error. A coordinate click and reversible Chinese search input changed the list from six rows to zero and back to six. Ten static captures completed in 46-140 ms; eight current-chat frames completed in 47-360 ms and included two distinct images with advancing elapsed time. Over the finite 15-minute resource sample, helper private memory rose 1.54 MiB, handles fell by seven and threads fell by one. Element-index actions occasionally lost their cached state; a fresh Raise/screenshot plus observed coordinates recovered the intended navigation.

These are finite screenshot/input observations, not a continuously animated native-target soak or full exception-dispatch validation. Both installed-validation fields remain null. Keep the complete-hash and Windows 10 installation guards, and record stronger acceptance separately when it is actually measured. Private chat screenshots and accessibility text remain local.

### `@oai/sky 0.7.17` helper `87ECB164` / Desktop 26.1103.3517.0

Windows 10 Pro build `19045` reproduced `FrameArrived timed out` and `window capture timed out` against Notepad while application enumeration, accessibility and keyboard shortcuts worked. A subsequent editor click failed with `coordinate input geometry is unavailable`.

The installed package and extracted per-user helper have the same complete original SHA-256, `87ECB16498B8948590A134820FE9C9B3B6138197486BC82531BE29C5D3D5601A`. The 1,548,592-byte original has a valid OpenAI Authenticode signature. Eleven of the `1F0DDEE3` profile's thirteen guarded regions match exactly; the checksum and the first 512 certificate-overlay bytes differ. This is a new independently pinned profile, not evidence that every PE section matches the older build. Its complete candidate SHA-256 is `225ABFB088EEFBBC3D8002CB85A60447479E4E40396250AFE10E648D9F4EC41A`.

Disassembly confirms the original callback at RVA `0x4247a`, its closure flags and the busy/once branches. The candidate's four indirect wrapper calls resolve through the original import table to `CreateThread`, `CloseHandle`, `RoInitialize` and `RoUninitialize`. The existing wrapper, section and unwind metadata apply without changing their replacement bytes; only this sample's original metadata guards and complete hashes are new.

Run `test-computer-use-helper-win10-patch.ps1 -SkyVersion 0.7.17-87ECB164 -HelperPath <preserved-original>`. On Windows 10, the isolated regression passed candidate hashing, install, repeat install, rollback, repeat rollback, exact backup preservation and unknown-input refusal. The isolated candidate also passed native lookup/unwind at 47 instruction boundaries and ten live caller frames. All PowerShell scripts parsed successfully.

After installing the per-user helper and resetting the Desktop JavaScript kernel, independent `@oai/sky` calls returned eight visually inspected Notepad states. They showed the blank editor, Chinese/English input, full selection, and the Format menu. Screenshot-backed coordinate input and accessibility-index menu input both succeeded. Seven timed captures took 61–167 ms. A later input was refused with `window bounds changed`; interaction stopped without retry, so saving and reopening were not accepted by this run. The target and test text remained local.

`ValidatedDesktopVersion` and `EndToEndValidatedDesktopVersion` remain null. This finite test establishes the reported screenshot and coordinate-input recovery on this host; it does not establish a continuously animated native-target or long-duration resource soak.

### `@oai/sky 0.7.21` helper `A1EB13F3` / Desktop 26.1111.2228

This exact Windows 10 profile maps original SHA-256 `A1EB13F38DC0214AE56D5C8B676B3740054A0818AB2BB68801B7AEDC85909DED` to `210502D9B2FD64F66613DDDD79BFA6942EB3CBC5472C10387AB72B9279406ADF`. It fixes the reproduced `FrameArrived timed out` / `window capture timed out` after successful window enumeration. The helper is 1,549,104 bytes; the thirteen guarded regions change 552 bytes without changing its size. The existing Windows 10, complete-hash, backup and rollback guards apply.

The callback moved to RVA `0x42544`, with busy/once branches at file offsets `0x41979` / `0x4198a` and its vtable slot at `0x12bb48`. The MTA wrapper stays at RVA `0x17c000`, but its raw section starts at `0x176600`. The wrapper's original-callback call displacement, exception-directory size (`0x8490`) and appended runtime-function offset (`0x156a78`) are adapted independently; this is not a metadata-only variant of `0.7.17`. The four wrapper imports still resolve to `CreateThread`, `CloseHandle`, `RoInitialize` and `RoUninitialize`.

Run `test-computer-use-helper-win10-patch.ps1 -SkyVersion 0.7.21-A1EB13F3 -HelperPath <exact-original-helper>` and `test-computer-use-helper-win10-unwind.py <exact-patched-helper>`. Isolated install, repeat install, rollback, repeat rollback, backup preservation and unknown-input refusal passed in Windows PowerShell 5.1 and PowerShell 7 with `Import-Module Appx -UseWindowsPowerShell`. The candidate passed 47 native unwind instruction boundaries and ten live caller frames.

Desktop `26.1111.2228.1` on Windows 10 `19045` returned a visually inspected foreground Clash Verge capture in 209 ms after installing the local helper and resetting Node REPL. Later independent calls opened the subscription page with indexed input and restored the proxy page with screenshot coordinates; ten repeated captures took 48-56 ms. Keep the target foreground: an occluded sample contained the covering window and is excluded from acceptance. Full Desktop restart, a second session reset, sustained animation and resource-soak acceptance remain unverified; both validation-version fields stay null.

### `@oai/sky 0.8.0` / Desktop 26.1123.12889

The opt-in HWND overlay accepts complete original SHA-256 `D8CC8D34C32FD9D84014ECE633A2F181F3118FD9B687CA9CA5791BA24085A27F` and produces `9192AA5FE33ED1A7CFAE98DD2E27746E413217D7B91116022A30A727C5B6211C`. The nine raw PE sections match the preceding 0.7.26 helper. The four guarded regions change 17 bytes for the HWND cache key, window-local crop origin, CreateForWindow call and error label. Callback and unwind code remain unchanged.

Run `test-win10-window-capture-patch.ps1 -HelperPath <exact-original-helper>`. Candidate hashing, WhatIf, isolated installation, repeated ordinary repair, rollback and unknown-input rejection pass under Windows PowerShell 5.1 and PowerShell 7. Package/runtime hashes and real window enumeration were checked after Desktop restart. New-version screenshot/input, occlusion and resource-soak acceptance were not repeated; `ValidatedDesktopVersion` remains null. The 0.7.21 interactive evidence does not establish those results for 0.8.0.

Desktop `26.1123.13983.0` ships another re-signed Sky 0.8.0 helper: `978003CC9EAB90CF23D90E646152406CBF681B09CC78E16164F9E97D5D1FB00A` -> `A6DE607E79BFCEA329FEDAC1E010B0B41646D969DE6187935E76C47878F05696`. All nine raw PE sections match the D8CC8D34 variant; the same four guarded regions change 17 bytes and preserve callback/unwind code. Lifecycle tests pass under PS5.1 and PS7. Native screenshot/input acceptance remains separate, with `ValidatedDesktopVersion` unset.

### `@oai/sky 0.8.1` / Desktop 26.1201.5006

The opt-in HWND overlay accepts complete original SHA-256 `430D2BDE630C996ED897166377A0C39C10EDF8A8FA0587FEE1A674B28AA3CB6F` and produces `2A3FDED00D316901F69AB71C10A2D3655596328DDC0A60CC57E7D1CA3919099F`. Shipped Windows 10 `ApiInformation` / `SetIsBorderRequired` guarding and `CoIncrementMTAUsage` callback handling remain intact, so only the four guarded HWND capture regions (`0x3ECA6`, `0x3ECDC`, `0x3F15F`, `0x140000`, 17 bytes across 70 guarded bytes) are patched while preserving callback and unwind metadata. Lifecycle tests pass under Windows PowerShell 5.1. Native screenshot/input, occlusion, and soak acceptance remain separate, with `ValidatedDesktopVersion` unset.
