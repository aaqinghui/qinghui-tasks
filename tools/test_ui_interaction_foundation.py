import json
import tempfile
import unittest
from pathlib import Path

from generate_ui_interactions import verify, outputs
from ui_journeys import compare, load, scene_brief


DESIGN = Path(__file__).resolve().parents[1] / "design"


class InteractionFoundationTest(unittest.TestCase):
    def test_journey_inventory_covers_all_registered_scenes(self):
        scenes, actions, flows = load(DESIGN)
        briefs = [scene_brief(scene, scenes, actions, flows) for scene in scenes]
        self.assertEqual(set(scenes), {brief["scene"] for brief in briefs})
        self.assertEqual(set(actions), {key for brief in briefs for key in brief["actions"]})
        self.assertTrue(all("source" in brief["checkpoints"] for brief in briefs))

    def test_device_comparison_fails_when_middle_frames_are_missing(self):
        scenes, actions, flows = load(DESIGN)
        brief = scene_brief("editor", scenes, actions, flows)
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "evidence.json").write_text("{}")
            a, h = (root / key for key in ("android.json", "harmony.json"))
            for platform, path in (("android", a), ("harmony", h)):
                observations = {phase: {"value": phase, "artifact": "evidence.json"} for phase in brief["checkpoints"]}
                if platform == "harmony":
                    observations.pop("entering")
                path.write_text(json.dumps({"scene": "editor", "platform": platform, "fixture": "same", "commit": "test",
                                            "build": "test", "device": "test", "observations": observations}))
            with self.assertRaisesRegex(ValueError, "entering"):
                compare(brief, a, h)

    def test_reports_actual_behavior_difference(self):
        scenes, actions, flows = load(DESIGN)
        brief = scene_brief("calendar", scenes, actions, flows)
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "view.json").write_text("{}")
            a, h = (root / key for key in ("android.json", "harmony.json"))
            for platform, path in (("android", a), ("harmony", h)):
                observations = {
                    phase: {"value": phase, "artifact": "view.json"} for phase in brief["checkpoints"]
                }
                if platform == "harmony":
                    observations["held"]["value"] = "stalled"
                path.write_text(json.dumps({"scene": "calendar", "platform": platform, "fixture": "same", "commit": "test",
                                            "build": "test", "device": "test", "observations": observations}))
            self.assertEqual(["held"], compare(brief, a, h))

    def test_snapshot_drift_and_missing_native_consumers_are_independent_errors(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            for relative, expected in outputs("android", DESIGN).items():
                path = root / relative
                path.parent.mkdir(parents=True, exist_ok=True)
                path.write_text(expected + "// stale")
            errors = verify("android", root, DESIGN)
            self.assertTrue(any("共享交互规则不同" in error for error in errors))
            self.assertTrue(any("QuickDateTimeSheet" in error for error in errors))


if __name__ == "__main__":
    unittest.main()
