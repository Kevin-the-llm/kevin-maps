"""Reads the open times of a day, like "08:00-12:00, 13:00-17:00"."""

MINUTES_A_DAY = 24 * 60

SPAN = r"\d{1,2}:\d\d\s*-\s*\d{1,2}:\d\d"
SPAN_LIST = rf"{SPAN}(?:\s*,\s*{SPAN})*"


def read_minutes(text):
    """Returns the minutes after midnight of a time like "08:30"."""
    hours, minutes = text.strip().split(":")
    return int(hours) * 60 + int(minutes)


def list_spans(text):
    """Returns the open times of a day as [from, to] in minutes. After midnight
    the minutes go on, so 26:00 is 2 o'clock."""
    if text in ("off", "closed"):
        return []
    if text == "24/7":
        return [[0, MINUTES_A_DAY]]
    spans = []
    for part in text.split(","):
        opens, closes = (read_minutes(time) for time in part.split("-"))
        if closes <= opens:
            closes += MINUTES_A_DAY
        spans.append([opens, closes])
    return spans
