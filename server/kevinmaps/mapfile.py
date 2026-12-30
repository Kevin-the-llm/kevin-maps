"""The map file: every tile of the map, in one SQLite file.

A tile is a square of the map at one zoom. Its content is a gzipped vector tile,
the way the phone and the browser read it.
"""

import sqlite3

SCHEMA = """
CREATE TABLE tiles (
    zoom INTEGER NOT NULL,
    x INTEGER NOT NULL,
    y INTEGER NOT NULL,
    content BLOB NOT NULL,
    PRIMARY KEY (zoom, x, y)
);
"""


def create_map_file(path):
    """Opens a new, empty map file."""
    connection = sqlite3.connect(path)
    connection.execute("PRAGMA journal_mode = OFF")
    connection.execute("PRAGMA synchronous = OFF")
    connection.executescript(SCHEMA)
    return connection


def add_tile(connection, zoom, x, y, content):
    """Adds one tile."""
    connection.execute("INSERT INTO tiles VALUES (?, ?, ?, ?)", (zoom, x, y, content))


def finish_map_file(connection):
    """Saves and closes the file."""
    connection.commit()
    connection.close()


def open_map_file(path):
    """Opens the map file for reading only."""
    return sqlite3.connect(f"file:{path}?mode=ro", uri=True)


def read_tile(connection, zoom, x, y):
    """Returns a tile's content, or None where the map has nothing."""
    row = connection.execute(
        "SELECT content FROM tiles WHERE zoom = ? AND x = ? AND y = ?", (zoom, x, y)
    ).fetchone()
    return row[0] if row else None
