"""Turns names, addresses and searches into the same plain words."""

import re
import unicodedata

SHORT_FORMS = {
    "avenue": "ave",
    "av": "ave",
    "boulevard": "blvd",
    "circle": "cir",
    "court": "ct",
    "drive": "dr",
    "highway": "hwy",
    "lane": "ln",
    "parkway": "pkwy",
    "place": "pl",
    "road": "rd",
    "saint": "st",
    "square": "sq",
    "street": "st",
    "terrace": "ter",
    "trail": "trl",
    "north": "n",
    "south": "s",
    "east": "e",
    "west": "w",
    "northeast": "ne",
    "northwest": "nw",
    "southeast": "se",
    "southwest": "sw",
    "first": "1st",
    "second": "2nd",
    "third": "3rd",
    "fourth": "4th",
    "fifth": "5th",
    "sixth": "6th",
    "seventh": "7th",
    "eighth": "8th",
    "ninth": "9th",
    "tenth": "10th",
}

# A whole search in one word, and the kind of place that it means. "Gas" alone also
# finds shops for dry ice, and "grocerie" is what the plural rule leaves.
KINDS_IN_ONE_WORD = {
    "gas": ["gas", "station"],
    "fuel": ["gas", "station"],
    "petrol": ["gas", "station"],
    "grocerie": ["grocery"],
}

APOSTROPHES = re.compile("['\u2018\u2019`]")
WORD = re.compile(r"[a-z0-9]+")


def without_accents(text):
    """Turns "Café" into "Cafe"."""
    decomposed = unicodedata.normalize("NFKD", text)
    return "".join(letter for letter in decomposed if not unicodedata.combining(letter))


def plain_word(word):
    """Shortens a street word, or drops a plural "s"."""
    if word in SHORT_FORMS:
        return SHORT_FORMS[word]
    is_plural = len(word) > 3 and word.endswith("s") and not word.endswith("ss")
    if is_plural and word.isalpha():
        return word[:-1]
    return word


def split_words(text):
    """Lists the plain words of a text, in order."""
    lowered = without_accents(text).lower()
    lowered = APOSTROPHES.sub("", lowered)
    lowered = lowered.replace("&", " and ")
    return [plain_word(word) for word in WORD.findall(lowered)]


def search_words(text):
    """Lists the plain words of what somebody typed or said into a search."""
    words = split_words(text)
    if len(words) == 1:
        return KINDS_IN_ONE_WORD.get(words[0], words)
    return words


def joined_words(text):
    """Lists hyphenated words written as one, so "hyvee" finds Hy-Vee."""
    joined = []
    for part in text.split():
        if "-" in part:
            joined.extend(split_words(part.replace("-", "")))
    return joined
