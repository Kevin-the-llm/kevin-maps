"""Answers a search from the search file, best and nearest first."""

import json
import math
import sqlite3
from dataclasses import asdict, dataclass

from kevinmaps.search.spelling import closest_word
from kevinmaps.search.words import joined_words, search_words, split_words

MOST_CANDIDATES = 2000
KM_PER_DEGREE = 111.32
WORD_TABLES = {"places": "place_words", "addresses": "address_words", "towns": "town_words"}
# People say these between the words that count, like "Target in Ames".
SMALL_WORDS = {"a", "an", "at", "by", "closest", "in", "me", "near", "nearby", "nearest", "of", "on", "the"}


@dataclass
class Result:
    """One line in the list of results."""

    kind: str
    name: str
    category_name: str
    address: str
    city: str
    state: str
    postcode: str
    phone: str
    website: str
    latitude: float
    longitude: float
    distance_km: float
    score: float
    # Seven lists of [from, to] in minutes, from Monday on. None when nobody knows.
    hours: list | None = None

    def as_json(self):
        """Makes the JSON of an answer. The score only matters for the order."""
        fields = asdict(self)
        del fields["score"]
        fields["distance_km"] = round(self.distance_km, 2)
        return fields


def open_search_file(path):
    """Opens the search file for reading only."""
    connection = sqlite3.connect(f"file:{path}?mode=ro", uri=True)
    connection.row_factory = sqlite3.Row
    return connection


def match_expression(words):
    """Asks for every word. The last may be unfinished, as somebody types it."""
    quoted = [f'"{word}"' for word in words]
    if len(words[-1]) > 1:
        # One letter begins far too many words to be worth the wait.
        quoted[-1] = quoted[-1] + "*"
    return " AND ".join(quoted)


def nearest_rows(connection, table, words, latitude, longitude):
    """Reads the rows that have every word, nearest first."""
    word_table = WORD_TABLES[table]
    query = f"""
        SELECT {table}.*,
            (latitude - :latitude) * (latitude - :latitude)
            + (longitude - :longitude) * (longitude - :longitude) * :scale * :scale AS square_degrees
        FROM {table}
        WHERE id IN (SELECT rowid FROM {word_table} WHERE {word_table} MATCH :match)
        ORDER BY square_degrees
        LIMIT :most
    """
    values = {
        "latitude": latitude,
        "longitude": longitude,
        "scale": math.cos(math.radians(latitude)),
        "match": match_expression(words),
        "most": MOST_CANDIDATES,
    }
    return connection.execute(query, values).fetchall()


def distance_km(row):
    """The distance in a straight line, good enough within a few states."""
    return math.sqrt(row["square_degrees"]) * KM_PER_DEGREE


def distance_cost(kilometers):
    """Each doubling of the distance costs the same, so far-off places still show."""
    return 0.3 * math.log2(1 + kilometers / 3)


def is_kind_of_place(row, words):
    """Says whether somebody asked for a kind of place, like "gas station"."""
    category_words = split_words(row["category"])
    return all(word in category_words for word in words)


def score_place(row, words):
    """Ranks by how well the name fits, then how sure the data is, then how near."""
    if is_kind_of_place(row, words):
        # A station named "Gas Station" is no better than one that isn't.
        return 3.5 + row["confidence"] - distance_cost(distance_km(row))
    name_words = split_words(row["name"]) + joined_words(row["name"])
    words_in_name = [word for word in words if word in name_words]
    if words[-1] not in name_words and any(name_word.startswith(words[-1]) for name_word in name_words):
        words_in_name.append(words[-1])
    search_share = len(words_in_name) / len(words)
    name_share = min(1, len(words_in_name) / len(name_words)) if name_words else 0
    return 2 * search_share + 1.5 * name_share + row["confidence"] - distance_cost(distance_km(row))


def read_hours(row):
    """Returns the hours of a place, or None when nobody knows them."""
    # A map from before there were hours stays in use until the next build.
    has_hours = "hours" in row.keys() and row["hours"]
    return json.loads(row["hours"]) if has_hours else None


def place_result(row, words):
    """Makes the result for a place."""
    return Result(
        kind="place",
        name=row["name"],
        category_name=row["category_name"],
        address=row["address"],
        city=row["city"],
        state=row["state"],
        postcode=row["postcode"],
        phone=row["phone"],
        website=row["website"],
        latitude=row["latitude"],
        longitude=row["longitude"],
        distance_km=distance_km(row),
        score=score_place(row, words),
        hours=read_hours(row),
    )


