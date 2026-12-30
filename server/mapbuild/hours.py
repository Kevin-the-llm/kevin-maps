"""Reads OpenStreetMap's opening hours, like "Mo-Fr 08:00-17:00; Sa 09:00-12:00".

It knows only the simple kind, which almost every place has. Wrong hours are
worse than none, so anything else means that nobody knows them.
"""

import re

DAYS = ["Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"]
MINUTES_A_DAY = 24 * 60

DAY = "(?:Mo|Tu|We|Th|Fr|Sa|Su)"
DAY_LIST = rf"{DAY}(?:\s*-\s*{DAY})?(?:\s*,\s*{DAY}(?:\s*-\s*{DAY})?)*"
SPAN = r"\d{1,2}:\d\d\s*-\s*\d{1,2}:\d\d"
SPAN_LIST = rf"{SPAN}(?:\s*,\s*{SPAN})*"
RULE = re.compile(rf"\s*(?P<days>{DAY_LIST})?\s*:?\s*(?P<hours>{SPAN_LIST}|24/7|off|closed)\s*(?P<end>[;,]|$)")
# Public holidays, like "PH off" or "Dec 25 off". The app says that they can differ.
# A dash is a season, which is no holiday.
MONTH = "(?:Jan|Feb|Mar|Apr|May|Jun|Jul|Aug|Sep|Oct|Nov|Dec)"
HOLIDAY = re.compile(rf"\s*(PH|{MONTH}\s+[^;:,-]+?):?\s+(off|closed)\s*(?P<end>[;,]|$)")


def list_days(text):
    """Returns the numbers of the days in a text like "Mo-We, Fr". Monday is 0."""
    if not text:
        return list(range(7))
    days = []
    for part in text.split(","):
        first, _dash, last = part.partition("-")
        day = DAYS.index(first.strip())
        last_day = DAYS.index(last.strip()) if last else day
        days.append(day)
        while day != last_day:
            day = (day + 1) % 7
            days.append(day)
    return days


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


def read_hours(text):
    """Returns a list of open times for each day from Monday, or None when the
    text is of another kind."""
    week = [[] for _day in DAYS]
    position = 0
    adds_to_day = False
    while position < len(text):
        holiday = HOLIDAY.match(text, position)
        if holiday:
            adds_to_day = holiday["end"] == ","
            position = holiday.end()
            continue
        rule = RULE.match(text, position)
        if rule is None:
            return None
        for day in list_days(rule["days"]):
            spans = list_spans(rule["hours"])
            # After ";" a rule replaces what the day had, and after "," it adds.
            week[day] = week[day] + spans if adds_to_day else spans
        adds_to_day = rule["end"] == ","
        position = rule.end()
    is_never_open = not any(week)
    return None if is_never_open else week
