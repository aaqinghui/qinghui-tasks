"""Regression checks for the contributor entry point and bounded context reader."""
import subprocess
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


class AgentContextTest(unittest.TestCase):
    def query(self, *args, status=0):
        result = subprocess.run(
            [sys.executable, "tools/agent_context.py", *args], cwd=ROOT,
            text=True, capture_output=True,
        )
        self.assertEqual(status, result.returncode, result.stderr[:300])
        self.assertLessEqual(len(result.stdout), 4000)
        self.assertTrue(all(len(row) <= 240 for row in result.stdout.splitlines()))
        return result.stdout

    def test_task_isolated(self):
        row = self.query("task", "f03")
        self.assertIn("F03", row)
        self.assertNotIn("F04", row)
        self.query("task", "F999", status=1)

    def test_section_stops_at_next_peer(self):
        section = self.query("section", "docs/AGENT_REFERENCE.md", "同步与 API")
        self.assertIn("workspace_id", section)
        self.assertNotIn("视觉与交互", section)

    def test_long_embedded_asset_is_bounded(self):
        page = self.query("read", "app/src/main/assets/agent/index.html")
        self.assertIn("…", page)

    def test_pagination_and_scope(self):
        first = self.query("find", "def ", "tools/agent_context.py", "--limit", "1")
        self.assertIn("--skip 1", first)
        self.assertNotEqual(first, self.query("find", "def ", "tools/agent_context.py", "--skip", "1", "--limit", "1"))
        files = self.query("find", "def ", "tools/agent_context.py", "--files")
        self.assertEqual("tools/agent_context.py", files.strip())
        self.assertNotIn(".html", files)

    def test_limits_and_repository_boundary(self):
        self.query("read", "../AGENTS.md", status=2)
        self.query("find", "abc", "--limit", "10000", status=2)
        self.query("read", "AGENTS.md", "0", status=2)
        self.query("read", "docs/AGENT_REFERENCE.md")

    def test_entry_stays_small_and_keeps_critical_gates(self):
        entry = (ROOT / "AGENTS.md").read_text()
        self.assertLessEqual(len(entry.encode()), 8192)
        for marker in ("agent_worktree.py check", "未做设备验收", "P0/P1", "不打 tag",
                       "工作区隔离", "不推送", "审查", "幂等", "最终构建输入"):
            self.assertIn(marker, entry, marker)
