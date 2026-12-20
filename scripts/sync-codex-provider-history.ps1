param(
  [switch]$DryRun,
  [switch]$RepairMissingCwdDirs,
  [switch]$AllowCwdOutsideUserProfile,
  [string]$CodexHome = (Join-Path $env:USERPROFILE '.codex'),
  [string]$Provider,
  [string]$BackupRoot,
  [int]$MissingCwdSampleCount = 20,
  [int]$BusyTimeoutMs = 10000,
  [switch]$SkipUnreadableRollouts
)

$ErrorActionPreference = 'Stop'
$LogPrefix = '[codex-provider-history-sync]'

function Write-Log([string]$Message) {
  Write-Host "$LogPrefix $Message"
}

if (-not $BackupRoot) {
  $BackupRoot = Join-Path $CodexHome 'backups_state\history-sync-agent'
}

$python = Get-Command python -ErrorAction SilentlyContinue | Select-Object -First 1
if (-not $python) {
  throw "$LogPrefix error: python not found"
}

$script = @'
import argparse
import contextlib
import tempfile
import hashlib
import json
import os
import pathlib
import re
import shutil
import sqlite3
import time

def log(message):
    print(f"[codex-provider-history-sync] {message}", flush=True)


def current_provider(codex_home, override):
    if override:
        return override
    config = codex_home / "config.toml"
    text = config.read_text(encoding="utf-8-sig") if config.exists() else ""
    try:
        import tomllib
    except ImportError:
        # Compatibility with older Python. Never use a provider from a profile.
        header = re.split(r"(?m)^\s*\[", text, maxsplit=1)[0]
        match = re.search(r"(?m)^\s*model_provider\s*=\s*(['\"])([^'\"\r\n]+)\1", header)
        if not match and re.search(r"(?m)^\s*model_provider\s*=", header):
            raise SystemExit("Cannot parse model_provider. Use Python 3.11+ or specify -Provider.")
        return match.group(2) if match else "openai"
    return tomllib.loads(text).get("model_provider", "openai")

def state_db_paths(codex_home):
    candidates = [codex_home / "sqlite" / "state_5.sqlite", codex_home / "state_5.sqlite"]
    result = []
    seen = set()
    for candidate in candidates:
        if candidate.exists():
            resolved = candidate.resolve()
            key = str(resolved).lower()
            if key not in seen:
                seen.add(key)
                result.append(resolved)
    return result

def table_exists(con, table):
    return con.execute("select count(*) from sqlite_master where type='table' and name=?", (table,)).fetchone()[0] > 0

def table_columns(con, table):
    if not table_exists(con, table):
        return []
    return [row[1] for row in con.execute(f'pragma table_info("{table}")')]

def provider_counts_sqlite(db_path):
    con = sqlite3.connect(db_path.as_uri() + "?mode=ro", uri=True)
    try:
        if "model_provider" not in table_columns(con, "threads"):
            return {"error": "threads.model_provider missing"}
        rows = list(con.execute(
            "select archived, coalesce(nullif(model_provider,''),'(missing)') provider, count(*) "
            "from threads group by archived, provider order by archived, provider"
        ))
        return {f"{'archived' if archived else 'active'}:{provider}": count for archived, provider, count in rows}
    finally:
        con.close()

def provider_counts_all(paths):
    return {str(path): provider_counts_sqlite(path) for path in paths}

def iter_rollouts(codex_home):
    for dirname in ("sessions", "archived_sessions"):
        root = codex_home / dirname
        if root.exists():
            for path in root.rglob("rollout-*.jsonl*"):
                if path.name.endswith((".jsonl", ".jsonl.zst")):
                    if path.is_symlink() or not is_path_under(root.resolve(), path.resolve()):
                        raise SystemExit(f"Unexpected rollout link: {path}")
                    yield path

