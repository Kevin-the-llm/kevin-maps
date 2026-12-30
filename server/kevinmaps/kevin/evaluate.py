"""Tries Kevin's prompt on the real model, with the sentences of eval_set.json.

Run it where the service runs, with its settings in the environment:

    python -m kevinmaps.kevin.evaluate

A changed prompt ships only when 90 % of the sentences are right. They are made
up, so their words may be printed.
"""

import json
import os
import sys
from pathlib import Path

from kevinmaps.kevin import KevinBusy
from kevinmaps.main import make_kevin
from kevinmaps.search.words import search_words

EVAL_SET = Path(__file__).parent / "eval_set.json"
PASS_MARK = 0.9


def is_right(field, expected, actual):
    """Tells whether the form holds what the sentence asks for."""
    if field == "what":
        # The search looks for every word of it, so one word too many finds nothing.
        return search_words(actual) == search_words(expected)
    if field == "to" and expected:
        # The person's own words, so having the right ones in them is enough.
        return expected in actual
    return actual == expected


def find_problems(expected, wish):
    """Lists the fields that are wrong."""
    problems = []
    for field, words in expected.items():
        actual = wish[field].lower()
        if not is_right(field, words, actual):
            problems.append(f"{field} is {actual!r}")
    return problems


def evaluate(kevin, cases, say=print):
    """Tries every sentence. Returns whether the prompt may ship."""
    right = 0
    for case in cases:
        try:
            problems = find_problems(case["expect"], kevin.read_sentence(case["sentence"]))
        except KevinBusy as error:
            problems = [f"no answer: {error}"]
        if problems:
            say(f"{case['sentence']}: {', '.join(problems)}")
        else:
            right += 1
    say(f"{right} of {len(cases)} are right.")
    return right >= PASS_MARK * len(cases)


def main():
    """Ends with 1 when the prompt may not ship."""
    kevin = make_kevin(os.environ)
    if kevin is None:
        sys.exit("Kevin has no login: set KEVINMAPS_LIBRECHAT_EMAIL and KEVINMAPS_LIBRECHAT_PASSWORD.")
    cases = json.loads(EVAL_SET.read_text(encoding="utf-8"))
    if not evaluate(kevin, cases):
        sys.exit(1)


if __name__ == "__main__":
    main()
