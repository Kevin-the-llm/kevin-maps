"""Directions, asked of the home's own Valhalla.

Valhalla works out the ways between stops from OpenStreetMap roads. This service
is the only one that asks it, so that every request is checked and signed in.
"""

import bisect
import http.client
import json
import math
import urllib.error
import urllib.request

from .api.auth import check_service_url
from .logjson import log

REQUEST_TIMEOUT_SECONDS = 30
MAX_ANSWER_BYTES = 32 * 1024 * 1024
OTHER_WAYS = 2
# Valhalla refuses a question with more.
MOST_CLOSED_POINTS = 50

# What the app calls each way to travel, and what Valhalla calls it.
COSTINGS = {"drive": "auto", "walk": "pedestrian", "cycle": "bicycle"}

# The kinds of road that a person can ask to avoid, and what Valhalla calls their
# use. It still takes one when there is no other way.
UNWANTED_ROADS = {"tolls": "use_tolls", "highways": "use_highways"}


# For the speed limits. Without a filter Valhalla sends none.
LIMIT_ATTRIBUTES = ["shape_attributes.speed_limit", "shape_attributes.length"]
KM_PER_MILE = 1.609344
# Valhalla shows the lanes 400 meters before a turn. On a freeway that is 13 seconds.
LANES_SHOWN_METERS = 800

# How far before and after a place the trip may leave its route, in kilometers.
DETOUR_KM = {"drive": 5, "walk": 1, "cycle": 2}
# A point on a divided highway belongs to the side that goes the trip's way.
HEADING_TOLERANCE_DEGREES = 60


class NoRoute(Exception):
    """No road on this map connects the stops."""


class RoutesDown(Exception):
    """Valhalla did not answer, or its answer makes no sense."""


def route_question(stops, mode, avoid=(), unwanted_roads=()):
    """Writes the question for Valhalla. Stops, and points of closed roads to
    avoid, are (latitude, longitude). Unwanted roads are names in UNWANTED_ROADS."""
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
    if mode == "drive":
        question["filters"] = {"attributes": LIMIT_ATTRIBUTES, "action": "include"}
    if unwanted_roads:
        uses = {UNWANTED_ROADS[name]: 0 for name in unwanted_roads}
        question["costing_options"] = {COSTINGS[mode]: uses}
    # Valhalla only knows other ways for a trip without a stop between.
    if len(stops) == 2:
        question["alternates"] = OTHER_WAYS
    if avoid:
        # The newest are the closures that the last route still used.
        closed_points = list(avoid)[-MOST_CLOSED_POINTS:]
        question["exclude_locations"] = [
            {"lat": latitude, "lon": longitude} for latitude, longitude in closed_points]
    return question


def limit_in_mph(limit):
    """Reads one of Valhalla's speed limits. Returns None when nobody knows it."""
    if "speed" not in limit:
        return None
    # Valhalla rounds to whole km/h, and American signs all end in 0 or 5.
    return round(limit["speed"] / KM_PER_MILE / 5) * 5


def take_speed_limits(route):
    """Takes the limits that Valhalla wrote for each little piece of the route out of
    it. Returns only where the limit changes, in meters before the end."""
    limits = []
    meters_left = 0
    for leg in reversed(route.get("legs", [])):
        pieces = leg.pop("annotation", {})
        lengths = pieces.get("distance", [])
        for limit, length in zip(reversed(pieces.get("maxspeed", [])), reversed(lengths)):
            mph = limit_in_mph(limit)
            if limits and limits[-1]["mph"] == mph:
                limits.pop()
            meters_left += length
            limits.append({"meters_from_end": round(meters_left), "mph": mph})
    limits.reverse()
    return limits


def show_lanes_sooner(route):
    """Moves the signs with the lanes further ahead of their turn."""
    for leg in route.get("legs", []):
        for step in leg.get("steps", []):
            for sign in step.get("bannerInstructions", []):
                if sign.get("sub"):
                    sign["distanceAlongGeometry"] = min(step["distance"], LANES_SHOWN_METERS)