def normalize_cwd_path(value):
    if not isinstance(value, str):
        return value
    text = value.strip()
    if not text:
        return value
    extended_unc = re.match(r"^\\\\\?\\UNC\\(.+)$", text, re.IGNORECASE)
    if extended_unc:
        return "\\\\" + extended_unc.group(1).replace("/", "\\")
    extended_drive = re.match(r"^\\\\\?\\([A-Za-z]:)(?:[\\/](.*))?$", text)
    if extended_drive:
        drive, rest = extended_drive.groups()
        return drive + ("\\" + rest.replace("/", "\\") if rest else "\\")
    if text.startswith("\\\\?\\"):
        return text[4:].replace("/", "\\")
    return value

def is_path_under(parent, child):
    try:
        parent_abs = os.path.normcase(os.path.abspath(str(parent)))
        child_abs = os.path.normcase(os.path.abspath(str(child)))
        return os.path.commonpath([parent_abs, child_abs]) == parent_abs
    except Exception:
        return False

def add_missing_cwd_sample(missing_cwds, cwd, thread_id, provider, path, sample_count):
    normalized = normalize_cwd_path(cwd)
    if not isinstance(normalized, str) or not normalized.strip():
        return
    cwd_path = pathlib.Path(normalized)
    if cwd_path.exists():
        return
    key = str(cwd_path)
    entry = missing_cwds.setdefault(key, {
        "cwd": key,
        "count": 0,
        "thread_ids": [],
        "providers": {},
        "rollout_paths": [],
    })
    entry["count"] += 1
    if isinstance(thread_id, str) and thread_id and len(entry["thread_ids"]) < sample_count:
        entry["thread_ids"].append(thread_id)
    if isinstance(provider, str) and provider:
        entry["providers"][provider] = entry["providers"].get(provider, 0) + 1
    if len(entry["rollout_paths"]) < sample_count:
        entry["rollout_paths"].append(str(path))


def fingerprint(path):
    stat = path.stat()
    return (stat.st_size, stat.st_mtime_ns, stat.st_ino)

def zstd_codec():
    try:
        import zstandard
        return zstandard
    except ImportError:
        raise SystemExit("Compressed history requires the Python zstandard package. No sync performed.")

def decompress_frames(handle):
    # stream_reader may silently accept a truncated last frame. Check every EOF.
    decoder = None
    complete = False
    for block in iter(lambda: handle.read(16384), b""):
        while block:
            if decoder is None:
                decoder = zstd_codec().ZstdDecompressor().decompressobj()
            yield decoder.decompress(block)
            if not decoder.eof:
                break
            block = decoder.unused_data
            decoder = None
            complete = True
    if decoder is not None or not complete:
        raise ValueError("Empty or truncated zstd frame")

def lines(path):
    with path.open("rb") as handle:
        if path.suffix != ".zst":
            yield from handle
            return
        zstd_codec()
        pending = bytearray()
        for chunk in decompress_frames(handle):
            parts = chunk.split(b"\n")
            pending.extend(parts[0])
            if len(parts) > 1:
                yield bytes(pending) + b"\n"
                for part in parts[1:-1]:
                    yield part + b"\n"
                pending = bytearray(parts[-1])
        if pending:
            yield bytes(pending)

def provider_settings(event, thread_id):
    payload = event.get("payload")
    if event.get("type") != "event_msg" or not isinstance(payload, dict) or payload.get("type") != "thread_settings_applied":
        return None
    if payload.get("thread_id") not in (None, thread_id):
        return None
    for key in ("thread_settings", "settings"):
        settings = payload.get(key)
        if isinstance(settings, dict) and "model_provider_id" in settings:
            return settings
    return None

