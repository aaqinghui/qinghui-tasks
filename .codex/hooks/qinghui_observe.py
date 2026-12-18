#!/usr/bin/env python3
"""Observe model requests only for an explicitly leased Qinghui worker.

Every invocation handles one Codex lifecycle event and exits. It never calls a
model or network service, never returns a hook decision, and stores only the
allowlisted metadata below. No transcript messages are read beyond the first
metadata line used to bind the session to its worktree.
"""

from datetime import datetime, timezone
import hashlib
import json
import os
from pathlib import Path
import re
import sys


WORKFLOW = Path(os.environ.get("QH_WORKFLOW_HOME") or
                (Path.home() / ".orca/bots/bot/workflow"))
EVENTS = {"PreModelRequest", "PostModelRequest"}
USAGE_FIELDS = (
    "input_tokens", "cached_input_tokens", "cache_write_input_tokens",
    "output_tokens", "reasoning_output_tokens", "total_tokens",
)
SESSION_RE = re.compile(r"^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$")


def timestamp(value):
    parsed = datetime.fromisoformat(value.replace("Z", "+00:00"))
    return parsed if parsed.tzinfo is not None else parsed.replace(tzinfo=timezone.utc)


def lease_for(cwd):
    key = hashlib.sha256(str(cwd).encode()).hexdigest()[:24]
    path = WORKFLOW / "live" / "leases" / (key + ".json")
    if not path.is_file():
        return None
    lease = json.loads(path.read_text())
    if timestamp(lease["expiresAt"]) < datetime.now(timezone.utc):
        return None
    if Path(lease["worktree"]).resolve() != cwd:
        return None
    return lease


def bind_session(event, lease, cwd):
    session = event.get("session_id")
    transcript = event.get("transcript_path")
    if not isinstance(session, str) or not SESSION_RE.fullmatch(session):
        return
    if not isinstance(transcript, str) or not Path(transcript).is_file():
        return
    with Path(transcript).open("rb") as stream:
        meta = json.loads(stream.readline())
    payload = meta.get("payload") or {}
    if meta.get("type") != "session_meta" or payload.get("id") != session:
        return
    if not payload.get("cwd") or Path(payload["cwd"]).resolve() != cwd:
        return
    target = WORKFLOW / "session-bindings" / (lease["dispatch"] + ".json")
    target.parent.mkdir(parents=True, exist_ok=True, mode=0o700)
    value = {"dispatch": lease["dispatch"], "session": session, "path": transcript,
             "cwd": str(cwd), "updatedAt": datetime.now(timezone.utc).isoformat()}
    temporary = target.with_suffix(f".{os.getpid()}.tmp")
    temporary.write_text(json.dumps(value, ensure_ascii=False, indent=2))
    os.replace(temporary, target)


def compact(event, lease, cwd):
    usage = event.get("token_usage")
    safe_usage = None
    if isinstance(usage, dict):
        safe_usage = {key: usage[key] for key in USAGE_FIELDS
                      if isinstance(usage.get(key), int) and not isinstance(usage.get(key), bool)}
    return {
        "observed_at": datetime.now(timezone.utc).isoformat(),
        "dispatch": lease["dispatch"],
        "hook_event_name": event.get("hook_event_name"),
        "session_id": event.get("session_id"),
        "turn_id": event.get("turn_id"),
        "request_id": event.get("request_id"),
        "response_id": event.get("response_id"),
        "attempt_number": event.get("attempt_number"),
        "model": event.get("model"),
        "status": event.get("status"),
        "token_usage": safe_usage,
    }


def main():
    event = json.load(sys.stdin)
    if event.get("hook_event_name") not in EVENTS:
        return
    worktree = event.get("cwd")
    if not isinstance(worktree, str):
        return
    cwd = Path(worktree).resolve()
    lease = lease_for(cwd)
    if lease is None or not re.fullmatch(r"ctx_[A-Za-z0-9_-]+", lease.get("dispatch", "")):
        return
    bind_session(event, lease, cwd)
    target = WORKFLOW / "live" / lease["dispatch"] / "events.jsonl"
    target.parent.mkdir(parents=True, exist_ok=True, mode=0o700)
    line = (json.dumps(compact(event, lease, cwd), ensure_ascii=False,
                       separators=(",", ":")) + "\n").encode()
    descriptor = os.open(target, os.O_WRONLY | os.O_APPEND | os.O_CREAT, 0o600)
    try:
        os.write(descriptor, line)
    finally:
        os.close(descriptor)


if __name__ == "__main__":
    try:
        main()
    except Exception:
        pass