def score_address(row, words):
    """An address that starts with the number asked for beats every place."""
    number_words = split_words(row["number"])
    score = 2 - distance_cost(distance_km(row))
    if number_words == words[: len(number_words)]:
        score += 4
    return score


def address_result(row, words):
    """Makes the result for an address."""
    address = f"{row['number']} {row['street']}"
    return Result(
        kind="address",
        name=address,
        category_name="",
        address=address,
        city=row["city"],
        state=row["state"],
        postcode=row["postcode"],
        phone="",
        website="",
        latitude=row["latitude"],
        longitude=row["longitude"],
        distance_km=distance_km(row),
        score=score_address(row, words),
    )


def words_in(name, words):
    """Counts the words that a name has. The last may be unfinished."""
    name_words = split_words(name)
    count = 0
    for word in words:
        if word in name_words:
            count += 1
    if words[-1] not in name_words and any(name_word.startswith(words[-1]) for name_word in name_words):
        count += 1
    return count


def score_town(row, words):
    """Ranks a town like a place that is surely there. Everybody knows the big
    ones, so each tenfold of people is worth as much as being near."""
    name_share = min(1, words_in(row["name"], words) / len(split_words(row["name"])))
    size_bonus = 0.6 * math.log10(max(1, row["population"] / 100))
    return 3 + 1.5 * name_share + size_bonus - distance_cost(distance_km(row))


def town_result(row, words):
    """Makes the result for a town."""
    return Result(
        # Every app shows an address without looking for its opening hours.
        kind="address",
        name=row["name"],
        category_name=row["size_name"].capitalize(),
        address=row["name"],
        city="",
        state=row["state"],
        postcode="",
        phone="",
        website="",
        latitude=row["latitude"],
        longitude=row["longitude"],
        distance_km=distance_km(row),
        score=score_town(row, words),
    )


def has_towns(connection):
    """A map from before there were towns stays in use until the next build."""
    query = "SELECT 1 FROM sqlite_master WHERE name = 'towns'"
    return connection.execute(query).fetchone() is not None


def town_results(connection, words, latitude, longitude):
    """Finds the towns whose name has some of the words, and the state the others."""
    results = []
    if not has_towns(connection):
        return results
    for row in nearest_rows(connection, "towns", words, latitude, longitude):
        # "Iowa" alone would find every town of the state.
        if words_in(row["name"], words):
            results.append(town_result(row, words))
    return results


def looks_like_address(words):
    """Only a search with a house number needs the long list of addresses."""
    return len(words) > 1 and words[0][0].isdigit()


def results_for_words(connection, words, latitude, longitude):
    """Finds towns, places, and addresses when the search has a house number."""
    results = town_results(connection, words, latitude, longitude)
    for row in nearest_rows(connection, "places", words, latitude, longitude):
        results.append(place_result(row, words))
    if looks_like_address(words):
        for row in nearest_rows(connection, "addresses", words, latitude, longitude):
            results.append(address_result(row, words))
    results.sort(key=lambda result: result.score, reverse=True)
    return results


def is_known(connection, word, may_be_unfinished):
    """Says whether any place or address has the word."""
    if may_be_unfinished:
        # "{" is the character after "z", so this covers every longer word.
        row = connection.execute(
            "SELECT 1 FROM spellings WHERE word >= ? AND word < ? LIMIT 1", (word, word + "{")
        ).fetchone()
    else:
        row = connection.execute("SELECT 1 FROM spellings WHERE word = ?", (word,)).fetchone()
    return row is not None


def corrected_words(connection, words):
    """Replaces each word that nothing has with the closest one that exists."""
    corrected = []
    for position, word in enumerate(words):
        is_last = position == len(words) - 1
        if is_known(connection, word, may_be_unfinished=is_last):
            corrected.append(word)
        else:
            corrected.append(closest_word(connection, word) or word)
    return corrected


def search(connection, text, latitude, longitude, most_results=10):
    """Finds places and addresses for what somebody typed, seen from a point."""
    words = search_words(text)
    if not words:
        return []
    results = results_for_words(connection, words, latitude, longitude)
    words_that_count = [word for word in words if word not in SMALL_WORDS]
    if not results and words_that_count:
        # Only now, because a name can have them, like "The Other Place".
        words = words_that_count
        results = results_for_words(connection, words, latitude, longitude)
    if not results:
        corrected = corrected_words(connection, words)
        if corrected != words:
            results = results_for_words(connection, corrected, latitude, longitude)
    return results[:most_results]
