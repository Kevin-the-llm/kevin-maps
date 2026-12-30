"""Finds the place that somebody wrote into an event, like
"Oak Dental, 12 Main St, Suite 3, Ames, IA 50010, USA"."""

import re

from kevinmaps.search.find import search
from kevinmaps.search.words import split_words

COUNTRY = re.compile(r"[\s,]+(usa|u\.s\.a\.|us|united states( of america)?)\s*$", re.IGNORECASE)
# The map knows houses, and no rooms in them.
ROOM = re.compile(
    r"[\s,]+(suite|ste\.?|unit|apt\.?|apartment|room|rm\.?|floor|#)\s*#?\s*[a-z]?-?\d+[a-z]?\b",
    re.IGNORECASE)
# A house number with the street's name behind it.
HOUSE_NUMBER = re.compile(r"\b\d+[a-z]?\s+[a-z0-9]", re.IGNORECASE)


def list_spellings(text):
    """Returns the texts to search for, the most exact first."""
    text = ", ".join(line.strip() for line in text.splitlines() if line.strip())
    text = ROOM.sub("", COUNTRY.sub("", text))
    spellings = [text]
    house = HOUSE_NUMBER.search(text)
    if house and house.start() > 0:
        # The map can have the house and not the name before it.
        spellings.append(text[house.start():])
    return spellings


def is_written_there(result, words):
    """Returns whether the words name this place or its house.

    A search also finds places that only share a word, and a trip must not go
    to one of those."""
    number, *street = split_words(result.address) or [""]
    # "st" and "n" are in too many addresses to tell a street.
    names_street = any(word in words for word in street if len(word) > 2)
    if number[:1].isdigit() and number in words and names_street:
        return True
    return all(word in words for word in split_words(result.name))


def find_written_place(connection, text, latitude, longitude):
    """Returns the place that the text names, or None."""
    for spelling in list_spellings(text):
        words = split_words(spelling)
        for result in search(connection, spelling, latitude, longitude):
            if is_written_there(result, words):
                return result
    return None
