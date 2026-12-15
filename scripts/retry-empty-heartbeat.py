"""Optional Codex Stop hook for scheduled heartbeats that returned no output."""
import json
from pathlib import Path
import re
import sys
import tomllib

RETRY = (
    "This scheduled heartbeat produced no output or tool action. Check the latest "
    "automation_run against the current task and its stop conditions once. Do not "
    "repeat completed work. Finish with the required heartbeat decision."
)
WARNING = "The scheduled heartbeat still has no output after one retry. Check the run before relying on it."
ENVELOPE = re.compile(
    r"<heartbeat>\s*<automation_id>([A-Za-z0-9_-]+)</automation_id>\s*"
    r"<current_time_iso>[^<]+</current_time_iso>\s*"
    r"<instructions>\r?\n(.*?)\r?\n  </instructions>\s*</heartbeat>\s*", re.S,
)


def turn_rows(path, turn_id):
    # Read a bounded tail. A missing boundary means we cannot rule out earlier work.
    with path.open("rb") as stream:
        size = stream.seek(0, 2)
        stream.seek(max(0, size - 256 * 1024))
        data = stream.read(256 * 1024)
    if not data.endswith(b"\n") or path.stat().st_size != size:
        return
    if size > len(data):
        data = data.partition(b"\n")[2]
    for line in reversed(data.splitlines()):
        row = json.loads(line)
        payload = row["payload"]
        if row["type"] == "event_msg" and payload["type"] == "task_started":
            if payload["turn_id"] == turn_id:
                yield row
            return
        yield row


def empty_heartbeat(path, session, turn, retrying):
    envelope = None
    feedback = False
    for row in turn_rows(path, turn):
        p = row["payload"]
        kind = p.get("type")
        if row["type"] == "world_state":
            continue
        if row["type"] == "turn_context" and p["turn_id"] == turn:
            continue
        if row["type"] == "response_item":
            if (kind == "function_call_output" and p.get("namespace") == "agent"
                    and p.get("name") == "automation_run" and envelope
                    and p.get("output") == envelope[0]):
                continue
            if kind in ("additional_tools", "message") and p.get("role") == "developer":
                continue
            if kind == "message" and p.get("role") == "user" and len(p["content"]) == 1:
                text = p["content"][0].get("text", "")
                if text.startswith("<environment_context>") and text.rstrip().endswith("</environment_context>"):
                    continue
                if retrying and text.startswith("<hook_prompt ") and text.endswith(RETRY + "</hook_prompt>"):
                    continue
            return
        if row["type"] != "event_msg":
            return
        if kind in ("thread_settings_applied", "token_count"):
            continue
        if kind == "task_started":
            source = p["turn_attribution"]
            if (source["turn_trigger"] == "automation_heartbeat_scheduled"
                    and source["turn_id"] == turn and not source.get("parent_turn_id")
                    and feedback == retrying):
                return envelope
            return
        if kind != "item_completed":
            return
        item = p["item"]
        if (retrying and item["type"] == "HookPrompt"
                and [f["text"] for f in item["fragments"]] == [RETRY]):
            feedback = True
            continue
        if (envelope is not None or item["type"] != "FunctionCallOutput"
                or item.get("namespace") != "agent" or item.get("name") != "automation_run"
                or p["turn_id"] != turn or p["thread_id"] != session):
            return
        envelope = ENVELOPE.fullmatch(item["output"])
        if not envelope:
            return


def check(event):
    if event["hook_event_name"] != "Stop" or event["last_assistant_message"] is not None:
        return
    session, turn = event["session_id"], event["turn_id"]
    retrying = event["stop_hook_active"]
    path = Path(event["transcript_path"])
    if (not isinstance(retrying, bool) or not session or not turn
            or not path.is_absolute() or not path.name.endswith(f"-{session}.jsonl")):
        return
    sessions = path.parents[3]
    if sessions.name != "sessions":
        return
    match = empty_heartbeat(path, session, turn, retrying)
    if not match:
        return
    task_id, prompt = match.groups()
    task = sessions.parent / "automations" / task_id / "automation.toml"
    live = tomllib.loads(task.read_text(encoding="utf-8-sig"))
    if (live["id"] != task_id or live["kind"] != "heartbeat" or live["status"] != "ACTIVE"
            or live["target_thread_id"] != session or live["prompt"] != prompt.replace("\r\n", "\n")):
        return
    if retrying:
        return {"systemMessage": WARNING}
    return {"decision": "block", "reason": RETRY}


if __name__ == "__main__":
    try:
        result = check(json.load(sys.stdin.buffer))
    except (OSError, ValueError, LookupError, TypeError, AttributeError, RecursionError):
        # Incomplete, rotated, or unfamiliar records must never authorize a retry.
        result = None
    if result:
        print(json.dumps(result))
