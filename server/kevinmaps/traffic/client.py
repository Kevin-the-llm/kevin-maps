"""Asks the fetcher for the road events, and keeps them for a minute."""

import http.client
import json
import threading
import time
import urllib.request

from kevinmaps.api.auth import check_service_url
from kevinmaps.logjson import log
from kevinmaps.traffic.events import read_event

REQUEST_TIMEOUT_SECONDS = 3
MAX_ANSWER_BYTES = 64 * 1024 * 1024
SECONDS_KEPT = 60
# Older news than this says little about the roads now.
MOST_SECONDS_OLD = 60 * 60


class RoadNews:
    """The events from the fetcher at one address."""

    def __init__(self, traffic_url, open_url, now=time.time):
        check_service_url(traffic_url, "KEVINMAPS_TRAFFIC_URL")
        self._url = traffic_url
        self._open_url = open_url
        self._now = now
        self._lock = threading.Lock()
        self._asked_at = 0
        self._fetched_at = None
        self._events = []

    def events(self):
        """Returns the events, or None when nobody knows them now."""
        with self._lock:
            if self._now() - self._asked_at > SECONDS_KEPT:
                self._asked_at = self._now()
                self._ask()
            is_known = self._fetched_at is not None
            if not is_known or self._now() - self._fetched_at > MOST_SECONDS_OLD:
                return None
            return self._events

    def _ask(self):
        """Asks the fetcher. Keeps the old events when it doesn't answer."""
        try:
            request = urllib.request.Request(self._url)
            with self._open_url(request, timeout=REQUEST_TIMEOUT_SECONDS) as response:
                answer = json.loads(response.read(MAX_ANSWER_BYTES))
            events = [read_event(fields) for fields in answer["events"]]
            self._fetched_at = answer["fetched_at"]
            self._events = events
        except (OSError, http.client.HTTPException, ValueError, KeyError, TypeError) as error:
            log("road_news_failed", error=type(error).__name__)
