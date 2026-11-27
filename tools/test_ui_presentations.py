import tempfile
import unittest
from pathlib import Path

from check_ui_presentations import DUPLICATE_MASK, unbound_content_builders, verify


class WiringRegression(unittest.TestCase):
    def test_same_file_can_only_mount_one_external_detail(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            main = root / 'app/src/main'
            main.mkdir(parents=True)
            (main / 'Shell.kt').write_text('fun Shell() { Detail(eventA) }\nfun Search() { Detail(eventB) }')
            contract = {'scenes': {}, 'additional': {}, 'presentations': {},
                        'owners': {'android': {'Detail': ['main/Shell.kt']}},
                        'singleInstances': {'android': ['Detail']}}
            self.assertTrue(any('实际 2' in error for error in verify(root, 'android', {'scenes': {}}, contract)))

    def test_custom_builder_uses_callers_state(self):
        declaration = '@Builder\ncard() { this.fields() }\n'
        self.assertEqual(unbound_content_builders(declaration + 'Frame({ panel: this.card })'), ['card'])
        self.assertEqual(unbound_content_builders(declaration + 'Frame({ panel: () => { this.card() } })'), [])
        self.assertEqual(unbound_content_builders(declaration + 'Notice({ body: this.message })'), [])

    def test_manually_painting_a_second_modal_mask(self):
        sibling = 'Column().width("100%").backgroundColor(qhColors(this.dark).scrim)'
        self.assertIsNotNone(DUPLICATE_MASK.search(sibling + '\n.onClick(() => { this.close(); })\nQhDatePickerDialog({'))
        self.assertIsNone(DUPLICATE_MASK.search(sibling + '\nBottomSheetContent({'))

    def test_android_native_windows_resolve_explicit_imports_and_aliases(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            main = root / 'app/src/main'
            main.mkdir(parents=True)
            alert = 'androidx.compose.material3.AlertDialog'
            dialog = 'androidx.compose.ui.window.Dialog'
            (main / 'Host.kt').write_text(f'import {alert}\nfun Host() {{ AlertDialog() }}')
            (main / 'Picker.kt').write_text(f'import {dialog}\nfun Picker() {{ Dialog() }}')
            (main / 'Aliased.kt').write_text('import com.qinghui.tasks.design.QhAlertDialog as AlertDialog\n'
                                             'import androidx.compose.material3.*\n'
                                             'fun Aliased() { AlertDialog() }')
            (main / 'Appearance.kt').write_text('enum class Layout { Dialog("inline") }\n'
                                                f'// import {dialog}\nval example = "{alert}()"')
            contract = {'scenes': {}, 'additional': {}, 'presentations': {}, 'owners': {'android': {}},
                        'androidNativeWindowOwners': {alert: ['main/Host.kt'], dialog: ['main/Picker.kt']}}
            self.assertEqual(verify(root, 'android', {'scenes': {}}, contract), [])
            (main / 'Native.kt').write_text(f'import {alert} as MaterialAlert\nfun Native() {{ MaterialAlert() }}')
            (main / 'Qualified.kt').write_text(f'fun Qualified() {{ {dialog}() }}')
            (main / 'Wildcard.kt').write_text('import androidx.compose.ui.window.*\nfun Wildcard() { Dialog() }')
            errors = verify(root, 'android', {'scenes': {}}, contract)
            self.assertEqual(len(errors), 2)
            self.assertIn('main/Native.kt', errors[0])
            self.assertIn('main/Qualified.kt', errors[1])
            self.assertIn('main/Wildcard.kt', errors[1])

    def test_new_scene_missing_production_calls_and_duplicate_host(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            main = root / 'app/src/main'
            main.mkdir(parents=True)
            (main / 'Host.kt').write_text('fun Content() { Detail() }')
            catalog = {'scenes': {'search': {}}}
            contract = {'presentations': {'dialog': {}}, 'additional': {},
                        'scenes': {'search': {'presentation': 'dialog', 'android': ['main/Host.kt', 'Detail']}},
                        'owners': {'android': {'Detail': ['main/Host.kt']}}}
            self.assertEqual(verify(root, 'android', catalog, contract), [])
            (main / 'List.kt').write_text('fun ListPage() { Detail() }')
            self.assertTrue(any('宿主' in e for e in verify(root, 'android', catalog, contract)))
            catalog['scenes']['newPage'] = {}
            self.assertTrue(any('场景' in e for e in verify(root, 'android', catalog, contract)))
            contract['scenes']['search']['android'][1] = 'Content'
            self.assertTrue(any('没有调用' in e for e in verify(root, 'android', catalog, contract)))


if __name__ == '__main__':
    unittest.main()
