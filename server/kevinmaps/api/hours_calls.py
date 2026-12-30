"""The call that looks up a business's hours on the web."""

import contextlib
import os

from kevinmaps.api.errors import ApiError, no_map_yet
from kevinmaps.api.values import read_degrees, read_text
from kevinmaps.kevin import KevinBusy
from kevinmaps.search.find import open_search_file, search

MAX_NAME_LENGTH = 200
SAME_PLACE_KM = 0.1


def cannot_look_up():
    """The home has no web search or no Kevin, or one of them can't answer."""
    return ApiError(503, "I can't look up the hours right now.", code="kevin_busy")


def find_on_map(search_file, name, latitude, longitude):
    """Returns the place with this name at this point, or None.

    Only what the public map has may go to the web. A saved place can have a
    private name, like "Mom's house"."""
    with contextlib.closing(open_search_file(search_file)) as connection:
        for result in search(connection, name, latitude, longitude):
            if result.kind == "place" and result.name == name and result.distance_km <= SAME_PLACE_KM:
                return result
    return None


def post_place_hours(request):
    """POST /v1/places/hours"""
    body = request.read_json()
    name = read_text(body, "name", MAX_NAME_LENGTH)
    latitude = read_degrees(body, "latitude", 90)
    longitude = read_degrees(body, "longitude", 180)
    services = request.server.services
    if services.web is None or services.kevin is None:
        raise cannot_look_up()
    if not os.path.exists(services.search_file):
        raise no_map_yet()
    place = find_on_map(services.search_file, name, latitude, longitude)
    if place is None or not place.city:
        return 200, {"hours": None, "url": ""}
    town = f"{place.city}, {place.state}"
    try:
        results = services.web.find_hours(place.name, town, request.token)
        if not results:
            return 200, {"hours": None, "url": ""}
        found = services.kevin.read_hours(place.name, town, results)
    except KevinBusy:
        raise cannot_look_up() from None
    return 200, {"hours": found.week, "url": found.url}
