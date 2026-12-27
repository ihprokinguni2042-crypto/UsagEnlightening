# SPDX-License-Identifier: GPL-3.0-only

import json
import os
import sqlite3
import subprocess
import tempfile
import unittest
from contextlib import closing
from pathlib import Path

BINARY = Path(__file__).resolve().parents[1] / "target/debug/usagenlightening"


class OpenCodeWalTests(unittest.TestCase):
    def test_refresh_reads_committed_wal_without_changing_database_pages(self):
        with tempfile.TemporaryDirectory(prefix="usage-wal-") as fixture:
            root = Path(fixture)
            source = root / ".local/share/opencode"
            source.mkdir(parents=True)
            database = source / "opencode.db"
            with closing(sqlite3.connect(database)) as connection:
                connection.execute("PRAGMA journal_mode=WAL")
                connection.execute("PRAGMA wal_autocheckpoint=0")
                connection.execute("CREATE TABLE message (id TEXT, data TEXT)")
                connection.execute(
                    "CREATE TABLE part (id TEXT, message_id TEXT, time_created INTEGER, data TEXT)"
                )
                connection.execute(
                    "INSERT INTO message VALUES (?, ?)",
                    ("msg_fixture", '{"role":"assistant","modelID":"wal-model"}'),
                )
                connection.execute(
                    "INSERT INTO part VALUES (?, ?, ?, ?)",
                    (
                        "prt_fixture",
                        "msg_fixture",
                        1767614400000,
                        '{"type":"step-finish","tokens":{"input":41,"output":2}}',
                    ),
                )
                connection.commit()

                names = {file.name for file in source.iterdir()}
                self.assertEqual(names, {"opencode.db", "opencode.db-wal", "opencode.db-shm"})
                pages = {
                    name: (source / name).read_bytes() for name in ("opencode.db", "opencode.db-wal")
                }
                environment = os.environ.copy()
                environment.pop("USAGENLIGHTENING_DISABLE_DISCOVERY", None)
                environment.update(USAGENLIGHTENING_HOME=str(root), USAGENLIGHTENING_DB=":memory:")
                result = subprocess.run(
                    [BINARY, "refresh"],
                    env=environment,
                    capture_output=True,
                    text=True,
                    timeout=10,
                    check=True,
                )

                rows = json.loads(result.stdout)["rows"]
                self.assertEqual(len(rows), 1)
                self.assertEqual(rows[0]["model"], "wal-model")
                self.assertEqual(rows[0]["input"], 41)
                self.assertEqual(rows[0]["output"], 2)
                self.assertEqual(names, {file.name for file in source.iterdir()})
                self.assertEqual(pages, {name: (source / name).read_bytes() for name in pages})