def scan_rollouts(codex_home, target):
    counts, changes, read_errors = {}, [], []
    user_event_ids, cwd_by_id, missing_cwds = set(), {}, {}
    for path in iter_rollouts(codex_home):
        try:
            stamp = fingerprint(path)
            meta, last_line, last_id, has_user = None, None, None, False
            explicit = (None, None)
            for number, raw in enumerate(lines(path), 1):
                if number > 1 and not raw.strip():
                    continue
                event = json.loads(raw)
                payload = event.get("payload")
                if number == 1:
                    if event.get("type") != "session_meta" or not isinstance(payload, dict):
                        raise ValueError("Missing session_meta")
                    meta = payload
                    thread_id = meta.get("id")
                    continue
                if (event.get("type") == "event_msg" and isinstance(payload, dict) and
                        payload.get("type") == "thread_settings_applied"):
                    # Imported snapshots invalidate preceding ownerless snapshots,
                    # but an explicit snapshot from this thread still wins.
                    if payload.get("thread_id") not in (None, thread_id):
                        last_line, last_id = explicit
                    else:
                        settings = provider_settings(event, thread_id)
                        if settings is not None:
                            last_line, last_id = number, settings["model_provider_id"]
                            if payload.get("thread_id") is not None:
                                explicit = (last_line, last_id)
                if isinstance(payload, dict) and (
                    (event.get("type") == "event_msg" and payload.get("type") == "user_message") or
                    (event.get("type") == "response_item" and payload.get("role") == "user")
                ):
                    has_user = True
            if meta is None:
                raise ValueError("Empty rollout")
            if stamp != fingerprint(path):
                raise RuntimeError("Rollout changed during scan")
            provider = meta.get("model_provider") or "(missing)"
            bucket = path.relative_to(codex_home).parts[0]
            counts[(bucket, provider)] = counts.get((bucket, provider), 0) + 1
            cwd = meta.get("cwd")
            if isinstance(thread_id, str) and thread_id:
                if has_user:
                    user_event_ids.add(thread_id)
                if isinstance(cwd, str) and cwd.strip():
                    cwd = normalize_cwd_path(cwd)
                    cwd_by_id[thread_id] = cwd
                    add_missing_cwd_sample(missing_cwds, cwd, thread_id, provider, path, 20)
            if provider != target or (last_line and last_id != target):
                changes.append({
                    "path": str(path), "stamp": stamp, "thread_id": thread_id,
                    "provider": provider, "update_meta": provider != target,
                    "settings_line": last_line if last_id != target else None,
                    "settings_provider": last_id,
                })
        except Exception as exc:
            read_errors.append({"path": str(path), "error": str(exc)})
    return counts, changes, read_errors, user_event_ids, cwd_by_id, missing_cwds

def summarize_missing_cwds(missing_cwds, sample_count):
    values = sorted(missing_cwds.values(), key=lambda entry: (-entry["count"], entry["cwd"].lower()))
    return {
        "missing": sum(entry["count"] for entry in values),
        "unique_dirs": len(values),
        "samples": values[:sample_count],
    }

def repair_missing_cwd_dirs(missing_cwds, allow_outside_user_profile):
    results = []
    user_profile = pathlib.Path.home()
    for cwd, entry in sorted(missing_cwds.items(), key=lambda item: item[0].lower()):
        path = pathlib.Path(cwd)
        result = {
            "cwd": cwd,
            "count": entry.get("count", 0),
            "created": False,
            "skipped": False,
            "reason": None,
        }
        try:
            if path.exists():
                result["skipped"] = True
                result["reason"] = "already-exists"
            elif not path.is_absolute():
                result["skipped"] = True
                result["reason"] = "not-absolute"
            elif not allow_outside_user_profile and not is_path_under(user_profile, path):
                result["skipped"] = True
                result["reason"] = "outside-user-profile"
            else:
                path.mkdir(parents=True, exist_ok=True)
                result["created"] = path.exists() and path.is_dir()
                if not result["created"]:
                    result["skipped"] = True
                    result["reason"] = "mkdir-did-not-create-directory"
        except Exception as exc:
            result["skipped"] = True
            result["reason"] = str(exc)
        results.append(result)
    return results

def backup_sqlite(db_path, dest):
    dest.parent.mkdir(parents=True, exist_ok=True)
    source = sqlite3.connect(db_path.as_uri() + "?mode=ro", uri=True)
    target = sqlite3.connect(dest)
    try:
        source.backup(target)
    finally:
        target.close()
        source.close()
    return str(dest)


