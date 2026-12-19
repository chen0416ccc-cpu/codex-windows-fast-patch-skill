# Retrying an empty scheduled heartbeat

Codex CLI 0.177.4 can log `OutputTextDelta without active item` and finish
a turn with no assistant output when a stream sends text followed by
`response.completed` without a message item. A valid `output_item.done`
can still deliver the answer despite that log. Check the rollout for missing
work before enabling a workaround. A busy thread or a missing scheduler
trigger needs a different diagnosis.

On Windows with Python 3.11+ and PowerShell, the optional
[Stop hook](../scripts/retry-empty-heartbeat.py) asks Codex to continue
once in the same turn. It requires a scheduled heartbeat with no model
items or tool activity, an unchanged active local automation and the same
target thread. It skips manual runs, other turns and ambiguous records.
It reads at most the last 256 KiB of the rollout and the matching
`automation.toml`. It does not send the task text as hook feedback.

Run `python -I scripts/test-retry-empty-heartbeat.py` before setup. For
a requested repair, back up the user's `config.toml` and review existing
Stop hooks. Keep one entry for this command. Replace both sample paths
with the actual absolute paths to Python and the installed script.

```toml
[[hooks.Stop]]
[[hooks.Stop.hooks]]
type = "command"
command = "& '<absolute-python-path>' -I '<absolute-path-to-retry-empty-heartbeat.py>'"
timeout = 5
```

Follow the [Codex hook review process](https://developers.openai.com/codex/hooks/)
for the exact command. Verify that `hooks/list` shows the expected Stop
handler enabled and trusted for the target environment. Loaded threads
can keep their previous hooks until a configuration reload or a fresh
app server resumes the thread. After an update,
check the script and registration again. To roll back, remove only this
handler and its corresponding hook state, preserving other entries.

Codex runs Stop handlers at the end of ordinary turns too. This one
returns immediately on a final message, including a quiet heartbeat.
A retry can use another model request. If that also returns nothing,
the hook gives a warning and requests no further continuation. The outer
turn can still say `completed`. Verify the actual message or action in
the rollout. A replay does not establish live provider reliability.
