import tempfile
import unittest
from pathlib import Path

from check_ui_presentations import verify


class WiringRegression(unittest.TestCase):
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
