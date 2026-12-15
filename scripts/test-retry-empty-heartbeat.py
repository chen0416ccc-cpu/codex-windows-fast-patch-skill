"""Exercise the Stop hook with a synthetic local Desktop rollout and automation."""
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

SCRIPT = Path(__file__).with_name("retry-empty-heartbeat.py")
THREAD = "11111111-1111-7111-8111-111111111111"
TURN = "22222222-2222-7222-8222-222222222222"
SCHEDULED = "automation_heartbeat_scheduled"


def event(kind, **fields):
    return {"type": "event_msg", "payload": {"type": kind, **fields}}


class RetryTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        root = Path(temp.name)
        self.path = root / "sessions/2026/01/02" / f"rollout-test-{THREAD}.jsonl"
        self.path.parent.mkdir(parents=True)
        self.task = root / "automations/probe/automation.toml"
        self.task.parent.mkdir(parents=True)
        self.task.write_text(
            f'id = "probe"\nstatus = "ACTIVE"\nkind = "heartbeat"\n'
            f'target_thread_id = "{THREAD}"\nprompt = "Check A & B"\n', encoding="utf-8"
        )
        self.start = event("task_started", turn_id=TURN, turn_attribution={
            "turn_id": TURN, "turn_trigger": SCHEDULED,
        })
        output = ("<heartbeat>\r\n  <automation_id>probe</automation_id>\r\n"
                  "  <current_time_iso>2026-01-02T12:34:56.789Z</current_time_iso>\r\n"
                  "  <instructions>\r\nCheck A & B\r\n  </instructions>\r\n</heartbeat>\r\n")
        self.item = dict(type="FunctionCallOutput", name="automation_run",
                         namespace="agent", output=output)
        self.rows = [event("task_complete"), self.start,
                     {"type": "turn_context", "payload": {"turn_id": TURN}},
                     event("item_completed", thread_id=THREAD, turn_id=TURN, item=self.item),
                     event("token_count")]
        self.payload = dict(hook_event_name="Stop", session_id=THREAD, turn_id=TURN,
                            transcript_path=str(self.path), last_assistant_message=None,
                            stop_hook_active=False)

    def run_hook(self, *extra, **changes):
        self.path.write_bytes(b"z" * 280000 + b"\n" + b"".join(
            json.dumps(row).encode() + b"\n" for row in self.rows + list(extra)))
        result = subprocess.run(
            [sys.executable, "-I", str(SCRIPT)], input=json.dumps(self.payload | changes),
            capture_output=True, check=True, text=True, timeout=5,
        )
        return json.loads(result.stdout or "{}")

    def test_retry_only_once(self):
        retry = self.run_hook()
        self.assertEqual("block", retry["decision"])
        self.assertNotIn("Check A & B", retry["reason"])
        again = self.run_hook(event("item_completed", item={"type": "HookPrompt",
                              "fragments": [{"text": retry["reason"]}]}), stop_hook_active=True)
        self.assertNotIn("decision", again)
        self.assertIn("systemMessage", again)
        self.assertFalse(self.run_hook(stop_hook_active=True))

    def test_no_repeat_after_progress_or_with_new_input(self):
        for extra in [
            event("item_completed", item={"type": "AgentMessage"}),
            event("item_completed", item={"type": "CommandExecution"}),
            {"type": "response_item", "payload": {"type": "function_call"}},
            {"type": "response_item", "payload": {"type": "custom_tool_call"}},
            event("user_message"), event("turn_aborted"), event("task_complete"),
            event("task_started", turn_id="next"), event("error"),
        ]:
            with self.subTest(extra=extra):
                self.assertFalse(self.run_hook(extra))
        self.assertFalse(self.run_hook(last_assistant_message="<heartbeat>DONT_NOTIFY</heartbeat>"))
        self.assertFalse(self.run_hook(turn_id="older"))
        self.assertFalse(self.run_hook(session_id="other"))
        self.assertFalse(self.run_hook(hook_event_name="SubagentStop"))
        for trigger in ["composer", "automation_heartbeat_run_now", "unknown"]:
            self.start["payload"]["turn_attribution"]["turn_trigger"] = trigger
            self.assertFalse(self.run_hook())

    def test_require_matching_live_task_and_trigger(self):
        raw = self.task.read_text(encoding="utf-8")
        for key in ["ACTIVE", THREAD, "probe", "heartbeat", "Check A"]:
            self.task.write_text(raw.replace(key, "other"), encoding="utf-8")
            self.assertFalse(self.run_hook())
        self.task.write_text(raw, encoding="utf-8")
        self.item["namespace"] = "other"
        self.assertFalse(self.run_hook())
        self.item["namespace"] = "agent"
        self.task.unlink()
        self.assertFalse(self.run_hook())


if __name__ == "__main__":
    unittest.main()
