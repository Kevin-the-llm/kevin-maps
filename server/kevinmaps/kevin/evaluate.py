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

EVAL_SET = Path(__file__).parent / "eval_set.json"
PASS_MARK = 0.9
# These hold the person's own words, so having the right ones in them is enough.
WORDY_FIELDS = ("what", "to")


def find_problems(expected, wish):
    """Lists the fields that are wrong."""
    problems = []
    for field, words in expected.items():
        actual = wish[field].lower()
        is_right = actual == words
        if field in WORDY_FIELDS and words:
            is_right = words in actual
        if not is_right:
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
