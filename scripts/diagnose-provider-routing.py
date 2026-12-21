"""Read one local conversation's routing metadata. Python 3.11+, no network."""
import argparse
import contextlib
import datetime as dt
import json
import os
from pathlib import Path
import re
import sqlite3
import tomllib
import uuid
from urllib.parse import urlsplit

IDENT = re.compile(r"[A-Za-z0-9_.-]{1,200}")
HTTP = re.compile(r"\b(?:HTTP(?:/\d(?:\.\d)?)?\s+|(?:unexpected\s+)?status(?:_code)?[\s=:]+)([1-5]\d\d)\b", re.I)


def identifier(value):
    return value if isinstance(value, str) and IDENT.fullmatch(value) else None


def stamp(value):
    try:
        if not isinstance(value, (float, int)):
            return None
        return dt.datetime.fromtimestamp(value, dt.timezone.utc).isoformat()
    except (OSError, ValueError, OverflowError):
        return None


def category(text):
    body = str(text or "")[:32768].lower()
    for tag, parts in {
        "modelNotFound": ("modelnotfound", "model_not_found", "model not found"),
        "unsupportedModel": ("unsupported model", "unsupported_model", "model is not supported"),
        "authentication": ("invalid_api_key", "authentication_error"),
        "rateLimit": ("rate_limit", "ratelimit"),
    }.items():
        if any(part in body for part in parts):
            return tag
    return "other" if body else None


def host_of(url):
    if not isinstance(url, str):
        return None
    try:
        value = urlsplit(url)
        return value.hostname if value.scheme in ("http", "https") else None
    except ValueError:
        return None


