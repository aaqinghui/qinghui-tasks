import tempfile
import unittest
from pathlib import Path

from check_ui_actions import SOURCE_DIRS, function_body, tokens, verify_actions, verify_backdrop


class ActionWiringTest(unittest.TestCase):
    def verify(self, source, presentation='formDialog', root_kind='formDialog', guards=()):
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
                                         'android': [['Projects.kt#Projects', 'if (save) {', 'QhAlertDialog(']],
                                         'guards': {'android': guards}}}}
            return verify_actions(root, 'android', contract, spec)

    def test_checks_branch_and_alias(self):
        code = 'import app.QhAlertDialog as Modal\nfun Projects() { if (save) { Modal() } }'
        self.assertEqual(self.verify(code), [])
        self.assertTrue(self.verify(code, root_kind='childPage'))
        self.assertTrue(self.verify(code, presentation='childPage', root_kind='childPage'))

    def test_native_window_call_alone_cannot_satisfy_a_declared_failure_guard(self):
        code = 'fun Projects() { if (save) { QhAlertDialog() }; onFailure { showRetry() } }'
        guards = [['Projects.kt#Projects', 'onFailure {', 'showRetry()']]
        self.assertEqual(self.verify(code, guards=guards), [])
        self.assertIn('缺少动作保护', self.verify(code.replace('showRetry()', 'showOther()'), guards=guards)[0])

    def test_blank_tap_and_system_back_are_independent(self):
        android = tokens('QhBottomFormHost(onDismiss = onDismiss, dismissOnBackdrop = false) { Content() }')
        harmony = tokens("QhFormHost({ presentation: 'sheet', dismissOnBackdrop: false, onDismiss: this.close })")
        for platform, source in [('android', android), ('harmony', harmony)]:
            verify_backdrop(platform, source, False)
            with self.assertRaises(ValueError):
                verify_backdrop(platform, source, True)

    def test_android_backdrop_requires_the_public_host(self):
        legacy = tokens('Dialog(onDismissRequest = close) { '
                        'Box(Modifier.fillMaxSize(), contentAlignment = Alignment.BottomCenter) { Content() } }')
        with self.assertRaises(ValueError):
            verify_backdrop('android', legacy, False)

    def test_android_bottom_form_registration_resolves_aliases_and_counts_calls(self):
        with tempfile.TemporaryDirectory() as tmp:
            root = Path(tmp)
            base = root / SOURCE_DIRS['android']
            base.mkdir(parents=True)
            (base / 'Host.kt').write_text('internal fun QhBottomFormHost(dismissOnBackdrop: Boolean) {}')
            declaration = 'import app.QhBottomFormHost as Form\n'
            registered = 'fun Projects() { if (save) { Form(dismissOnBackdrop = false) {} } }\n'
            path = base / 'Projects.kt'
            path.write_text(declaration + registered)
            contract = {'scenes': {'save': {'presentation': 'inputSheet'}}, 'additional': {}}
            action = {'scene': 'save', 'presentation': 'inputSheet', 'dismissOnBackdrop': False,
                      'android': [['Projects.kt#Projects', 'if (save) {',
                                   'QhBottomFormHost(', 'dismissOnBackdrop = false']]}
            spec = {'hosts': {'inputSheet': {'android': ['QhBottomFormHost(']}},
                    'actions': {'save': action, 'anotherOrigin': action}}
            self.assertEqual(verify_actions(root, 'android', contract, spec), [])

            (base / 'Extra.kt').write_text(declaration + 'fun Extra() { Form(dismissOnBackdrop = false) {} }')
            errors = verify_actions(root, 'android', contract, spec)
            self.assertEqual(len(errors), 1)
            self.assertIn('Extra.kt 有未登记用户动作的 QhBottomFormHost', errors[0])

            (base / 'Extra.kt').unlink()
            (base / 'Projects.kt').write_text(declaration + registered +
                                             'fun Extra() { Form(dismissOnBackdrop = false) {} }')
            errors = verify_actions(root, 'android', contract, spec)
            self.assertEqual(len(errors), 1)
            self.assertIn('Projects.kt 有未登记用户动作的 QhBottomFormHost', errors[0])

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
