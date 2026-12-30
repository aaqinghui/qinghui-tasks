"""Run the workflow against throwaway repositories, with no real external actions."""
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest

RUN = Path(__file__).with_name("ai_delivery.py").resolve()


class DeliveryTest(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.root = Path(tmp.name)
        self.git("init", "-q", "-b", "main")
        self.write(".gitignore", "log\nfail\nmutate\n")
        self.write("docs/note.md", "base\n")
        for name in ["check_privacy.sh", "check.sh", "check-all.sh"]:
            p = self.write("scripts/" + name, """#!/bin/sh
echo "$0 $*" >> log
if test "$0" = ./scripts/check.sh; then
  if test -f fail; then exit 17; fi
  if test -f mutate; then echo changed >> lib/new.dart; fi
fi
""")
            p.chmod(0o755)
        self.git("add", ".")
        self.git("commit", "-qm", "baseline")
        self.git("switch", "-qc", "feature")
        self.write("lib/new.dart", "new\n")

    def git(self, *args):
        return subprocess.check_output(
            ["git", "-c", "user.name=Fixture", "-c", "user.email=test@example.invalid",
             "-c", "commit.gpgSign=false", *args], cwd=self.root
        )

    def write(self, path, value):
        p = self.root / path
        p.parent.mkdir(parents=True, exist_ok=True)
        p.write_text(value, encoding="utf-8")
        return p

    def invoke(self, *args, code=0):
        r = subprocess.run([sys.executable, "-B", str(RUN), *args], cwd=self.root,
                           capture_output=True, text=True)
        self.assertEqual(r.returncode, code, r.stdout + r.stderr)
        return r.stdout + r.stderr if code else r.stdout

    def test_read_only_and_plan_do_not_launch_checks(self):
        for intent in ("explain", "design"):
            self.invoke("--intent", intent, "--run", code=2)
        self.invoke()
        self.assertFalse((self.root / "log").exists())
        self.assertFalse((self.root / ".git/ai-delivery.json").exists())

    def test_explicit_review_and_local_boundaries(self):
        head = self.git("rev-parse", "HEAD")
        for args, outcome in [
            ([], "verified"),
            (["--intent", "fix", "--through", "commit"], "commit-ready"),
            (["--intent", "feature", "--through", "commit"], "review-permission"),
            (["--intent", "feature", "--through", "merge", "--review"], "review-ready"),
        ]:
            text = self.invoke("--run", *args)
            self.assertIn("NEXT " + outcome, text)
        self.assertEqual(head, self.git("rev-parse", "HEAD"))
        self.assertEqual(head, self.git("rev-parse", "main"))
        self.assertEqual(self.git("diff", "--cached"), b"")

    def test_failure_retry_and_source_change(self):
        flag = self.write("fail", "yes")
        self.invoke("--run", code=17)
        flag.unlink()
        self.invoke("--resume")
        log = self.root / "log"
        self.assertEqual(log.read_text().count("check_privacy.sh"), 1)
        self.assertEqual(log.read_text().count("/check.sh"), 2)
        self.write("lib/new.dart", "different\n")
        self.invoke("--resume")
        self.assertEqual(log.read_text().count("check_privacy.sh"), 2)
        self.assertEqual(log.read_text().count("/check.sh"), 3)
        self.assertNotIn("different", (self.root / ".git/ai-delivery.json").read_text())

    def test_changes_during_checks_do_not_pass(self):
        self.write("mutate", "yes")
        self.assertIn("NEXT changed", self.invoke("--run", code=3))

    def test_approval_is_never_reused_and_bad_state_is_not_success(self):
        self.invoke("--run", "--intent", "feature", "--through", "commit", "--review")
        state = self.root / ".git/ai-delivery.json"
        self.assertNotIn("review-ready", state.read_text())
        state.write_text("not json")
        self.assertIn("NEXT review-permission",
                      self.invoke("--resume", "--intent", "feature", "--through", "commit"))
        self.assertEqual((self.root / "log").read_text().count("/check.sh"), 2)

    def test_summary_tracks_failure_and_invalidates_after_edit(self):
        self.write("fail", "yes")
        self.invoke("--run", code=17)
        summary = json.loads(self.invoke("--summary"))
        self.assertEqual(summary["status"], "failed")
        self.assertEqual(summary["exit_code"], 17)
        self.assertEqual(summary["remaining"], ["./scripts/check.sh"])
        self.assertEqual(len(summary["passed"]), 4)
        self.write("lib/new.dart", "new content")
        self.assertEqual(json.loads(self.invoke("--summary"))["status"], "stale")
        self.assertEqual((self.root / "log").read_text().count("/check.sh"), 1)

    def test_target_movement_requires_fresh_evidence(self):
        self.invoke("--run")
        self.git("switch", "-q", "main")
        self.write("docs/note.md", "target moved")
        self.git("commit", "-qam", "target moved")
        self.git("switch", "-q", "feature")
        self.assertEqual(json.loads(self.invoke("--summary"))["status"], "stale")
        self.invoke("--resume")
        self.assertEqual((self.root / "log").read_text().count("/check.sh"), 2)
        self.assertEqual(json.loads(self.invoke("--summary"))["remaining"], [])

    def test_read_only_dry_run_names_its_stop(self):
        self.assertIn("NEXT explain", self.invoke("--intent", "explain"))
        self.assertIn("NEXT design", self.invoke("--intent", "design"))
        self.assertFalse((self.root / "log").exists())

    def test_deployment_needs_explicit_execution(self):
        self.write("Dockerfile", "FROM scratch\n")
        self.assertIn("NEXT image-pending", self.invoke("--run", code=4))

    def test_strategy_machine_modes_cannot_replay_passing_checks_without_a_record(self):
        self.invoke("--run")
        before = (self.root / "log").read_bytes()
        for flag in ("--summary", "--json"):
            with self.subTest(flag=flag):
                args = [sys.executable, "-B", str(RUN), "--intent", "strategy", flag]
                r = subprocess.run(args, cwd=self.root, capture_output=True, text=True)
                self.assertEqual(r.returncode, 2, r.stdout)
                self.assertIn("--decision", r.stderr)
                blocked = json.loads(r.stdout)
                self.assertEqual(blocked["decision_structure"], "missing")
                self.assertEqual(blocked["status"], "blocked")
                self.assertNotIn("passed", blocked)
                sample = RUN.parent.parent / ".agents/skills/qinghui-product-planning/references/decision.example.json"
                result = json.loads(self.invoke("--intent", "strategy", flag, "--decision", str(sample)))
                self.assertEqual(result["decision_structure"], "compared")
                self.assertIn("passed" if flag == "--summary" else "checks", result)
        self.assertEqual((self.root / "log").read_bytes(), before)
        self.assertEqual(json.loads(self.invoke("--summary"))["status"], "passed")

    def test_resume_cannot_bypass_a_missing_route_comparison(self):
        self.invoke("--run")
        self.write("docs/premise.json", json.dumps({"mode": "open", "goal": "test"}))
        output = self.invoke("--resume", "--intent", "strategy",
                             "--decision", "docs/premise.json", code=2)
        self.assertIn("proposal", output)
        self.assertEqual((self.root / "log").read_text().count("check_privacy.sh"), 1)

    def test_empty_work_does_not_claim_delivery(self):
        (self.root / "lib/new.dart").unlink()
        self.assertIn("NEXT empty", self.invoke("--run", "--through", "commit"))

    def test_overlap_and_intent_are_visible(self):
        self.git("switch", "-q", "main")
        self.write("docs/note.md", "main moved\n")
        self.git("commit", "-qam", "main")
        self.git("switch", "-q", "feature")
        self.write("docs/note.md", "our note\n")
        self.assertEqual(json.loads(self.invoke("--json"))["overlap"], ["docs/note.md"])
        self.assertIn("NEXT integrate", self.invoke("--run", "--through", "merge", "--intent", "fix"))


if __name__ == "__main__":
    unittest.main()