def check_stamp(change):
    path = pathlib.Path(change["path"])
    if fingerprint(path) != change["stamp"]:
        raise RuntimeError(f"Concurrent rollout write, close all writers before syncing: {path}")
    return path

def rewrite_rollout(change, target):
    path = check_stamp(change)
    stat = path.stat()
    encoder = zstd_codec().ZstdCompressor(write_checksum=True).compressobj() if path.suffix == ".zst" else None
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as out:
        tmp = pathlib.Path(out.name)
    try:
        with tmp.open("wb") as out:
            for number, raw in enumerate(lines(path), 1):
                if (number == 1 and change["update_meta"]) or number == change["settings_line"]:
                    event = json.loads(raw)
                    if number == 1:
                        event["payload"]["model_provider"] = target
                    else:
                        provider_settings(event, change["thread_id"])["model_provider_id"] = target
                    ending = raw[len(raw.rstrip(b"\r\n")):]
                    raw = json.dumps(event, ensure_ascii=False, separators=(",", ":")).encode("utf-8") + ending
                out.write(encoder.compress(raw) if encoder else raw)
            if encoder:
                out.write(encoder.flush())
        os.utime(tmp, ns=(stat.st_atime_ns, stat.st_mtime_ns))
        check_stamp(change)
        os.replace(tmp, path)
        return fingerprint(path)
    finally:
        if tmp.exists():
            tmp.unlink()

def update_sqlite(con, target, user_event_ids, cwd_by_id):
    cols = set(table_columns(con, "threads"))
    provider_rows = con.execute(
        "update threads set model_provider = ? where coalesce(model_provider,'') <> ?",
        (target, target),
    ).rowcount
    user_rows = 0
    if "has_user_event" in cols:
        for thread_id in user_event_ids:
            user_rows += con.execute(
                "update threads set has_user_event = 1 where id = ? and coalesce(has_user_event,0) <> 1",
                (thread_id,),
            ).rowcount
    cwd_rows = 0
    if "cwd" in cols:
        for thread_id, cwd in cwd_by_id.items():
            if thread_id and cwd:
                cwd_rows += con.execute(
                    "update threads set cwd = ? where id = ? and coalesce(cwd,'') <> ?",
                    (cwd, thread_id, cwd),
                ).rowcount
    return {"provider_rows": provider_rows, "user_event_rows": user_rows, "cwd_rows": cwd_rows}

def migrate_missing_threads(connections, app_db_path, source_db_path, target):
    dst = connections.get(app_db_path.resolve())
    src = connections.get(source_db_path.resolve())
    if src is None or dst is None or src is dst:
        return {"skipped": True}
    src.row_factory = sqlite3.Row
    dst.row_factory = sqlite3.Row
    dst_ids = {row[0] for row in dst.execute("select id from threads")}
    missing_ids = [row[0] for row in src.execute("select id from threads") if row[0] not in dst_ids]
    if not missing_ids:
        return {"inserted_threads": 0, "inserted_dynamic_tools": 0, "inserted_spawn_edges": 0}
    src_cols = table_columns(src, "threads")
    dst_cols = table_columns(dst, "threads")
    common = [col for col in dst_cols if col in src_cols]
    quoted = ",".join(f'"{col}"' for col in common)
    select_cols = ",".join(f'"{col}"' for col in common)
    placeholders = ",".join("?" for _ in common)
    inserted_threads = 0
    for thread_id in missing_ids:
        row = src.execute(f"select {select_cols} from threads where id = ?", (thread_id,)).fetchone()
        if not row:
            continue
        values = [row[col] for col in common]
        if "model_provider" in common:
            values[common.index("model_provider")] = target
        inserted_threads += dst.execute(
            f"insert or ignore into threads ({quoted}) values ({placeholders})",
            values,
        ).rowcount
    inserted_dynamic_tools = copy_child_rows(src, dst, "thread_dynamic_tools", "thread_id", missing_ids)
    inserted_spawn_edges = copy_spawn_edges(src, dst)
    return {
        "inserted_threads": inserted_threads,
        "inserted_dynamic_tools": inserted_dynamic_tools,
        "inserted_spawn_edges": inserted_spawn_edges,
        "source": str(source_db_path),
        "destination": str(app_db_path),
    }

