"""Exercise the actual Git boundary in temporary repositories without dependencies."""
import json
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

SCRIPT = Path(__file__).with_name("ai_change_plan.py").resolve()


class PlanTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.git("init", "-q", "-b", "main")
        self.write("lib/data/backup/base.dart", "initial")
        self.write("docs/old.md", "initial")
        self.git("add", ".")
        self.git("commit", "-qm", "base")
        self.git("switch", "-qc", "feature")

    def git(self, *args):
        return subprocess.check_output(
            ["git", "-c", "user.name=Fixture", "-c", "user.email=test@example.invalid",
             "-c", "commit.gpgSign=false", *args], cwd=self.root
        )

    def write(self, name, body):
        path = self.root / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(body, encoding="utf-8")

    def run_plan(self, *args):
        return subprocess.run([sys.executable, str(SCRIPT), "--json", *args],
                              cwd=self.root, text=True, capture_output=True)

    def plan(self, *args):
        result = self.run_plan(*args)
        self.assertEqual(result.returncode, 0, result.stderr)
        return json.loads(result.stdout)

    def test_empty_and_documentation(self):
        self.assertEqual(self.plan()["areas"], [])
        self.write("docs/设计 例.md", "no content should be printed")
        self.assertEqual(self.plan()["areas"], ["docs"])
        self.assertNotIn("no content", self.run_plan().stdout)

    def test_union_and_no_writes(self):
        self.write("lib/features/assistant/page.dart", "committed")
        self.git("add", ".")
        self.git("commit", "-qm", "change")
        self.git("rm", "-q", "lib/data/backup/base.dart")
        self.write("docs/old.md", "unstaged")
        self.write("server/new.go", "untracked")
        self.write("ios/Widget/new.swift", "untracked")
        self.write(".git/info/exclude", "ignored/\n")
        self.write("ignored/private", "ignored")
        before = self.git("status", "--porcelain=v1", "-uall")
        plan = self.plan()
        self.assertEqual(self.git("status", "--porcelain=v1", "-uall"), before)
        self.assertEqual(plan["count"], 5)
        self.assertTrue({"ui", "assistant", "data", "server", "platform"} <= set(plan["areas"]))
        self.assertIn("./scripts/check-all.sh", plan["checks"])
        self.assertNotIn("ignored", str(plan))

    def test_calendar_fixtures_require_server_checks(self):
        for filename in ("tools/caldav-e2e-server/test_fixture.py",
                         "tools/external-calendar-e2e-server/main.go"):
            with self.subTest(path=filename):
                self.write(filename, "fixture")
                plan = self.plan()
                (self.root / filename).unlink()
                self.assertIn("server", plan["areas"])
                self.assertIn("./scripts/check-all.sh server", plan["checks"])
                self.assertNotIn("./scripts/check-all.sh", plan["checks"])

    def test_specialized_checks_are_not_lost_in_generic_tools(self):
        cases = {
            "tools/testdata/sync-contract/v1.json": "./scripts/check-all.sh server",
            "tools/webdav-test-server/main.go": "python3 -B tools/ai_delivery.py --tls-only",
            "tool/webdav_tls_smoke_test.dart": "python3 -B tools/ai_delivery.py --tls-only",
            "Dockerfile": "docker build -t qinghui-tasks:verify .",
            "server/internal/store/change.go": "./scripts/check-all.sh server",
            "web/admin/src/page.ts": "./scripts/check-all.sh admin",
            "tools/qinghui-cli/main.go": "./scripts/check-all.sh cli",
        }
        for name, expected in cases.items():
            with self.subTest(path=name):
                self.write(name, "single change")
                checks = self.plan()["checks"]
                (self.root / name).unlink()
                self.assertIn(expected, checks)
                self.assertNotIn("./scripts/check-all.sh", checks)
                self.assertNotIn("python3 -B tools/test_ai_change_plan.py", checks)

    def test_workflow_checks_are_targeted(self):
        self.write("tools/ai_change_plan.py", "change")
        checks = self.plan()["checks"]
        self.assertIn("python3 -B tools/test_ai_change_plan.py", checks)
        self.assertNotIn("./scripts/check-all.sh", checks)
        self.write("tools/agent-runtime/src/main.mjs", "change runtime")
        self.assertIn("./scripts/check.sh", self.plan()["checks"])

    def test_decision_script_alone_selects_its_regressions(self):
        self.write("tools/ai_decision.py", "change")
        result = self.plan()
        self.assertIn("workflow", result["areas"])
        self.assertIn("python3 -B tools/test_ai_decision.py", result["checks"])

    def test_other_branch_and_target_are_not_included_as_our_work(self):
        self.git("switch", "-q", "main")
        self.write("lib/data/backup/base.dart", "their change")
        self.write("server/only.go", "unrelated")
        self.git("add", ".")
        self.git("commit", "-qm", "main moved")
        self.git("switch", "-q", "feature")
        self.write("lib/data/backup/base.dart", "our change")
        result = self.plan()
        self.assertEqual(result["overlap"], ["lib/data/backup/base.dart"])
        self.assertEqual(result["count"], 1)
        self.assertNotIn("server", result["areas"])

    def test_subdirectory_keeps_repo_relative_untracked_paths(self):
        self.write("server/added.go", "untracked")
        result = subprocess.run([sys.executable, str(SCRIPT), "--json"],
                                cwd=self.root / "docs", text=True, capture_output=True)
        self.assertEqual(result.returncode, 0, result.stderr)
        self.assertIn("server", json.loads(result.stdout)["areas"])

    def test_unknown_ref_is_not_a_clean_result(self):
        self.assertNotEqual(self.run_plan("--base", "unavailable-branch").returncode, 0)

    def test_renames_and_reverted_staging(self):
        self.git("mv", "lib/data/backup/base.dart", "docs/moved.md")
        self.write("docs/old.md", "staged only")
        self.git("add", "docs/old.md")
        self.write("docs/old.md", "initial")
        result = self.plan("--base", "HEAD")
        self.assertIn("data", result["areas"])
        self.assertEqual(result["count"], 3)


if __name__ == "__main__":
    unittest.main()
