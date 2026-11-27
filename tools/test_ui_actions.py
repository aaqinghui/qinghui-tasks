import tempfile
import unittest
from pathlib import Path

from check_ui_actions import SOURCE_DIRS, function_body, tokens, verify_actions, verify_backdrop


class ActionWiringTest(unittest.TestCase):
    def verify(self, source, presentation='formDialog', root_kind='formDialog'):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            base = root / SOURCE_DIRS['android']
            base.mkdir(parents=True)
            (base / 'Projects.kt').write_text(source)
            contract = {'scenes': {'save': {'presentation': root_kind}}, 'additional': {}}
            spec = {'hosts': {'formDialog': {'android': ['QhAlertDialog(']},
                              'childPage': {'android': ['QhChildPageHost(']}},
                    'actions': {'save': {'label': '保存为模板', 'scene': 'save', 'sceneRoot': True,
                                         'presentation': presentation,
                                         'android': [['Projects.kt#Projects', 'if (save) {', 'QhAlertDialog(']]}}}
            return verify_actions(root, 'android', contract, spec)

    def test_checks_branch_and_alias(self):
        code = 'import app.QhAlertDialog as Modal\nfun Projects() { if (save) { Modal() } }'
        self.assertEqual(self.verify(code), [])
        self.assertTrue(self.verify(code, root_kind='childPage'))
        self.assertTrue(self.verify(code, presentation='childPage', root_kind='childPage'))

    def test_blank_tap_and_system_back_are_independent(self):
        android = tokens('Dialog(onDismissRequest = onDismiss) { Box(Modifier.fillMaxSize(), contentAlignment = Alignment.BottomCenter) { Button(onClick = onDismiss) } }')
        harmony = tokens("QhFormHost({ presentation: 'sheet', dismissOnBackdrop: false, onDismiss: this.close })")
        for platform, source in [('android', android), ('harmony', harmony)]:
            verify_backdrop(platform, source, False)
            with self.assertRaises(ValueError):
                verify_backdrop(platform, source, True)

    def test_unrelated_siblings_and_copy_do_not_satisfy_the_action(self):
        code = '''fun Projects() { if (save) { Text("QhAlertDialog(") /* QhAlertDialog() */ }
                   else { QhAlertDialog() } }
                  fun Gallery() { QhAlertDialog() }'''
        self.assertTrue(self.verify(code))

    def test_missing_or_ambiguous_action_scope_fails(self):
        self.assertTrue(self.verify('fun Projects() { QhAlertDialog() }'))
        self.assertTrue(self.verify('fun Projects() { if (save) { QhAlertDialog() }; if (save) { Other() } }'))

    def test_requires_new_form_calls_to_have_a_registered_action(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            pages = root / SOURCE_DIRS['harmony'] / 'pages'
            pages.mkdir(parents=True)
            (pages / 'New.ets').write_text("struct New { build() { QhFormHost({ presentation: 'sheet' }) } }")
            errors = verify_actions(root, 'harmony', {'scenes': {}, 'additional': {}}, {'actions': {}, 'hosts': {}})
            self.assertTrue(any('未登记' in error for error in errors))

    def test_arkui_scopes_ignore_a_regex_containing_escaped_slashes(self):
        with tempfile.TemporaryDirectory() as tmp:
            file = Path(tmp) / 'Demo.ets'
            file.write_text(r"""struct Demo { format() { return name.replace(/^[a-z]+:\/\//i, ''); }
                                 build() { Dialog() } }""")
            self.assertEqual(function_body(file, 'Demo.build'), tokens('Dialog()'))


if __name__ == '__main__':
    unittest.main()
