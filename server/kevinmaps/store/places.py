"""Each person's saved places and recent searches, and the household's names.

The places are one encrypted value per person, so not even their number can be
read from the file.
"""

import contextlib
import datetime
import json
import os
import secrets
import sqlite3
import threading

from cryptography.exceptions import InvalidTag

from kevinmaps.store.crypto import KEY_SETTING, StoreKeyError

MOST_SAVED = 200
MOST_RECENT = 20
# There is only one of each, so a new one replaces the old one.
ONLY_LABELS = ("home", "work")

# Someone whose login is gone must not stay on the others' lists forever.
DAYS_TO_KEEP_A_NAME = 30

KEY_CHECK = "meta:key_check"
NAMES = "meta:names"
LAST_DAYS = "meta:last_days"
SCHEMA = """
CREATE TABLE IF NOT EXISTS people (person TEXT PRIMARY KEY, sealed BLOB NOT NULL);
"""


class TooManyPlaces(Exception):
    """The person has to remove a place before they can save another."""


class PlaceStore:
    """One connection behind a lock, shared by every request's thread."""

    def __init__(self, path, keyring, find_today=datetime.date.today):
        self._keyring = keyring
        self._find_today = find_today
        self._lock = threading.Lock()
        create_private_file(path)
        self._connection = sqlite3.connect(path, check_same_thread=False, isolation_level=None)
        # Wipes what is overwritten, so a removed place is really gone.
        self._connection.execute("PRAGMA secure_delete = ON")
        self._connection.executescript(SCHEMA)
        self._check_key()

    def close(self):
        """Closes the file."""
        self._connection.close()

    def read(self, person_id):
        """Returns the person's lists: "saved" and "recent"."""
        with self._lock:
            return self._load(person_id)

    def save(self, person_id, place):
        """Adds a place, and gives it an id."""
        with self._changing(person_id) as lists:
            kept = []
            for saved in lists["saved"]:
                is_replaced = place["label"] in ONLY_LABELS and saved["label"] == place["label"]
                if not is_replaced:
                    kept.append(saved)
            if len(kept) >= MOST_SAVED:
                raise TooManyPlaces()
            lists["saved"] = [*kept, {**place, "id": secrets.token_hex(8)}]
            return lists

    def remove(self, person_id, place_id):
        """Forgets a saved place. Nothing happens when it is already gone."""
        with self._changing(person_id) as lists:
            lists["saved"] = [saved for saved in lists["saved"] if saved["id"] != place_id]
            return lists

    def add_recent(self, person_id, place):
        """Puts a place on top of the recent searches."""
        with self._changing(person_id) as lists:
            others = [recent for recent in lists["recent"] if recent != place]
            lists["recent"] = [place, *others][:MOST_RECENT]
            return lists

    def clear_recent(self, person_id):
        """Forgets the recent searches."""
        with self._changing(person_id) as lists:
            lists["recent"] = []
            return lists

    def names(self):
        """Returns the names of the people who used the app lately, by person id."""
        with self._lock:
            return self._load_names()

    def remember_name(self, person_id, name):
        """Keeps a person's name, so that others can share a trip with them."""
        with self._lock:
            names = self._load_names()
            last_days = self._load_last_days()
            today = self._find_today().isoformat()
            if names.get(person_id) == name and last_days.get(person_id) == today:
                return
            names[person_id] = name
            last_days[person_id] = today
            kept_days = {kept_id: last_days[kept_id] for kept_id in names}
            self._write(NAMES, json.dumps(names).encode())
            self._write(LAST_DAYS, json.dumps(kept_days).encode())

    def stand_in_id(self, person_id):
        """Returns an id for the app, which doesn't hold the email address."""
        return self._keyring.blind("stand-in", person_id)

    def _load_names(self):
        """Reads and decrypts the names, without those of people who stayed away."""
        content = self._read(NAMES)
        names = {} if content is None else json.loads(content)
        last_days = self._load_last_days()
        oldest_day = self._find_today() - datetime.timedelta(days=DAYS_TO_KEEP_A_NAME)
        recent_names = {}
        for person_id, name in names.items():
            last_day = last_days.get(person_id)
            if last_day is not None and last_day >= oldest_day.isoformat():
                recent_names[person_id] = name
        return recent_names

    def _load_last_days(self):
        """Reads on which day each person last used the app, by person id."""
        content = self._read(LAST_DAYS)
        return {} if content is None else json.loads(content)

    @contextlib.contextmanager
    def _changing(self, person_id):
        """Gives the lists for a change, and writes them after it. An error
        writes nothing."""
        with self._lock:
            lists = self._load(person_id)
            yield lists
            self._write(f"people:{person_id}", json.dumps(lists).encode())

    def _load(self, person_id):
        """Reads and decrypts a person's lists."""
        content = self._read(f"people:{person_id}")
        if content is None:
            return {"saved": [], "recent": []}
        return json.loads(content)

    def _read(self, name):
        """Decrypts one value, or returns None when there is none."""
        row = self._connection.execute(
            "SELECT sealed FROM people WHERE person = ?", (self._keyring.blind("people", name),)
        ).fetchone()
        if row is None:
            return None
        return self._keyring.open(row[0], name)

    def _write(self, name, content):
        """Encrypts one value, and puts it in place of the old one."""
        self._connection.execute(
            "INSERT OR REPLACE INTO people VALUES (?, ?)",
            (self._keyring.blind("people", name), self._keyring.seal(content, name)))

    def _check_key(self):
        """Refuses a key other than the one the store was made with. Without this,
        everybody's places would seem to be gone."""
        row = self._connection.execute("SELECT 1 FROM people LIMIT 1").fetchone()
        if row is None:
            self._write(KEY_CHECK, b"kevinmaps store key check")
            return
        try:
            is_right_key = self._read(KEY_CHECK) is not None
        except InvalidTag:
            is_right_key = False
        if not is_right_key:
            raise StoreKeyError(f"{KEY_SETTING} is not the key this store was made with.")


def create_private_file(path):
    """Makes the file readable by the service only."""
    if not os.path.exists(path):
        os.close(os.open(path, os.O_CREAT | os.O_WRONLY, 0o600))
