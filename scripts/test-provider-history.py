"""Windows regression tests with generated history only. Requires Python 3.11+ and zstandard."""
import contextlib
import json
import os
from pathlib import Path
import sqlite3
import subprocess
import sys
import tempfile
import zstandard as zstd

SCRIPT = Path(__file__).with_name("sync-codex-provider-history.ps1").resolve()


def run(home, *args, fail=False):
    proc = subprocess.run(
        ["powershell.exe", "-NoProfile", "-NonInteractive", "-ExecutionPolicy", "Bypass",
         "-File", str(SCRIPT), "-CodexHome", str(home), *args],
        stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=40,
        env={**os.environ, "TEMP": str(home), "TMP": str(home), "USERPROFILE": str(home)},
    )
    output = proc.stdout.decode("utf-8", errors="replace")
    assert bool(proc.returncode) == fail, output
    return output


def db_setup(db, ids):
    db.parent.mkdir(parents=True, exist_ok=True)
    with contextlib.closing(sqlite3.connect(db)) as con:
        con.executescript("""
            CREATE TABLE threads(id TEXT PRIMARY KEY, model_provider TEXT, archived INTEGER,
                                 has_user_event INTEGER, cwd TEXT);
            CREATE TABLE thread_dynamic_tools(thread_id TEXT PRIMARY KEY, name TEXT);
            CREATE TABLE thread_spawn_edges(parent_thread_id TEXT, child_thread_id TEXT,
                                            PRIMARY KEY(parent_thread_id,child_thread_id));
        """)
        for key in ids:
            con.execute("INSERT INTO threads VALUES(?, 'a', ?, 0, '')", (key, int(key == "two")))
        if "two" in ids:
            con.execute("INSERT INTO thread_dynamic_tools VALUES('two','demo')")
            con.execute("INSERT INTO thread_spawn_edges VALUES('one','two')")
        con.commit()


def query(db, sql):
    with contextlib.closing(sqlite3.connect(db)) as con:
        rows = con.execute(sql).fetchall()
        con.commit()
        return rows


def event(owner, key="thread_settings", value="a"):
    payload = {"type": "thread_settings_applied", key: {"model_provider_id": value, "model": "old"}}
    if owner:
        payload["thread_id"] = owner
    return {"type": "event_msg", "payload": payload}


def packed(*events):
    return b"\r\n".join(json.dumps(item, ensure_ascii=False).encode() for item in events)


