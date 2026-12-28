"""What the home remembers between runs, in SQLite: events, commands and saved state."""
import json
import sqlite3
import time
from pathlib import Path

SCHEMA = """
CREATE TABLE IF NOT EXISTS events (
    id INTEGER PRIMARY KEY, saved_at REAL NOT NULL, time TEXT NOT NULL,
    event TEXT NOT NULL, room TEXT, data TEXT NOT NULL);
CREATE TABLE IF NOT EXISTS commands (
    id INTEGER PRIMARY KEY, saved_at REAL NOT NULL, action TEXT NOT NULL, args TEXT NOT NULL,
    ok INTEGER NOT NULL, error TEXT, milliseconds INTEGER NOT NULL);
CREATE TABLE IF NOT EXISTS state (key TEXT PRIMARY KEY, value TEXT NOT NULL, saved_at REAL NOT NULL);
"""


class Store:
    def __init__(self, path, keep=20000):
        """keep: how many events, and how many commands, to hold on to."""
        if path != ":memory:":
            Path(path).parent.mkdir(parents=True, exist_ok=True)
        self.keep = keep
        self.db = sqlite3.connect(path, isolation_level=None, timeout=5)
        self.db.row_factory = sqlite3.Row
        self.db.execute("PRAGMA journal_mode = WAL")
        self.db.execute("PRAGMA synchronous = NORMAL")
        self.db.executescript(SCHEMA)

    def close(self):
        self.db.close()

    def _trim(self, table, newest):
        self.db.execute(f"DELETE FROM {table} WHERE id <= ?", (newest - self.keep,))

    def add_event(self, event, data, home_time):
        row = self.db.execute(
            "INSERT INTO events (saved_at, time, event, room, data) VALUES (?, ?, ?, ?, ?)",
            (time.time(), home_time, event, data.get("room"), json.dumps(data)))
        self._trim("events", row.lastrowid)

    def events(self, limit, kind=None, room=None):
        """The newest matching events, oldest first."""
        rows = self.db.execute(
            "SELECT time, event, data FROM events WHERE (?1 IS NULL OR event = ?1) AND (?2 IS NULL OR room = ?2) "
            "ORDER BY id DESC LIMIT ?3", (kind, room, limit)).fetchall()
        return [{"time": r["time"], "event": r["event"], "data": json.loads(r["data"])} for r in reversed(rows)]

    def add_command(self, action, args, error, milliseconds):
        row = self.db.execute(
            "INSERT INTO commands (saved_at, action, args, ok, error, milliseconds) VALUES (?, ?, ?, ?, ?, ?)",
            (time.time(), action, json.dumps(args), error is None, error, milliseconds))
        self._trim("commands", row.lastrowid)

    def commands(self, limit):
        """The newest commands, oldest first."""
        rows = self.db.execute("SELECT * FROM commands ORDER BY id DESC LIMIT ?", (limit,)).fetchall()
        return [{"action": r["action"], "args": json.loads(r["args"]), "ok": bool(r["ok"]), "error": r["error"],
                 "milliseconds": r["milliseconds"]} for r in reversed(rows)]

    def save(self, key, value):
        self.db.execute("INSERT OR REPLACE INTO state VALUES (?, ?, ?)", (key, json.dumps(value), time.time()))

    def load(self, key):
        row = self.db.execute("SELECT value FROM state WHERE key = ?", (key,)).fetchone()
        return json.loads(row["value"]) if row else None
