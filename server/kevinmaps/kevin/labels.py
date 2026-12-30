"""Reads Kevin's answers, which are lines like "WHAT: coffee shop"."""

import unicodedata

LONGEST_WORDS = 200


def one_line(text):
    """Returns a text on one line, without hidden marks. It can't close the
    prompt's <sentence>."""
    characters = []
    for character in text:
        is_hidden = unicodedata.category(character) in ("Cc", "Cf", "Zl", "Zp")
        characters.append(" " if is_hidden else character)
    line = " ".join("".join(characters).split())
    return line.replace("<", "‹").replace(">", "›")


def read_labels(answer, labels):
    """Returns the words behind each of the labels. "none" is the same as no words."""
    parts = {}
    for line in answer.splitlines():
        label, colon, value = line.replace("**", "").partition(":")
        label = label.strip().upper()
        if not colon or label not in labels or label in parts:
            continue
        value = one_line(value).strip("\"“”").rstrip(".")
        parts[label] = "" if value.lower() == "none" else value[:LONGEST_WORDS]
    return parts
