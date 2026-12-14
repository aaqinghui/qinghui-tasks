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

    def test_old_category_receipt_cannot_win_on_retry(self):
        source = (Path(__file__).resolve().parents[1] /
                  "harmony/entry/src/main/ets/data/TaskRepository.ets").read_text()
        sql = re.search(r"`(UPDATE categories SET.*?)`", source.split("async acknowledgeCategory(")[1], re.S).group(1)
        db = sqlite3.connect(":memory:")
        self.addCleanup(db.close)
        db.execute("CREATE TABLE categories(id TEXT PRIMARY KEY, name, updated_at, deleted_at, dirty)")
        db.execute("INSERT INTO categories VALUES ('a','edited',11,0,1)")
        db.execute(sql, (10, 10, 12, 12, 10, 0, 12, 'a', 10))
        self.assertEqual(db.execute("SELECT name,updated_at,dirty FROM categories").fetchone(), ("edited", 13, 1))
        db.execute(sql, (13, 13, 14, 14, 13, 0, 14, 'a', 13))
        self.assertEqual(db.execute("SELECT name,updated_at,dirty FROM categories").fetchone(), ("edited", 14, 0))
