"""Runs 50 real Iowa searches, so a bad search file never goes into use.

python -m mapbuild.check_searches search.sqlite
"""

import json
import os
import sys
import time

from kevinmaps.search.find import open_search_file, search
from kevinmaps.search.words import split_words

SEARCHES_FILE = os.path.join(os.path.dirname(__file__), "iowa_searches.json")
LEAST_FOUND = 45
RESULTS_CHECKED = 3

CITY_CENTERS = {
    "Ames": (42.0308, -93.6319),
    "Cedar Rapids": (41.9779, -91.6656),
    "Council Bluffs": (41.2619, -95.8608),
    "Davenport": (41.5236, -90.5776),
    "Des Moines": (41.5868, -93.6250),
    "Dubuque": (42.5006, -90.6646),
    "Iowa City": (41.6611, -91.5302),
    "Sioux City": (42.4963, -96.4049),
    "Waterloo": (42.4928, -92.3426),
}


def has_words(text, expected):
    """Says whether a text has all the expected words."""
    return set(split_words(expected)) <= set(split_words(text))


def is_expected(result, expected):
    """Says whether a result is the one that the list expects."""
    if split_words(result.city) != split_words(expected["city"]):
        return False
    for field in ("name", "address", "category_name"):
        if field in expected and not has_words(getattr(result, field), expected[field]):
            return False
    return True


def run_search(connection, expected):
    """Runs one search. Returns whether it worked, its first result and its time."""
    latitude, longitude = CITY_CENTERS[expected["from"]]
    started = time.monotonic()
    results = search(connection, expected["search"], latitude, longitude)
    milliseconds = (time.monotonic() - started) * 1000
    was_found = any(is_expected(result, expected) for result in results[:RESULTS_CHECKED])
    first_result = "nothing"
    if results:
        first_result = f"{results[0].name}, {results[0].address}, {results[0].city}"
    return was_found, first_result, milliseconds


def check(search_file):
    """Prints each miss, and stops when there are too many."""
    connection = open_search_file(search_file)
    with open(SEARCHES_FILE, encoding="utf-8") as file:
        searches = json.load(file)
    found = 0
    slowest = 0
    for expected in searches:
        was_found, first_result, milliseconds = run_search(connection, expected)
        slowest = max(slowest, milliseconds)
        if was_found:
            found += 1
        else:
            print(f"missed: {expected['search']} (first result: {first_result})")
    print(f"{found} of {len(searches)} found in the first {RESULTS_CHECKED}. The slowest took {slowest:.0f} ms.")
    if found < LEAST_FOUND:
        raise SystemExit("Too many searches missed")


def main():
    """Checks the search file that the command line names."""
    check(sys.argv[1])


if __name__ == "__main__":
    main()
