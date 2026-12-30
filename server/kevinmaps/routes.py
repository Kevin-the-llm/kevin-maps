"""Directions, asked of the home's own Valhalla.

Valhalla works out the ways between stops from OpenStreetMap roads. This service
is the only one that asks it, so that every request is checked and signed in.
"""

import http.client
import json
import urllib.error
import urllib.request

from .api.auth import check_service_url
from .logjson import log

REQUEST_TIMEOUT_SECONDS = 30
MAX_ANSWER_BYTES = 32 * 1024 * 1024
OTHER_WAYS = 2

# What the app calls each way to travel, and what Valhalla calls it.
COSTINGS = {"drive": "auto", "walk": "pedestrian", "cycle": "bicycle"}


class NoRoute(Exception):
    """No road on this map connects the stops."""


class RoutesDown(Exception):
    """Valhalla did not answer, or its answer makes no sense."""


def route_question(stops, mode):
    """Writes the question for Valhalla. Stops are (latitude, longitude)."""
    locations = [{"lat": latitude, "lon": longitude} for latitude, longitude in stops]
    question = {
        "locations": locations,
        "costing": COSTINGS[mode],
        "units": "miles",
        "language": "en-US",
        # The format that the phone's navigation reads, with its spoken words.
        "format": "osrm",
        "shape_format": "polyline6",
        "banner_instructions": True,
        "voice_instructions": True,
    }
    # Valhalla only knows other ways for a trip without a stop between.
    if len(stops) == 2:
        question["alternates"] = OTHER_WAYS
    return question


class ValhallaRoutes:
    """Asks Valhalla at one address."""

    def __init__(self, routes_url, open_url):
        check_service_url(routes_url, "KEVINMAPS_ROUTES_URL")
        self._route_url = routes_url.rstrip("/") + "/route"
        self._open_url = open_url

    def find(self, stops, mode):
        """Returns the routes, the best one first."""
        answer = self._ask(route_question(stops, mode))
        routes = answer.get("routes") if isinstance(answer, dict) else None
        if not isinstance(routes, list) or not routes:
            log("routes_failed", error="no routes in the answer")
            raise RoutesDown()
        return routes

    def _ask(self, question):
        """Sends the question, and returns the answer's JSON."""
        request = urllib.request.Request(
            self._route_url, data=json.dumps(question).encode(),
            headers={"Content-Type": "application/json"})
        try:
            with self._open_url(request, timeout=REQUEST_TIMEOUT_SECONDS) as response:
                return json.loads(response.read(MAX_ANSWER_BYTES))
        except urllib.error.HTTPError as error:
            error.close()
            # The question is always well formed, so 400 is about the stops.
            if error.code == 400:
                raise NoRoute() from None
            log("routes_failed", status=error.code)
            raise RoutesDown() from None
        except (OSError, http.client.HTTPException, ValueError) as error:
            # Only the kind: the error's words could hold a part of the trip.
            log("routes_failed", error=type(error).__name__)
            raise RoutesDown() from None
