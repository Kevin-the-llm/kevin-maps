"""Asks the fetcher for the road events and speeds, and keeps them for a minute."""

import http.client
import json
import threading
import time
import urllib.request

from kevinmaps.api.auth import check_service_url
from kevinmaps.logjson import log
from kevinmaps.traffic.events import read_event
from kevinmaps.traffic.sensors import read_speed

REQUEST_TIMEOUT_SECONDS = 3
MAX_ANSWER_BYTES = 64 * 1024 * 1024
SECONDS_KEPT = 60
# Older news than this says little about the roads now.
MOST_SECONDS_OLD = 60 * 60
# A traffic jam comes and goes faster than roadwork.
MOST_SECONDS_OLD_SPEEDS = 15 * 60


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
        self._speeds = []

    def events(self):
        """Returns the events, or None when nobody knows them now."""
        with self._lock:
            self._ask_when_old()
            return self._events if self._is_newer_than(MOST_SECONDS_OLD) else None

    def speeds(self):
        """Returns how fast cars go now. Empty when nobody knows."""
        with self._lock:
            self._ask_when_old()
            return self._speeds if self._is_newer_than(MOST_SECONDS_OLD_SPEEDS) else []

    def _is_newer_than(self, seconds):
        return self._fetched_at is not None and self._now() - self._fetched_at <= seconds

    def _ask_when_old(self):
        if self._now() - self._asked_at > SECONDS_KEPT:
            self._asked_at = self._now()
            self._ask()

    def _ask(self):
        """Asks the fetcher. Keeps the old events when it doesn't answer."""
        try:
            request = urllib.request.Request(self._url)
            with self._open_url(request, timeout=REQUEST_TIMEOUT_SECONDS) as response:
                answer = json.loads(response.read(MAX_ANSWER_BYTES))
            events = [read_event(fields) for fields in answer["events"]]
            # An older fetcher sends none.
            speeds = [read_speed(fields) for fields in answer.get("speeds", [])]
            self._fetched_at = answer["fetched_at"]
            self._events = events
            self._speeds = speeds
        except (OSError, http.client.HTTPException, ValueError, KeyError, TypeError, AttributeError) as error:
            log("road_news_failed", error=type(error).__name__)