def copy_child_rows(src, dst, table, id_col, ids):
    if not table_exists(src, table) or not table_exists(dst, table):
        return 0
    src_cols = table_columns(src, table)
    dst_cols = table_columns(dst, table)
    common = [col for col in dst_cols if col in src_cols]
    quoted = ",".join(f'"{col}"' for col in common)
    select_cols = ",".join(f'"{col}"' for col in common)
    placeholders = ",".join("?" for _ in common)
    total = 0
    for thread_id in ids:
        for row in src.execute(f"select {select_cols} from {table} where {id_col} = ?", (thread_id,)):
            total += dst.execute(
                f"insert or ignore into {table} ({quoted}) values ({placeholders})",
                [row[col] for col in common],
            ).rowcount
    return total

def copy_spawn_edges(src, dst):
    table = "thread_spawn_edges"
    if not table_exists(src, table) or not table_exists(dst, table):
        return 0
    src_cols = table_columns(src, table)
    dst_cols = table_columns(dst, table)
    common = [col for col in dst_cols if col in src_cols]
    quoted = ",".join(f'"{col}"' for col in common)
    select_cols = ",".join(f'"{col}"' for col in common)
    placeholders = ",".join("?" for _ in common)
    dst_ids = {row[0] for row in dst.execute("select id from threads")}
    total = 0
    for row in src.execute(f"select {select_cols} from {table}"):
        if row["parent_thread_id"] in dst_ids and row["child_thread_id"] in dst_ids:
            total += dst.execute(
                f"insert or ignore into {table} ({quoted}) values ({placeholders})",
                [row[col] for col in common],
            ).rowcount
    return total

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--codex-home", required=True)
    parser.add_argument("--provider")
    parser.add_argument("--backup-root", required=True)
    parser.add_argument("--dry-run", action="store_true")
    parser.add_argument("--skip-unreadable-rollouts", action="store_true")
    parser.add_argument("--repair-missing-cwd-dirs", action="store_true")
    parser.add_argument("--allow-cwd-outside-user-profile", action="store_true")
    parser.add_argument("--missing-cwd-sample-count", type=int, default=20)
    parser.add_argument("--busy-timeout-ms", type=int, default=10000)
    args = parser.parse_args()

    codex_home = pathlib.Path(args.codex_home).expanduser().resolve()
    backup_root = pathlib.Path(args.backup_root).expanduser().resolve()
    config = codex_home / "config.toml"
    def config_hash():
        return hashlib.sha256(config.read_bytes()).hexdigest() if config.exists() else None
    config_hash_before = config_hash()
    provider = current_provider(codex_home, args.provider)
    if not re.match(r"^[A-Za-z0-9_.-]+$", provider):
        raise SystemExit(f"unsafe provider id: {provider!r}")

    db_paths = state_db_paths(codex_home)
    counts_before = provider_counts_all(db_paths)
    rollout_counts_before, changes, read_errors, user_event_ids, cwd_by_id, missing_cwds_before = scan_rollouts(codex_home, provider)
    missing_cwd_summary_before = summarize_missing_cwds(missing_cwds_before, args.missing_cwd_sample_count)

    log(f"target provider: {provider}")
    log("Continuing a conversation can send historical context to the selected provider.")
    routing = codex_home / "cwfp-provider-routing-v1.sqlite"
    if routing.is_file():
        try:
            with contextlib.closing(sqlite3.connect(routing.as_uri() + "?mode=ro", uri=True)) as rules:
                follow = rules.execute("SELECT follow FROM policy WHERE singleton=1").fetchone()
                count = rules.execute("SELECT count(*) FROM routes").fetchone()[0]
            if not follow or follow[0] or count:
                log("WARNING: Online provider routing may override this sync. Review follow, pins and pending restores first.")
        except sqlite3.Error:
            log("WARNING: Could not check the optional provider routing store. Check online routing before syncing.")
    log(f"state dbs: {[str(path) for path in db_paths] or 'not found'}")
    log(f"sqlite before: {counts_before}")
    log(f"rollout before: {{ {', '.join(f'{k[0]}:{k[1]}={v}' for k, v in sorted(rollout_counts_before.items()))} }}")
    log(f"planned rollout first-line updates: {sum(c['update_meta'] for c in changes)}")
    log(f"planned latest settings updates: {sum(bool(c['settings_line']) for c in changes)}")
    log(f"planned rollout files: {len(changes)}; backup bytes: {sum(c['stamp'][0] for c in changes)}")
    log(f"missing rollout cwd dirs before: {json.dumps(missing_cwd_summary_before, ensure_ascii=False)}")
    if missing_cwds_before and args.dry_run and not args.repair_missing_cwd_dirs:
        log("missing cwd dirs can make restored conversations visible but unable to continue; rerun with -RepairMissingCwdDirs after confirming this symptom")
    if read_errors:
        log(f"rollout read errors: {len(read_errors)}; first: {read_errors[0]}")
        if not args.dry_run and not args.skip_unreadable_rollouts:
            raise SystemExit("Sync cancelled before writes. Review unreadable files or explicitly use -SkipUnreadableRollouts.")

    if args.dry_run:
        sqlite_result = {"dry_run": True}
        backup_dir = None
    else:
        if any(is_path_under(codex_home / sub, backup_root) for sub in ("sessions", "archived_sessions")):
            raise SystemExit("Keep backups outside the rollout directories.")
        backup_root.mkdir(parents=True, exist_ok=True)
        backup_dir = pathlib.Path(tempfile.mkdtemp(prefix=time.strftime("%Y%m%d-%H%M%S-"), dir=backup_root))
        log(f"backup: {backup_dir}")
        manifest = {
            "target_provider": provider,
            "config_sha256_before": config_hash_before,
            "db_paths": [str(path) for path in db_paths],
            "sqlite_counts_before": counts_before,
            "rollout_counts_before": {f"{k[0]}:{k[1]}": v for k, v in sorted(rollout_counts_before.items())},
            "rollout_changes": changes,
            "rollout_read_errors": read_errors,
            "missing_cwd_before": missing_cwd_summary_before,
        }

        for change in changes:
            path = check_stamp(change)
            backup = backup_dir / path.relative_to(codex_home)
            backup.parent.mkdir(parents=True, exist_ok=True)
            shutil.copy2(path, backup)
            change["backup"] = str(backup)
            check_stamp(change)
        sqlite_result = {}
        replaced = []
        with contextlib.ExitStack() as stack:
            connections = {}
            for db in db_paths:
                con = sqlite3.connect(db.as_uri() + "?mode=rw", uri=True, timeout=args.busy_timeout_ms / 1000)
                stack.callback(con.close)
                con.execute("begin immediate")
                connections[db] = con
            manifest["sqlite_backups"] = [
                backup_sqlite(db, backup_dir / f"{index}.{db.parent.name}.{db.name}.bak")
                for index, db in enumerate(db_paths)
            ]
            (backup_dir / "manifest.json").write_text(json.dumps(manifest, ensure_ascii=False, indent=2), encoding="utf-8")
            for db, con in connections.items():
                sqlite_result[str(db)] = update_sqlite(con, provider, user_event_ids, cwd_by_id)
            app_db = codex_home / "sqlite" / "state_5.sqlite"
            legacy_db = codex_home / "state_5.sqlite"
            sqlite_result["migration"] = migrate_missing_threads(connections, app_db, legacy_db, provider)
            try:
                for change in changes:
                    replaced.append((change, rewrite_rollout(change, provider)))
                if config_hash() != config_hash_before:
                    raise RuntimeError("config.toml changed during sync")
                for con in connections.values():
                    con.commit()
            except BaseException:
                # Closed connections roll back uncommitted DB changes. A failure
                # between two commits requires inspection of both SQLite backups.
                for change, stamp in reversed(replaced):
                    path = pathlib.Path(change["path"])
                    try:
                        if fingerprint(path) != stamp:
                            raise RuntimeError("external changes detected")
                        with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as out:
                            tmp = pathlib.Path(out.name)
                        try:
                            shutil.copy2(change["backup"], tmp)
                            os.replace(tmp, path)
                        finally:
                            if tmp.exists():
                                tmp.unlink()
                    except Exception as exc:
                        log(f"manual restore required: {path} ({exc})")
                log(f"Sync failed. Check both SQLite stores and rollback files in {backup_dir}")
                raise
        missing_cwd_repair = (
            repair_missing_cwd_dirs(missing_cwds_before, args.allow_cwd_outside_user_profile)
            if args.repair_missing_cwd_dirs
            else {"skipped": True, "reason": "RepairMissingCwdDirs not set"}
        )

    config_hash_after = config_hash()
    if config_hash_before != config_hash_after:
        raise SystemExit("config.toml hash changed unexpectedly")
    counts_after = provider_counts_all(db_paths)
    if args.dry_run:
        rollout_counts_after, read_errors_after, missing_cwds_after = rollout_counts_before, read_errors, missing_cwds_before
    else:
        rollout_counts_after, pending, read_errors_after, _, _, missing_cwds_after = scan_rollouts(codex_home, provider)
        if pending or {e["path"] for e in read_errors_after} - {e["path"] for e in read_errors}:
            raise SystemExit(f"Rollout verification failed. Review backups in {backup_dir}")
        for db, counts in counts_after.items():
            if any(key.split(":", 1)[-1] != provider for key in counts):
                raise SystemExit(f"SQLite verification failed for {db}. Review backups in {backup_dir}")
        log("remaining readable rollout updates: 0")
    missing_cwd_summary_after = summarize_missing_cwds(missing_cwds_after, args.missing_cwd_sample_count)
    log(f"sqlite update: {sqlite_result}")
    if not args.dry_run:
        log(f"missing cwd repair: {json.dumps(missing_cwd_repair, ensure_ascii=False)}")
    log(f"sqlite after: {counts_after}")
    log(f"rollout after: {{ {', '.join(f'{k[0]}:{k[1]}={v}' for k, v in sorted(rollout_counts_after.items()))} }}")
    log(f"missing rollout cwd dirs after: {json.dumps(missing_cwd_summary_after, ensure_ascii=False)}")
    log(f"config.toml sha256 unchanged: {config_hash_after}")
    if read_errors_after:
        log(f"remaining rollout read errors: {len(read_errors_after)}")