def exercise(home):
    config = b'model_provider = "b"\n[profiles.other]\nmodel_provider = "secret-profile"\n'
    (home / "config.toml").write_bytes(config)
    cwd = home / "项目文件夹"
    meta = lambda key, provider: {"type": "session_meta", "payload": {
        "id": key, "model_provider": provider, "cwd": str(cwd)}}
    msg = {"type": "event_msg", "payload": {"type": "user_message", "message": "不能替换 model_provider_id=a"}}
    plain = home / "sessions" / "2026" / "rollout-one.jsonl"
    archived = home / "archived_sessions" / "rollout-two.jsonl.zst"
    for path in (plain, archived):
        path.parent.mkdir(parents=True)
    raw = packed(meta("one", "a"), event("one"), msg, event("one"), event(None), event("other"))
    raw2 = packed(meta("two", "b"), event(None, "settings"), msg)
    compress = zstd.ZstdCompressor(write_checksum=True).compress
    chunks = compress(raw2[:19]) + compress(raw2[19:-3]) + compress(raw2[-3:])
    plain.write_bytes(raw)
    archived.write_bytes(chunks)
    stamps = [p.stat().st_mtime_ns for p in (plain, archived)]
    old_db = home / "state_5.sqlite"
    app_db = home / "sqlite" / "state_5.sqlite"
    db_setup(app_db, ["one"])
    db_setup(old_db, ["one", "two"])
    backups = home / "backups_state" / "history-sync-agent"
    dry = run(home, "-DryRun", "-RepairMissingCwdDirs")
    assert "planned rollout first-line updates: 1" in dry and "planned latest settings updates: 2" in dry, dry
    assert not backups.exists() and not cwd.exists()
    assert plain.read_bytes() == raw and archived.read_bytes() == chunks
    assert query(app_db, "SELECT model_provider FROM threads") == [("a",)]
    print("PASS dry run, top-level TOML, plain/archived, owner and multi-frame discovery")

    broken = home / "sessions" / "rollout-bad.jsonl.zst"
    broken.write_bytes(chunks[:-1])
    assert "Sync cancelled before writes" in run(home, fail=True)
    assert not backups.exists() and plain.read_bytes() == raw
    broken.unlink()
    query(old_db, "CREATE TRIGGER denied BEFORE UPDATE ON threads BEGIN SELECT RAISE(ABORT,'simulate write failure'); END")
    assert "simulate write failure" in run(home, fail=True)
    assert plain.read_bytes() == raw and archived.read_bytes() == chunks
    assert query(app_db, "SELECT model_provider FROM threads") == [("a",)]
    query(old_db, "DROP TRIGGER denied")
    # Simulate a failed second file replacement with the actual embedded implementation.
    source = SCRIPT.read_text(encoding="utf-8-sig").split("$script = @'")[1].split("\n'@")[0]
    injected = home / "rollback-test.py"
    injected.write_text(source.split('if __name__ == "__main__":')[0] + """
real_rewrite = rewrite_rollout
count = 0
def rewrite_rollout(change, provider):
    global count
    count += 1
    if count == 2:
        raise IOError('second replacement failed')
    return real_rewrite(change, provider)
main()
""", encoding="utf-8")
    result = subprocess.run([sys.executable, "-X", "utf8", str(injected), "--codex-home", str(home),
                             "--backup-root", str(backups)], capture_output=True, timeout=30)
    assert result.returncode != 0 and b"second replacement failed" in result.stderr, result.stderr
    assert plain.read_bytes() == raw and archived.read_bytes() == chunks
    assert query(app_db, "SELECT model_provider FROM threads") == [("a",)]
    assert query(old_db, "SELECT DISTINCT model_provider FROM threads") == [("a",)]
    print("PASS truncated final frame, database failure and second file rollback")

    existing = set(backups.iterdir())
    output = run(home, "-RepairMissingCwdDirs")
    assert "remaining readable rollout updates: 0" in output and cwd.is_dir(), output
    backup, = set(backups.iterdir()) - existing
    manifest = (backup / "manifest.json").read_text("utf-8")
    assert msg["payload"]["message"] not in manifest
    for db in json.loads(manifest)["sqlite_backups"]:
        assert query(db, "SELECT DISTINCT model_provider FROM threads") == [("a",)]
    assert (backup / plain.relative_to(home)).read_bytes() == raw
    assert (backup / archived.relative_to(home)).read_bytes() == chunks
    assert [p.stat().st_mtime_ns for p in (plain, archived)] == stamps
    assert not plain.read_bytes().endswith(b"\n")
    original, updated = raw.splitlines(), plain.read_bytes().splitlines()
    for i in (1, 2, 4, 5):
        assert updated[i] == original[i]
    assert json.loads(updated[0]) == meta("one", "b")
    assert json.loads(updated[3]) == event("one", value="b")
    with zstd.ZstdDecompressor().stream_reader(archived.read_bytes()) as stream:
        items = list(map(json.loads, stream.read().splitlines()))
        assert items == [meta("two", "b"), event(None, "settings", "b"), msg]
    for db in (app_db, old_db):
        assert query(db, "SELECT id,model_provider,archived,has_user_event,cwd FROM threads ORDER BY id") == [
            ("one", "b", 0, 1, str(cwd)), ("two", "b", 1, 1, str(cwd))]
        assert query(db, "SELECT * FROM thread_dynamic_tools") == [("two", "demo")]
        assert query(db, "SELECT * FROM thread_spawn_edges") == [("one", "two")]
    assert "planned rollout files: 0" in run(home)
    print("PASS backups, original content, mtime, cwd, both databases, child rows and repeat sync")

    routing = home / "cwfp-provider-routing-v1.sqlite"
    with contextlib.closing(sqlite3.connect(routing)) as db:
        db.executescript("CREATE TABLE policy(singleton,follow); INSERT INTO policy VALUES(1,0);"
                         "CREATE TABLE routes(id); INSERT INTO routes VALUES('one');")
    before = routing.read_bytes()
    assert "Online provider routing may override" in run(home, "-DryRun")
    assert before == routing.read_bytes()
    print("PASS optional online routing warning without touching rules")

    broken.write_bytes(b"")
    assert "remaining rollout read errors: 1" in run(home, "-Provider", "a", "-SkipUnreadableRollouts")
    assert not broken.read_bytes() and json.loads(plain.read_bytes().splitlines()[0]) == meta("one", "a")
    assert (home / "config.toml").read_bytes() == config
    print("PASS explicit skip, provider override and unchanged config")


if __name__ == "__main__":
    with tempfile.TemporaryDirectory(prefix="cwfp-history-", dir=sys.argv[1] if len(sys.argv) > 1 else None) as temp:
        exercise(Path(temp).resolve())
