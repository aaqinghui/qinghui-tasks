"""Exercise the actual HarmonyOS upsert against SQLite without a device."""
from pathlib import Path
import re
import sqlite3
import unittest


class FilterReceiptTest(unittest.TestCase):
    def test_late_filter_ack_preserves_local_tombstone(self):
        source = (Path(__file__).resolve().parents[1] /
                  "harmony/entry/src/main/ets/data/TaskRepository.ets").read_text()
        sql = re.search(r"`(INSERT INTO task_filters .*?)`", source, re.S).group(1)
        db = sqlite3.connect(":memory:")
        self.addCleanup(db.close)
        db.execute("CREATE TABLE task_filters(id TEXT PRIMARY KEY, name, criteria_json, version, updated_at, dirty, deleted)")
        db.execute(sql, ("a", "deleted", "{}", 3, 100, 1, 1))
        for version, updated in [(4, 99), (2, 100)]:
            db.execute(sql, ("a", "older", "{}", version, updated, 0, 0))
            self.assertEqual(db.execute("SELECT name, dirty, deleted FROM task_filters").fetchone(),
                             ("deleted", 1, 1))
        db.execute(sql, ("a", "deleted", "{}", 3, 100, 0, 1))
        self.assertEqual(db.execute("SELECT dirty, deleted FROM task_filters").fetchone(), (0, 1))
