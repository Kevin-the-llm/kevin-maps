"""Lets Kevin read a business's hours out of search results.

The results are strangers' words, so he only fills in a form. Wrong hours are
worse than none: every day must be there, and every time must be in the result.
"""

import dataclasses
import re
import string
from pathlib import Path

from kevinmaps.kevin.labels import one_line, read_labels
from kevinmaps.open_times import MINUTES_A_DAY, SPAN_LIST, list_spans

PROMPT = string.Template((Path(__file__).parent / "hours.txt").read_text(encoding="utf-8").strip())
DAY_LABELS = ("MO", "TU", "WE", "TH", "FR", "SA", "SU")
LABELS = ("RESULT", *DAY_LABELS)
DAY = re.compile(rf"{SPAN_LIST}|closed")
# A time as people write it, like "9", "9:30" or "21:00".
WRITTEN_TIME = re.compile(r"(?<!\d)(\d{1,2})(?::(\d\d))?(?!\d)")
HALF_DAY = 12 * 60


@dataclasses.dataclass
class ReadHours:
    """What Kevin read. week is None when no result says it."""

    week: list | None = None
    url: str = ""


def make_prompt(name, town, results):
    """Returns the question, with each result on a line of its own."""
    lines = []
    for number, result in enumerate(results, start=1):
        lines.append(f"{number}. {one_line(result.title)}: {one_line(result.text)}")
    return PROMPT.substitute(name=one_line(name), town=one_line(town), results="\n".join(lines))


def list_written_times(text):
    """Returns every time in a text, in minutes. "9 pm" and "9 am" are the same
    here, and so are noon and midnight."""
    times = set()
    for hours, minutes in WRITTEN_TIME.findall(text):
        times.add((int(hours) * 60 + int(minutes or 0)) % HALF_DAY)
    if re.search(r"\b(noon|midnight|24 hours)\b", text, re.IGNORECASE):
        times.add(0)
    return times


def is_in_text(week, text):
    """Returns whether the text has every time of the week."""
    written = list_written_times(text)
    for spans in week:
        for opens, closes in spans:
            if opens % HALF_DAY not in written or closes % HALF_DAY not in written:
                return False
    return True


def read_week(parts):
    """Returns the open times of each day, or None when a day is not known."""
    week = []
    for label in DAY_LABELS:
        text = parts.get(label, "").lower()
        if not DAY.fullmatch(text):
            return None
        spans = list_spans(text)
        if any(opens > MINUTES_A_DAY or closes > 2 * MINUTES_A_DAY for opens, closes in spans):
            return None
        week.append(spans)
    is_never_open = not any(week)
    return None if is_never_open else week


def read_form(answer, results):
    """Returns the hours that Kevin found, or None when his answer has another
    form than asked."""
    parts = read_labels(answer, LABELS)
    if "RESULT" not in parts:
        return None
    number = parts["RESULT"]
    if not (number.isascii() and number.isdigit() and 1 <= int(number) <= len(results)):
        return ReadHours()
    result = results[int(number) - 1]
    week = read_week(parts)
    if week is None or not is_in_text(week, f"{result.title} {result.text}"):
        return ReadHours()
    return ReadHours(week, result.url)
