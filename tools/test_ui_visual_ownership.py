import tempfile
import unittest
from pathlib import Path

from check_qh_visual_ownership import current_usage, hard_rule_errors


class QhVisualOwnershipTest(unittest.TestCase):
    def test_android_qh_alias_does_not_count_as_native_widget(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            page = root / "app/src/main/java/com/qinghui/tasks/Page.kt"
            page.parent.mkdir(parents=True)
            page.write_text(
                "import com.qinghui.tasks.design.QhButton as Button\n"
                "@Composable fun Page() { Button(onClick = {}) { } }\n",
                encoding="utf-8",
            )
            self.assertEqual({}, current_usage(root)["android"])

    def test_new_android_material_widget_is_reported(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            page = root / "app/src/main/java/com/qinghui/tasks/Page.kt"
            page.parent.mkdir(parents=True)
            page.write_text(
                "import androidx.compose.material3.AlertDialog\n"
                "fun Page() { AlertDialog(onDismissRequest = {}) }\n",
                encoding="utf-8",
            )
            self.assertIn(
                "Page.kt",
                next(iter(current_usage(root)["android"])),
            )

    def test_fully_qualified_android_material_widget_without_an_import_is_reported(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            page = root / "app/src/main/java/com/qinghui/tasks/Page.kt"
            page.parent.mkdir(parents=True)
            page.write_text(
                "fun Page() { androidx.compose.material3.Button(onClick = {}) {} }\n", encoding="utf-8",
            )
            self.assertEqual({"Button": 1}, next(iter(current_usage(root)["android"].values())))

    def test_harmony_visual_literals_cannot_bypass_theme_roles(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            page = root / "harmony/entry/src/main/ets/pages/Page.ets"
            page.parent.mkdir(parents=True)
            page.write_text("build() { Text('标题').fontColor('#FF4433') }\n", encoding="utf-8")
            self.assertTrue(any("主题角色" in error for error in hard_rule_errors(root)))
            page.write_text("build() { Text('标题').fontColor(qhColors(this.dark).ink) }\n", encoding="utf-8")
            self.assertFalse(hard_rule_errors(root))

    def test_loader_must_live_in_qh_spinner(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            page = root / "harmony/entry/src/main/ets/pages/Page.ets"
            page.parent.mkdir(parents=True)
            page.write_text("build() { LoadingProgress() }\n", encoding="utf-8")
            self.assertTrue(any("QhSpinner" in error for error in hard_rule_errors(root)))

    def test_qh_spinner_can_own_native_progress(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            page = root / "harmony/entry/src/main/ets/components/QhSpinner.ets"
            page.parent.mkdir(parents=True)
            page.write_text("build() { LoadingProgress() }\n", encoding="utf-8")
            self.assertFalse(hard_rule_errors(root))

    def test_component_direct_native_widget_is_reported(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            page = root / "harmony/entry/src/main/ets/components/QhBusiness.ets"
            page.parent.mkdir(parents=True)
            page.write_text("build() { Button() { Text('继续') } }\n", encoding="utf-8")
            self.assertIn(
                "QhBusiness.ets",
                next(iter(current_usage(root)["harmony"])),
            )

    def test_primitive_owner_can_wrap_native_input(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            page = root / "harmony/entry/src/main/ets/components/QhPrimitives.ets"
            page.parent.mkdir(parents=True)
            page.write_text("build() { TextInput({ text: '标题' }) }\n", encoding="utf-8")
            self.assertEqual({}, current_usage(root)["harmony"])

    def test_icon_owner_is_the_only_native_image_owner(self):
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            owner = root / "harmony/entry/src/main/ets/components/QhIcon.ets"
            owner.parent.mkdir(parents=True)
            owner.write_text("build() { Image($r('app.media.check')) }\n", encoding="utf-8")
            self.assertEqual({}, current_usage(root)["harmony"])
            page = root / "harmony/entry/src/main/ets/pages/Page.ets"
            page.parent.mkdir(parents=True)
            page.write_text("build() { Image($r('app.media.check')) }\n", encoding="utf-8")
            self.assertIn(
                "Page.ets",
                next(iter(current_usage(root)["harmony"])),
            )


if __name__ == "__main__":
    unittest.main()
