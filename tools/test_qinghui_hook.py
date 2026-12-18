import hashlib
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from datetime import datetime, timedelta, timezone


ROOT = Path(__file__).resolve().parents[1]
HOOK = ROOT / ".codex/hooks/qinghui_observe.py"


class QinghuiHookTest(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.base = Path(self.temp.name)
        self.workflow = self.base / "workflow"
        self.worktree = self.base / "repo"
        self.worktree.mkdir()
        self.dispatch = "ctx_pilot"
        leases = self.workflow / "live/leases"
        leases.mkdir(parents=True)
        key = hashlib.sha256(str(self.worktree.resolve()).encode()).hexdigest()[:24]
        (leases / (key + ".json")).write_text(json.dumps({
            "dispatch": self.dispatch,
            "worktree": str(self.worktree),
            "expiresAt": (datetime.now(timezone.utc) + timedelta(hours=1)).isoformat(),
        }))

    def invoke(self, event):
        return subprocess.run(
            [sys.executable, str(HOOK)], input=json.dumps(event), text=True,
            env=dict(os.environ, QH_WORKFLOW_HOME=str(self.workflow)))

    def events(self):
        path = self.workflow / "live" / self.dispatch / "events.jsonl"
        if not path.is_file():
            return []
        return [json.loads(line) for line in path.read_text().splitlines()]

    def test_records_only_allowlisted_usage_and_binds_explicit_session(self):
        session = "11111111-1111-1111-1111-111111111111"
        transcript = self.base / "rollout.jsonl"
        transcript.write_text(json.dumps({
            "type": "session_meta",
            "payload": {"id": session, "cwd": str(self.worktree)},
        }) + "\n" + "private chat text\n")
        self.invoke({
            "hook_event_name": "PreModelRequest",
            "cwd": str(self.worktree), "session_id": session,
            "transcript_path": str(transcript), "turn_id": "turn-1",
            "request_id": "request-1", "attempt_number": 1,
            "model": "opencode-go/deepseek-v4.1-flash",
            "private_message": "must not be stored",
        })
        self.invoke({
            "hook_event_name": "PostModelRequest",
            "cwd": str(self.worktree), "session_id": session,
            "transcript_path": str(transcript), "turn_id": "turn-1",
            "request_id": "request-1", "response_id": "response-1",
            "attempt_number": 1, "model": "opencode-go/deepseek-v4.1-flash",
            "status": "completed",
            "token_usage": {"input_tokens": 20, "cached_input_tokens": 5,
                            "output_tokens": 4, "reasoning_output_tokens": 2,
                            "total_tokens": 24},
            "tool_input": "must not be stored",
        })
        events = self.events()
        self.assertEqual(len(events), 2)
        self.assertEqual(events[1]["token_usage"]["input_tokens"], 20)
        serialized = json.dumps(events)
        self.assertNotIn("must not be stored", serialized)
        binding = json.loads(
            (self.workflow / "session-bindings" / "ctx_pilot.json").read_text())
        self.assertEqual(binding["session"], session)

    def test_unleased_or_expired_worktree_is_ignored(self):
        other = self.base / "other"
        other.mkdir()
        self.invoke({"hook_event_name": "PreModelRequest", "cwd": str(other),
                     "model": "mock"})
        self.assertEqual(self.events(), [])
        leases = self.workflow / "live/leases"
        for path in leases.glob("*.json"):
            value = json.loads(path.read_text())
            value["expiresAt"] = (datetime.now(timezone.utc) - timedelta(seconds=1)).isoformat()
            path.write_text(json.dumps(value))
        self.invoke({"hook_event_name": "PreModelRequest", "cwd": str(self.worktree),
                     "model": "mock"})
        self.assertEqual(self.events(), [])


if __name__ == "__main__":
    unittest.main()
