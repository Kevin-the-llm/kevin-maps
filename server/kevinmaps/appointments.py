"""Finds a person's coming events in Kevin Calendar, for "take me to the dentist".

It asks with the person's own login, so they get only what their calendars show
them. Nothing of an event is kept or logged.
"""

import dataclasses
import http.client
import json
import urllib.error
import urllib.parse
import urllib.request

from kevinmaps.api.auth import check_service_url
from kevinmaps.logjson import log

REQUEST_TIMEOUT_SECONDS = 10
MAX_ANSWER_BYTES = 1024 * 1024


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
        self._search_url = calendar_url.rstrip("/") + "/v1/search?"
        self._open_url = open_url

    def find_coming(self, words, token):
        """Returns the coming events with these words, the next one first.

        Without an answer it returns none: the map can still have the place."""
        query = urllib.parse.urlencode({"q": words})
        request = urllib.request.Request(
            self._search_url + query, headers={"Authorization": "Bearer " + token})
        try:
            with self._open_url(request, timeout=REQUEST_TIMEOUT_SECONDS) as response:
                return read_coming_events(json.loads(response.read(MAX_ANSWER_BYTES)))
        except urllib.error.HTTPError as error:
            error.close()
            log("calendar_failed", status=error.code)
        # The last three are an answer of another shape.
        except (OSError, http.client.HTTPException, ValueError, KeyError, TypeError, AttributeError) as error:
            log("calendar_failed", error=type(error).__name__)
        return []


def read_coming_events(answer):
    """Returns the events of an answer that somebody can travel to."""
    events = []
    for item in answer["upcoming"]:
        location = item["location"].strip()
        is_link = "://" in location
        if location and not is_link and item["status"] != "cancelled":
            events.append(CalendarEvent(item["title"], location, item["start"]))
    return events