if __name__ == "__main__":
    main()
'@

$tempRoot = Join-Path $env:TEMP 'codex-provider-history-sync'
New-Item -ItemType Directory -Force -Path $tempRoot | Out-Null
$pyPath = Join-Path $tempRoot ('sync-' + [guid]::NewGuid().ToString('N') + '.py')
try {
  Set-Content -LiteralPath $pyPath -Value $script -Encoding UTF8
  $argsList = @(
    $pyPath,
    '--codex-home', $CodexHome,
    '--backup-root', $BackupRoot,
    '--busy-timeout-ms', [string]$BusyTimeoutMs
  )
  if ($Provider) { $argsList += @('--provider', $Provider) }
  if ($DryRun) { $argsList += '--dry-run' }
  if ($SkipUnreadableRollouts) { $argsList += '--skip-unreadable-rollouts' }
  if ($RepairMissingCwdDirs) { $argsList += '--repair-missing-cwd-dirs' }
  if ($AllowCwdOutsideUserProfile) { $argsList += '--allow-cwd-outside-user-profile' }
  $argsList += @('--missing-cwd-sample-count', [string]$MissingCwdSampleCount)
  Write-Log "using codex home: $CodexHome"
  & $python.Source -X utf8 @argsList
  if ($LASTEXITCODE -ne 0) {
    throw "$LogPrefix error: python sync failed with exit code $LASTEXITCODE"
  }
} finally {
  Remove-Item -LiteralPath $pyPath -Force -ErrorAction SilentlyContinue
}