def heading_between(start, end):
    """The way from one point to another near it, in degrees from north."""
    north = end[0] - start[0]
    east = (end[1] - start[1]) * math.cos(math.radians(start[0]))
    return round(math.degrees(math.atan2(east, north))) % 360


def point_on_route(route, position):
    """Writes a point of the route for Valhalla, with the way the trip goes there."""
    before = max(0, min(position, len(route) - 2))
    latitude, longitude = route[position]
    return {
        "lat": latitude,
        "lon": longitude,
        "heading": heading_between(route[before], route[before + 1]),
        "heading_tolerance": HEADING_TOLERANCE_DEGREES,
    }


def detour_question(route, distances, place, km_ahead, mode):
    """Writes the question for the times of a detour. Distances has how far ahead
    each point of the route is, and the place is (latitude, longitude)."""
    leave = bisect.bisect_right(distances, km_ahead - DETOUR_KM[mode]) - 1
    rejoin = bisect.bisect_left(distances, km_ahead + DETOUR_KM[mode])
    leave_point = point_on_route(route, max(0, leave))
    rejoin_point = point_on_route(route, min(rejoin, len(route) - 1))
    place_point = {"lat": place[0], "lon": place[1]}
    return {
        "sources": [leave_point, place_point],
        "targets": [place_point, rejoin_point],
        "costing": COSTINGS[mode],
    }


def from_public_roads(question):
    """Starts and ends the stop on a public road. Some parking lots, like those of
    big truck stops, are not connected to one on the map."""
    leave_point, place_point = question["sources"]
    rejoin_point = question["targets"][1]
    place_point = place_point | {"search_filter": {"min_road_class": "residential"}}
    return question | {"sources": [leave_point, place_point], "targets": [place_point, rejoin_point]}


def read_detour(answer):
    """Returns the added seconds, or None when a way is missing."""
    from_route, from_place = answer["sources_to_targets"]
    to_place = from_route[0]["time"]
    without_stop = from_route[1]["time"]
    back_to_route = from_place[1]["time"]
    if None in (to_place, without_stop, back_to_route):
        return None
    return max(0, to_place + back_to_route - without_stop)


class ValhallaRoutes:
    """Asks Valhalla at one address."""

    def __init__(self, routes_url, open_url):
        check_service_url(routes_url, "KEVINMAPS_ROUTES_URL")
        self._route_url = routes_url.rstrip("/") + "/route"
        self._times_url = routes_url.rstrip("/") + "/sources_to_targets"
        self._open_url = open_url

    def find(self, stops, mode, avoid=(), unwanted_roads=()):
        """Returns the routes, the best one first. None uses a road at a point to
        avoid."""
        answer = self._ask(self._route_url, route_question(stops, mode, avoid, unwanted_roads))
        routes = answer.get("routes") if isinstance(answer, dict) else None
        if not isinstance(routes, list) or not routes:
            log("routes_failed", error="no routes in the answer")
            raise RoutesDown()
        if mode == "drive":
            for route in routes:
                route["speed_limits"] = take_speed_limits(route)
                show_lanes_sooner(route)
        return routes

    def added_seconds(self, route, distances, place, km_ahead, mode):
        """Returns how much longer the trip takes with a stop at the place."""
        question = detour_question(route, distances, place, km_ahead, mode)
        try:
            seconds = read_detour(self._ask(self._times_url, question))
            if seconds is None:
                seconds = read_detour(self._ask(self._times_url, from_public_roads(question)))
        except (KeyError, IndexError, TypeError, ValueError):
            log("routes_failed", error="no times in the answer")
            raise RoutesDown() from None
        if seconds is None:
            raise NoRoute()
        return seconds

    def _ask(self, url, question):
        """Sends the question, and returns the answer's JSON."""
        request = urllib.request.Request(
            url, data=json.dumps(question).encode(),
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
