import json
import struct
import tempfile
import unittest
from pathlib import Path

from check_ui_actions import block, function_body, locations, tokens
from generate_ui_interactions import verify, outputs
from ui_journeys import compare, load, scene_brief


DESIGN = Path(__file__).resolve().parents[1] / "design"
ROOT = Path(__file__).resolve().parents[1]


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

    def test_visual_comparison_checks_appearance_and_captured_size(self):
        brief = {"scene": "date", "checkpoints": ["source"]}
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            (root / "view.json").write_text("{}")
            paths = (root / "android.json", root / "harmony.json")
            reports = []
            for path in paths:
                capture = path.with_suffix(".png")
                capture.write_bytes(b"\x89PNG\r\n\x1a\n\x00\x00\x00\rIHDR" + struct.pack(">II", 1170, 2532))
                reports.append({
                    "scene": "date", "platform": path.stem, "fixture": "same/standard/light",
                    "commit": "test", "build": "test", "device": "test",
                    "appearance": {"theme": "light", "fontScale": 1.0, "viewportDp": [390, 844], "framePx": [1170, 2532]},
                    "observations": {"source": {"value": "11/26", "artifact": "view.json", "image": capture.name}},
                })

            def write_reports():
                for path, report in zip(paths, reports):
                    path.write_text(json.dumps(report))

            write_reports()
            self.assertEqual([], compare(brief, *paths, visual=True))
            reports[1]["appearance"]["theme"] = "dark"
            write_reports()
            with self.assertRaisesRegex(ValueError, "实测主题"):
                compare(brief, *paths, visual=True)
            self.assertEqual([], compare(brief, *paths))
            reports[1]["appearance"]["theme"] = "light"
            reports[1]["appearance"]["framePx"] = [1080, 2400]
            write_reports()
            with self.assertRaisesRegex(ValueError, "截图尺寸"):
                compare(brief, *paths, visual=True)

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

    def test_harmony_bottom_tab_does_not_open_an_implicit_layout_animation(self):
        with tempfile.TemporaryDirectory() as tmp:
            for name, animation in (("implicit", ".animation({ duration: 0 })"), ("local", "")):
                root = Path(tmp) / name
                path = root / "harmony/entry/src/main/ets/components/QhNavigation.ets"
                path.parent.mkdir(parents=True)
                path.write_text("export struct QhBottomBar { item() { QhBottomSelection({})" + animation + " } }")
                errors = [error for error in verify("harmony", root, DESIGN) if "QhBottomBar.item" in error]
                self.assertEqual(bool(animation), bool(errors))
                self.assertTrue(all("禁止触发隐式布局动效" in error for error in errors))

    def test_harmony_shell_uses_the_production_child_navigation_state(self):
        index = (ROOT / "harmony/entry/src/main/ets/pages/Index.ets").read_text()
        self.assertIn("this.childNavigation.showRoute(", index)
        self.assertIn("this.childNavigation.drawerAvailable()", index)
        self.assertIn("this.childNavigation.closeCurrent(pathNames)", index)
        self.assertIn("this.childNavigation.clearRoute();", index)

    def test_harmony_back_routes_to_task_editor_before_popping_a_child_page(self):
        index = ROOT / "harmony/entry/src/main/ets/pages/Index.ets"
        destination_back = block(function_body(index, "Index.pageMap"), ".onBackPressed(() => {")
        self.assertEqual(locations(destination_back, "return this.handleEditorBack() ||"), [0])

        root_back = function_body(index, "Index.onBackPress")
        self.assertEqual(locations(root_back, "if (this.handleEditorBack()) { return true; }"), [0])

    def test_harmony_editor_returns_through_its_own_mounted_modal_layers(self):
        editor = ROOT / "harmony/entry/src/main/ets/pages/TaskEditorPage.ets"
        self.assertTrue(locations(
            tokens(editor.read_text()),
            "@Provider('qhChildNavigation') editorNavigation: ChildNavigation = new ChildNavigation();",
        ))
        system_back = block(function_body(editor, "TaskEditorPage.aboutToAppear"), "this.onBindBack(() => {")
        self.assertEqual(locations(system_back, "if (this.saving || this.closing) { return; }"), [0])
        self.assertTrue(locations(
            system_back, "if (!this.editorNavigation.dismissLayer(this.editorNavigation.route)) { this.back(); }",
        ))

    def test_harmony_scrim_and_ime_have_one_geometry_owner(self):
        root = ROOT / "harmony/entry/src/main/ets"
        index = (root / "pages/Index.ets").read_text()
        chat = (root / "components/AgentPage.ets").read_text()
        self.assertIn("KeyboardAvoidMode.NONE :", index)
        self.assertIn("this.assistantOwnsKeyboardLayout()", index)
        self.assertIn("keyboardHeightPx: this.assistantComposerOwnsKeyboard()", index)
        self.assertIn("keyboardMotionActive: this.keyboardMotionActive", index)
        self.assertIn("window.WindowAnimationCurve.LINEAR", index)
        self.assertIn("window.WindowAnimationCurve.CUBIC_BEZIER", index)
        self.assertIn("window.WindowAnimationCurve.INTERPOLATION_SPRING", index)
        self.assertIn("new AgentKeyboardMotion(", index)
        self.assertIn("new KeyboardMotionFrame(token", index)
        self.assertIn("this.scheduleKeyboardMotionFrame()", index)
        self.assertIn("if (token !== this.keyboardFrameToken)", index)
        self.assertIn("this.keyboardFrameToken += 1", index)
        self.assertIn("motion.resolveReportedTarget(target)", index)
        self.assertIn("Math.max(0, info.endRect.height), info.config, info.animated, 1", index)
        self.assertIn("this.startKeyboardLayout(0, info.config, info.animated, -1)", index)
        self.assertNotIn("curves.interpolatingSpring", index)
        self.assertNotIn("animateKeyboardLayout(", index)
        self.assertIn(".padding({ bottom: this.subPage.length === 0 ? this.keyboardViewportInset() : 0 })", chat)
        self.assertIn(".stackFromEnd(this.followLatest)", chat)
        self.assertIn("this.followLatest && !this.keyboardMotionActive", chat)
        self.assertIn("@Monitor('keyboardMotionActive')", chat)
        self.assertIn("if (!this.keyboardMotionActive) {\n      this.scheduleFollow();", chat)
        self.assertIn("this.scheduleReadingAnchorRestore()", chat)
        self.assertNotIn("this.scheduleFollow();\n          }\n          this.restoreReadingAnchor()", chat)
        self.assertIn("LengthMetrics.vp(this.readingAnchor.extraOffsetVp())", chat)
        self.assertIn("this.captureReadingAnchor(this.lastVisibleStartIndex)", chat)
        self.assertNotIn("this.keyboardVisible && this.activeSection === MainSection.assistant", index)
        self.assertNotIn("if (!this.isEmpty() && this.agentScroller.isAtEnd())", chat)
        self.assertNotIn("this.listViewportHeight = height;\n          this.scheduleFollow();", chat)
        self.assertIn("message.toolRenderKey(this.pendingApprovalCallId())", chat)
        for name in ("QhDialogWindow", "QhModalFrame", "QhMenu", "QhAgentModelMenu", "QhTaskDetailSheet"):
            with self.subTest(host=name):
                host = (root / "components" / (name + ".ets")).read_text()
                self.assertNotIn("QhSystemBarScrim.", host)
                self.assertNotIn("setWindowSystemBarProperties", host)
        system_bars = (root / "theme/QhSystemBarScrim.ets").read_text()
        self.assertIn("setWindowBackgroundColor(colors.surface)", system_bars)
        drawer = (root / "components/QhDrawerHost.ets").read_text()
        mask = drawer.split(".background(qhColors(this.dark).drawerScrim", 1)[1].split(".hitTestBehavior", 1)[0]
        self.assertIn("LayoutSafeAreaEdge.TOP", mask)
        self.assertIn("LayoutSafeAreaEdge.BOTTOM", mask)
        self.assertIn(".opacity(this.progress)", mask)
        dialog = (root / "components/QhDialogWindow.ets").read_text()
        bottom = dialog.split("alignment: DialogAlignment.Bottom,", 1)[1].split("onDidDisappear:", 1)[0]
        self.assertIn("cornerRadius: 0", bottom)
        self.assertIn("height: '100%'", bottom)
        self.assertIn("levelMode: LevelMode.EMBEDDED", bottom)
        self.assertIn("immersiveMode: ImmersiveMode.EXTEND", bottom)
        # A normal class callback does not lower ArkUI component calls.
        host = dialog.split("export class QhDialogWindow", 1)[1]
        self.assertNotIn("QhDialogWindowBody(", host)
        self.assertEqual(host.count("builder: content,"), 3)
        agent = root / "components/AgentPage.ets"
        for panel in ("contextMenuPanel", "approvalPanel"):
            body = function_body(agent, "AgentPage." + panel)
            self.assertEqual(len(locations(body, "QhDialogWindowBody({")), 1)
        dialog_body = dialog.split("struct QhDialogWindowBody", 1)[1].split("export class QhDialogWindow", 1)[0]
        self.assertIn(".hitTestBehavior(HitTestMode.None)", dialog_body)
        modal = (root / "components/QhModalFrame.ets").read_text()
        self.assertNotIn("renderGroup(!this.bottom)", modal)
        self.assertNotIn(".background(", modal)
        backdrop = (root / "components/QhModalBackdrop.ets").read_text()
        self.assertIn("ignoresLayoutSafeAreaEdges: [LayoutSafeAreaEdge.TOP, LayoutSafeAreaEdge.BOTTOM]", backdrop)
        for name in ("QhContextMenu", "AgentApprovalSheet", "QhFormHost"):
            with self.subTest(panel=name):
                panel = (root / "components" / (name + ".ets")).read_text()
                self.assertIn("ignoresLayoutSafeAreaEdges: [LayoutSafeAreaEdge.BOTTOM]", panel)
        task_detail = (root / "components/QhTaskDetailSheet.ets").read_text()
        outer_panel = task_detail.split(".id('task-detail-panel')", 1)[1]
        self.assertNotIn(".clip(true)", outer_panel)
        top_bar = (root / "components/QhNavigation.ets").read_text()
        self.assertIn("ignoresLayoutSafeAreaEdges: [LayoutSafeAreaEdge.TOP]", top_bar)
        self.assertIn("ignoresLayoutSafeAreaEdges: [LayoutSafeAreaEdge.BOTTOM]", top_bar)

    def test_archive_editor_top_and_system_back_share_one_layer(self):
        index = ROOT / "harmony/entry/src/main/ets/pages/Index.ets"
        source = tokens(index.read_text())
        # The board also opens the editor. Only the archive callback proves this route.
        archive_args = block(source, "CompletedArchivePage({")
        self.assertEqual(len(locations(archive_args, "onOpenTask: (task: Task) => { this.openEditor(task); }")), 1)
        editor_args = block(source, "TaskEditorPage({")
        self.assertEqual(len(locations(editor_args, "onBindBack: (handler: () => void) => { this.editorBack = handler; }")), 1)
        destination_back = block(function_body(index, "Index.pageMap"), ".onBackPressed(() => {")
        self.assertEqual(locations(destination_back, "return this.handleEditorBack() ||"), [0])

        editor = ROOT / "harmony/entry/src/main/ets/pages/TaskEditorPage.ets"
        header = function_body(editor, "TaskEditorPage.editorHeader")
        self.assertEqual(len(locations(header, "this.back();")), 1)
        back = function_body(editor, "TaskEditorPage.back")
        self.assertEqual(len(locations(back, "if (this.advancedOpen) { this.toggleAdvanced(false); return; }")), 1)
        self.assertEqual(len(locations(back, "this.requestDismiss();")), 1)

        archive = ROOT / "harmony/entry/src/main/ets/pages/CompletedArchivePage.ets"
        archive_source = archive.read_text()
        self.assertIn("onOpenTask: (task: Task) => void", archive_source)
        self.assertIn("onTap: () => { this.onOpenTask(task); }", archive_source)

    def test_month_display_settings_keep_only_supported_choices(self):
        sources = (
            ROOT / "app/src/main/java/com/qinghui/tasks/AppSettingsScreen.kt",
            ROOT / "harmony/entry/src/main/ets/pages/SettingsPlaceholderPage.ets",
        )
        for path in sources:
            source = path.read_text(encoding="utf-8")
            self.assertIn("每天最多任务", source)
            self.assertIn("标题最多字数", source)
            self.assertNotIn("月视图任务字号", source)
            self.assertNotIn("CalendarTaskTextSize", source)


if __name__ == "__main__":
    unittest.main()
