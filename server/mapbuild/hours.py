"""Reads OpenStreetMap's opening hours, like "Mo-Fr 08:00-17:00; Sa 09:00-12:00".

It knows only the simple kind, which almost every place has. Wrong hours are
worse than none, so anything else means that nobody knows them.
"""

import re

from kevinmaps.open_times import SPAN_LIST, list_spans

DAYS = ["Mo", "Tu", "We", "Th", "Fr", "Sa", "Su"]

DAY = "(?:Mo|Tu|We|Th|Fr|Sa|Su)"
DAY_LIST = rf"{DAY}(?:\s*-\s*{DAY})?(?:\s*,\s*{DAY}(?:\s*-\s*{DAY})?)*"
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
