"""Finds a person's coming events in Kevin Calendar, for "take me to the dentist"
and "when do I have to leave?".

It asks with the person's own login, so they get only what their calendars show
them. Nothing of an event is kept or logged.
"""

import dataclasses
import datetime
import http.client
import json
import urllib.error
import urllib.parse
import urllib.request

from kevinmaps.api.auth import check_service_url
from kevinmaps.logjson import log

REQUEST_TIMEOUT_SECONDS = 10
MAX_ANSWER_BYTES = 1024 * 1024
DAYS_AHEAD = 7


@dataclasses.dataclass
class CalendarEvent:
    """An event that says where it is."""

    title: str
    # What somebody wrote, like "Oak Dental, 12 Main St".
    location: str
    # A UTC time like "2026-12-30T21:00:00Z", or only the day when it is all day.
    start: str


class HomeCalendar:
    """Asks Kevin Calendar at one address."""

    def __init__(self, calendar_url, open_url):
        check_service_url(calendar_url, "KEVINMAPS_CALENDAR_URL")
        self._url = calendar_url.rstrip("/")
        self._open_url = open_url

    def find_coming(self, words, token):
        """Returns the coming events with these words, the next one first.

        Without an answer it returns none: the map can still have the place."""
        return self._load_events("/v1/search?" + urllib.parse.urlencode({"q": words}), "upcoming", token)

    def list_coming(self, token):
        """Returns the events of the next days that did not start yet, the next one
        first. An event for the whole day has no time, so it is left out."""
        now = datetime.datetime.now(datetime.UTC)
        # A day more on each side, because the calendar's days are in the person's zone.
        first_day = (now - datetime.timedelta(days=1)).date().isoformat()
        day_after = (now + datetime.timedelta(days=DAYS_AHEAD + 1)).date().isoformat()
        query = urllib.parse.urlencode({"from": first_day, "to": day_after})
        events = self._load_events("/v1/instances?" + query, "instances", token)
        now_text = now.strftime("%Y-%m-%dT%H:%M:%SZ")
        return [event for event in events if "T" in event.start and event.start > now_text]

    def _load_events(self, path, list_name, token):
        """Returns the events of one answer that somebody can travel to."""
        request = urllib.request.Request(self._url + path, headers={"Authorization": "Bearer " + token})
        try:
            with self._open_url(request, timeout=REQUEST_TIMEOUT_SECONDS) as response:
                return read_events(json.loads(response.read(MAX_ANSWER_BYTES))[list_name])
        except urllib.error.HTTPError as error:
            error.close()
            log("calendar_failed", status=error.code)
        # The last three are an answer of another shape.
        except (OSError, http.client.HTTPException, ValueError, KeyError, TypeError, AttributeError) as error:
            log("calendar_failed", error=type(error).__name__)
        return []


def read_events(items):
    """Returns the events that somebody can travel to."""
    events = []
    for item in items:
        location = item["location"].strip()
        is_link = "://" in location
        if location and not is_link and item["status"] != "cancelled":
            events.append(CalendarEvent(item["title"], location, item["start"]))
    return events
