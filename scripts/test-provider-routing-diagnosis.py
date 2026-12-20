"""Synthetic fixtures for diagnose-provider-routing.py. No user data."""
import argparse
import contextlib
import hashlib
import json
import os
from pathlib import Path
import sqlite3
import subprocess
import sys
import tempfile
import uuid


def main():
    args = argparse.ArgumentParser()
    args.add_argument("scratch", type=Path)
    root = Path(tempfile.mkdtemp(prefix="diagnosis-", dir=args.parse_args().scratch))
    tid, other = str(uuid.uuid4()), str(uuid.uuid4())
    state = root / "state #1"
    state.mkdir()
    secret = "PRIVATE_TEST_VALUE"

    def fixture(file, definition, *rows):
        with contextlib.closing(sqlite3.connect(file)) as db:
            db.executescript(definition)
            for sql, values in rows:
                db.execute(sql, values)
            db.commit()

    def check():
        def digests():
            return {f: hashlib.sha256(f.read_bytes()).digest() for f in root.rglob("*") if f.is_file()}
        before = digests()
        cmd = [sys.executable, "-I", str(Path(__file__).with_name("diagnose-provider-routing.py")),
               "--thread-id", tid, "--codex-home", str(root), "--include-http"]
        env = dict(os.environ)
        env.pop("CODEX_SQLITE_HOME", None)
        result = subprocess.run(cmd, capture_output=True, encoding="utf-8", env=env, check=True)
        assert secret not in result.stdout + result.stderr and other not in result.stdout
        assert before == digests()
        obj = json.loads(result.stdout)
        assert obj["live_status"] == "unknown"
        return obj

    assert check()["estimated_target"] is None
    (root / "config.toml").write_text(
        f"model_provider='a'\nmodel='m'\nsqlite_home='{state.as_posix()}'\n"
        "[model_providers.b]\nname='same'\nbase_url='https://b.example/v1'\n[model_providers.a]\nname='same'\n"
        f"base_url='https://example.invalid/{secret}'\n", encoding="utf-8")
    fixture(state / "state_5.sqlite", "CREATE TABLE threads(id,model_provider,model,archived,title);",
            ("INSERT INTO threads VALUES(?,?,?,?,?)", (tid, "a", "m", 0, secret)))
    policy = root / "cwfp-provider-routing-v1.sqlite"
    fixture(policy, "CREATE TABLE policy(singleton,follow,allow_pins);INSERT INTO policy VALUES(1,1,1);"
            "CREATE TABLE routes(id,original,mode,provider);",
            ("INSERT INTO routes VALUES(?,?,?,?)", (tid, "c", "fixed", "b")))
    fixture(state / "thread_history_1.sqlite",
            "CREATE TABLE thread_turns(thread_id,turn_id,status,rollout_ordinal,started_at,completed_at,error_json);",
            ("INSERT INTO thread_turns VALUES(?,?,?,?,?,?,?)", (tid, "last", "failed", 2, 1, 2, secret + "modelNotFound")),
            ("INSERT INTO thread_turns VALUES(?,?,?,?,?,?,?)", (tid, "old", "completed", 1, 0, 1, None)))
    fixture(state / "queue_1.sqlite", "CREATE TABLE queued_items(thread_id,payload_json);",
            ("INSERT INTO queued_items VALUES(?,?)", (other, secret)))
    fixture(state / "logs_2.sqlite", "CREATE TABLE logs(id,ts,thread_id,feedback_log_body);",
            ("INSERT INTO logs VALUES(1,2,?,?)", (tid, "unexpected status 404 " + secret)),
            ("INSERT INTO logs VALUES(2,3,?,?)", (other, "HTTP 401 " + secret)))
    d = check()
    assert d["separate_sqlite_home"] and d["estimated_target"] == "b" and d["binding_differs"]
    assert d["index"]["provider"] == "a" and d["queued"] == 0 and not d["warnings"]
    assert d["last_turn"]["error_category"] == "modelNotFound"
    assert [e["http_hint"] for e in d["recent_http_hints"]] == [404]
    # Preserve the failed projection, but warn about newer activity. A request
    # to the wrong host followed by a 200 must not be mistaken for a fresh 404.
    fixture(state / "state_5.sqlite", "ALTER TABLE threads ADD COLUMN updated_at; UPDATE threads SET updated_at=6;")
    fixture(state / "logs_2.sqlite", "ALTER TABLE logs ADD COLUMN target;",
            ("INSERT INTO logs VALUES(3,4,?,?,?)",
             (tid, "HTTP 404 https://a.example/v1/responses", "codex_http_client::client")),
            ("INSERT INTO logs VALUES(4,5,?,?,?)",
             (tid, "HTTP 200 https://b.example/v1/responses?key=" + secret, "codex_http_client::client")),
            ("INSERT INTO logs VALUES(5,6,?,?,?)",
             (tid, "HTTP 500 https://a.example/v1/responses", "other")),
            ("INSERT INTO logs VALUES(6,6,?,?,?)",
             (tid, "HTTP 500 https://b.example/v1/models", "codex_http_client::client")))
    d = check()
    assert set(d["warnings"]) == {"index_newer_than_history_check_live_turn", "http_newer_than_history_check_live_turn"}
    assert d["last_turn"]["status"] == "failed"
    assert [(e["http_hint"], e["matches_target_host"]) for e in d["recent_http_hints"]] == [(200, True), (404, False)]
    assert "b.example" not in json.dumps(d) and "a.example" not in json.dumps(d)
    fixture(policy, "UPDATE policy SET allow_pins=0;")
    assert check()["estimated_target"] == "a"
    fixture(policy, "UPDATE policy SET follow=0;")
    assert check()["estimated_target"] == "c"
    fixture(policy, "UPDATE routes SET mode='original';UPDATE policy SET follow=1;")
    assert check()["estimated_target"] == "c"
    fixture(policy, "DROP TABLE routes;")
    assert check()["estimated_target"] is None
    (root / "config.toml").write_text("[", encoding="utf-8")
    assert "config_unavailable" in check()["warnings"]
    print("PASS read-only, split home, pending, privacy, same name, history, queue, HTTP, stale projection, host match, paused pin and unknown schema")


if __name__ == "__main__":
    main()
