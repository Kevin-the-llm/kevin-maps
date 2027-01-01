"""Writes the search file: one SQLite file with places, addresses, towns and their words."""

import sqlite3
from dataclasses import dataclass

from kevinmaps.search.words import joined_words, split_words

STATE_NAMES = {
    "IA": "Iowa",
    "IL": "Illinois",
    "MN": "Minnesota",
    "MO": "Missouri",
    "NE": "Nebraska",
    "SD": "South Dakota",
    "WI": "Wisconsin",
}

# detail=none keeps the word lists small. It rules out phrase searches, which
# the ranking in find.py replaces.
SCHEMA = """
CREATE TABLE places (
    id INTEGER PRIMARY KEY,
    name TEXT NOT NULL,
    category TEXT NOT NULL,
    category_name TEXT NOT NULL,
    address TEXT NOT NULL,
    city TEXT NOT NULL,
    state TEXT NOT NULL,
    postcode TEXT NOT NULL,
    phone TEXT NOT NULL,
    website TEXT NOT NULL,
    confidence REAL NOT NULL,
    latitude REAL NOT NULL,
    longitude REAL NOT NULL,
    hours TEXT NOT NULL
);
CREATE TABLE addresses (
    id INTEGER PRIMARY KEY,
    number TEXT NOT NULL,
    street TEXT NOT NULL,
    city TEXT NOT NULL,
    state TEXT NOT NULL,
    postcode TEXT NOT NULL,
    latitude REAL NOT NULL,
    longitude REAL NOT NULL
);
CREATE TABLE towns (
    id INTEGER PRIMARY KEY,
    name TEXT NOT NULL,
    size_name TEXT NOT NULL,
    state TEXT NOT NULL,
    population INTEGER NOT NULL,
    latitude REAL NOT NULL,
    longitude REAL NOT NULL
);
CREATE VIRTUAL TABLE place_words USING fts5(words, content='', detail=none, columnsize=0);
CREATE VIRTUAL TABLE address_words USING fts5(words, content='', detail=none, columnsize=0);
CREATE VIRTUAL TABLE town_words USING fts5(words, content='', detail=none, columnsize=0);
CREATE VIRTUAL TABLE place_vocabulary USING fts5vocab(place_words, row);
CREATE VIRTUAL TABLE address_vocabulary USING fts5vocab(address_words, row);
"""

# The vocabulary tables are too slow to search for a misspelled word, so the
# words are copied to a table with an index on the first letter and the length.
SPELLING = """
CREATE TABLE spellings (
    word TEXT PRIMARY KEY,
    first_letter TEXT NOT NULL,
    length INTEGER NOT NULL,
    uses INTEGER NOT NULL
) WITHOUT ROWID;
INSERT INTO spellings
SELECT term, substr(term, 1, 1), length(term), sum(doc) FROM (
    SELECT term, doc FROM place_vocabulary
    UNION ALL
    SELECT term, doc FROM address_vocabulary
) GROUP BY term;
CREATE INDEX spellings_by_shape ON spellings (first_letter, length);
"""


@dataclass
class Place:
    """A business, park or other named place. Searches look at the category, and
    people see the category name."""

    name: str
    category: str
    category_name: str
    address: str
    city: str
    state: str
    postcode: str
    phone: str
    website: str
    confidence: float
    latitude: float
    longitude: float
    # Seven lists of [from, to] in minutes as JSON, from Monday on. Empty when
    # nobody knows them.
    hours: str = ""


@dataclass
class Address:
    """One house number on one street."""

    number: str
    street: str
    city: str
    state: str
    postcode: str
    latitude: float
    longitude: float


@dataclass
class Town:
    """A city, town, village or hamlet. The size name is one of these words."""

    name: str
    size_name: str
    state: str
    # Zero when nobody knows it.
    population: int
    latitude: float
    longitude: float


def create_search_file(path):
    """Opens a new, empty search file."""
    connection = sqlite3.connect(path)
    connection.execute("PRAGMA journal_mode = OFF")
    connection.execute("PRAGMA synchronous = OFF")
    connection.executescript(SCHEMA)
    return connection


def word_list(*texts):
    """Joins the plain words of some texts for the word index."""
    words = []
    for text in texts:
        words.extend(split_words(text))
        words.extend(joined_words(text))
    return " ".join(words)


def add_places(connection, places):
    """Adds places and their words."""
    for place in places:
        cursor = connection.execute(
            "INSERT INTO places VALUES (NULL, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
            (
                place.name,
                place.category,
                place.category_name,
                place.address,
                place.city,
                place.state,
                place.postcode,
                place.phone,
                place.website,
                place.confidence,
                place.latitude,
                place.longitude,
                place.hours,
            ),
        )
        state_name = STATE_NAMES.get(place.state, "")
        words = word_list(
            place.name, place.category, place.address, place.city, place.state, state_name, place.postcode
        )
        connection.execute("INSERT INTO place_words (rowid, words) VALUES (?, ?)", (cursor.lastrowid, words))


def add_addresses(connection, addresses):
    """Adds addresses and their words."""
    for address in addresses:
        cursor = connection.execute(
            "INSERT INTO addresses VALUES (NULL, ?, ?, ?, ?, ?, ?, ?)",
            (
                address.number,
                address.street,
                address.city,
                address.state,
                address.postcode,
                address.latitude,
                address.longitude,
            ),
        )
        state_name = STATE_NAMES.get(address.state, "")
        words = word_list(
            address.number, address.street, address.city, address.state, state_name, address.postcode
        )
        connection.execute("INSERT INTO address_words (rowid, words) VALUES (?, ?)", (cursor.lastrowid, words))


def add_towns(connection, towns):
    """Adds towns and their words."""
    for town in towns:
        cursor = connection.execute(
            "INSERT INTO towns VALUES (NULL, ?, ?, ?, ?, ?, ?)",
            (town.name, town.size_name, town.state, town.population, town.latitude, town.longitude),
        )
        words = word_list(town.name, town.state, STATE_NAMES.get(town.state, ""))
        connection.execute("INSERT INTO town_words (rowid, words) VALUES (?, ?)", (cursor.lastrowid, words))


def finish_search_file(connection):
    """Adds the spelling list and the index of spots, and makes the file compact."""
    connection.executescript(SPELLING)
    # With the longitude in it, a strip around the region is read from the index alone.
    connection.execute("CREATE INDEX addresses_by_place ON addresses (latitude, longitude)")
    connection.execute("INSERT INTO place_words (place_words) VALUES ('optimize')")
    connection.execute("INSERT INTO address_words (address_words) VALUES ('optimize')")
    connection.execute("INSERT INTO town_words (town_words) VALUES ('optimize')")
    connection.commit()
    connection.close()