def inspect(home, tid, sqlite_home=None, include_http=False):
    out = {"thread_id": tid, "source": "disk_snapshot", "live_status": "unknown"}
    issues = out["warnings"] = []
    try:
        conf = tomllib.loads((home / "config.toml").read_text(encoding="utf-8-sig"))
    except (OSError, ValueError):
        conf = {}
        issues.append("config_unavailable")
    default = out["config_default"] = identifier(conf.get("model_provider"))
    out["config_model"] = identifier(conf.get("model"))
    custom = conf.get("model_providers", {})
    location = sqlite_home or conf.get("sqlite_home") or os.getenv("CODEX_SQLITE_HOME") or home
    if not isinstance(location, (str, Path)) or not Path(location).is_absolute():
        issues.append("unresolved_sqlite_home")
        return out
    root = Path(location)
    out["separate_sqlite_home"] = root != home

    def read(folder, name, task):
        file = folder / name
        try:
            if not file.is_file():
                issues.append("missing:" + name)
                return None
            with contextlib.closing(sqlite3.connect(file.as_uri() + "?mode=ro", uri=True, timeout=2)) as conn:
                conn.execute("PRAGMA query_only=ON")
                conn.row_factory = sqlite3.Row
                conn.execute("BEGIN")
                return task(conn)
        except (OSError, sqlite3.Error, ValueError):
            issues.append("unreadable_or_schema_changed:" + name)
            return None

    owners = []

    def binding(db):
        fields = {row[1] for row in db.execute("PRAGMA table_info(threads)")}
        cols = ["model_provider"] + [f for f in (
            "model", "archived", "updated_at", "attached_thread_parent_id", "thread_source", "source",
            "agent_nickname", "agent_role", "agent_path", "rollout_path") if f in fields]

        def classify(record, thread_id):
            # Summarize only known tags. Do not emit IDs, paths or free-form agent metadata.
            tag = record.get("thread_source")
            if record.get("archived"):
                return "archived"
            if tag == "subagent" or record.get("agent_role") or record.get("agent_nickname") or record.get("agent_path") is not None:
                return "subagent"
            if "source" in fields and record["source"] not in ("vscode", "cli", "appServer"):
                return "unsupported"
            if tag == "agent_created_thread":
                required = {"rollout_path", "archived", "attached_thread_parent_id", "agent_nickname", "agent_role", "agent_path", "source"}
                if not required.issubset(fields) or not record.get("rollout_path") or record.get("archived") != 0:
                    return "unverified"
                if record.get("attached_thread_parent_id") is not None:
                    return "unsupported"
                if not any(column[1] == "child_thread_id" for column in db.execute("PRAGMA table_info(thread_spawn_edges)")):
                    return "unverified"
                if db.execute("SELECT 1 FROM thread_spawn_edges WHERE child_thread_id=?", (thread_id,)).fetchone():
                    return "subagent"
                return "agent_created_thread"
            if tag not in (None, "user"):
                return "unsupported"
            if record.get("attached_thread_parent_id") is not None:
                return "attached" if tag == "user" or "thread_source" not in fields else "unsupported"
            return "ordinary"

        blocked = {"archived", "subagent", "unsupported", "unverified"}
        row = db.execute("SELECT " + ",".join(cols) + " FROM threads WHERE id=?", (tid,)).fetchone()
        if not row:
            issues.append("thread_not_in_index")
            return None
        values = dict(row)
        kind = classify(values, tid)
        parent_kind = None
        if kind in blocked:
            issues.append("thread_" + kind)
        # Follow only explicit ownership. Never disclose parent IDs, titles or messages.
        owner = values.get("attached_thread_parent_id")
        attached = owner is not None
        seen = {tid}
        while owner is not None:
            if not isinstance(owner, str) or not re.fullmatch(r"[a-fA-F0-9]{8}(?:-[a-fA-F0-9]{4}){3}-[a-fA-F0-9]{12}", owner):
                issues.append("invalid_attachment")
                break
            if owner in seen or len(owners) >= 8:
                issues.append("attachment_cycle_or_depth")
                break
            seen.add(owner)
            parent = db.execute("SELECT " + ",".join(cols) + " FROM threads WHERE id=?", (owner,)).fetchone()
            if not parent or dict(parent).get("archived") or not identifier(parent["model_provider"]):
                issues.append("parent_unavailable")
                break
            owner_kind = classify(dict(parent), owner)
            if parent_kind is None:
                parent_kind = owner_kind
            if owner_kind in blocked:
                issues.append("parent_unavailable")
                break
            owners.append((owner, parent["model_provider"]))
            owner = parent["attached_thread_parent_id"]
        return {"kind": kind, "parent_kind": parent_kind,
                "attached": attached, "provider": identifier(values["model_provider"]), "model": identifier(values.get("model")),
                "updated_utc": stamp(values.get("updated_at")),
                "archived": bool(values["archived"]) if "archived" in values else None}

    def strategy(db, thread_id):
        p = db.execute("SELECT follow,allow_pins FROM policy WHERE singleton=1").fetchone()
        row = db.execute("SELECT original,mode,provider FROM routes WHERE id=?", (thread_id,)).fetchone()
        if not p or p[0] not in (0, 1) or p[1] not in (0, 1):
            raise ValueError()
        orig, mode, pin = tuple(row) if row else (None, "inherit", None)
        if mode not in ("fixed", "original", "inherit", "default") or (row and not identifier(orig)) or (
                mode == "fixed" and not identifier(pin)):
            raise ValueError()
        if mode == "fixed" and not p[1]:
            issues.append("legacy_pin_paused")
            mode = "inherit"
        return {"follow": bool(p[0]), "allow_pins": bool(p[1]), "mode": mode,
                "pin": identifier(pin) if mode == "fixed" else None, "original": orig}

    def history(db):
        row = db.execute("SELECT turn_id,status,started_at,completed_at,substr(error_json,1,32768) "
                         "FROM thread_turns WHERE thread_id=? ORDER BY rollout_ordinal DESC LIMIT 1",
                         (tid,)).fetchone()
        if not row:
            return None
        status = row[1] if row[1] in ("failed", "interrupted", "completed", "inProgress", "in_progress") else "unknown"
        return {"id": identifier(row[0]), "status": status, "started_utc": stamp(row[2]),
                "completed_utc": stamp(row[3]), "error_category": category(row[4])}

    def estimate(policy, current, parent=None):
        if not policy or not current:
            return None
        if policy["mode"] == "default":
            return default if parent else None
        if policy["mode"] == "fixed":
            return policy["pin"]
        if policy["mode"] == "original":
            return policy["original"]
        if parent is not None:
            return parent
        return default if policy["follow"] else policy["original"] or current

    def policies(db):
        parent = None
        for owner, provider in reversed(owners):
            parent = estimate(strategy(db, owner), provider, parent)
            if parent is None:
                raise ValueError()
        return strategy(db, tid), parent

    thread = out["index"] = read(root, "state_5.sqlite", binding)
    current = (thread or {}).get("provider")
    policy, parent = read(home, "cwfp-provider-routing-v1.sqlite", policies) or (None, None)
    out["policy"] = policy
    if (thread or {}).get("attached"):
        if any(issue in issues for issue in ("invalid_attachment", "attachment_cycle_or_depth", "parent_unavailable")):
            parent = None
        out["parent_estimated_target"] = parent
        target = estimate(policy, current, parent) if parent else None
    else:
        target = estimate(policy, current)
    if any(issue.startswith("thread_") for issue in issues):
        target = None
    out["estimated_target"] = target
    out["binding_differs"] = current != target if current and target else None
    if target and target != "openai" and isinstance(custom, dict) and target not in custom:
        issues.append("target_not_in_base_config_check_live_list")
    out["last_turn"] = read(root, "thread_history_1.sqlite", history)
    out["queued"] = read(root, "queue_1.sqlite", lambda db: db.execute(
        "SELECT count(*) FROM queued_items WHERE thread_id=?", (tid,)).fetchone()[0])

    # A projection can trail the live core and the thread index by several turns.
    # Even a settings-only change may bump updated_at. Keep the time evidence
    # separate from the historical result and never infer liveness from it.
    last = out["last_turn"] or {}
    end = last.get("completed_utc") or last.get("started_utc")
    if end and ((thread or {}).get("updated_utc") or "") > end:
        issues.append("index_newer_than_history_check_live_turn")
    if include_http:
        config = custom.get(target) if isinstance(custom, dict) else None
        expected_host = host_of(config.get("base_url")) if isinstance(config, dict) else None

        def http(db):
            has_target = any(r[1] == "target" for r in db.execute("PRAGMA table_info(logs)"))
            rows = db.execute("SELECT ts,substr(feedback_log_body,1,4096)" +
                              (",target" if has_target else ",NULL") +
                              " FROM logs WHERE thread_id=? ORDER BY id DESC LIMIT 250", (tid,))
            events = []
            for ts, body, source in rows:
                if has_target and source != "codex_http_client::client":
                    continue
                match = HTTP.search(str(body))
                if match:
                    moment = stamp(ts)
                    event = {"utc": moment, "http_hint": int(match[1])}
                    # Compare only the hostname of a single Responses endpoint.
                    # A host match alone cannot disambiguate two gateway IDs.
                    if has_target:
                        urls = re.findall(r"""https?://[^\s<>"']+""", str(body), re.I)
                        if len(urls) != 1 or not re.search(r"/responses(?:[?#,)\]}]|$)", urls[0]):
                            continue
                        actual = host_of(urls[0])
                        if actual and expected_host:
                            event["matches_target_host"] = actual == expected_host
                    events.append(event)
                if len(events) == 8:
                    break
            return events
        hints = out["recent_http_hints"] = read(root, "logs_2.sqlite", http)
        if end and any((e["utc"] or "") > end for e in hints or []):
            issues.append("http_newer_than_history_check_live_turn")
    return out


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--thread-id", required=True, type=uuid.UUID)
    parser.add_argument("--codex-home", type=Path, default=Path.home() / ".codex")
    parser.add_argument("--sqlite-home", type=Path)
    parser.add_argument("--include-http", action="store_true", help="Include HTTP time, status and optional target-host agreement")
    args = parser.parse_args()
    report = inspect(args.codex_home.resolve(), str(args.thread_id), args.sqlite_home, args.include_http)
    print(json.dumps(report, indent=2, ensure_ascii=True))


if __name__ == "__main__":
    main()
