"""What each call of the API does. A call returns a status and a JSON body."""

import contextlib
import dataclasses
import math
import os

from kevinmaps.api.errors import bad_request, no_map_yet
from kevinmaps.search.find import open_search_file, search

MAX_SEARCH_LENGTH = 200


def get_health(_request):
    """GET /v1/health"""
    return 200, {"ok": True}


def read_search_text(body):
    """Returns what the person typed."""
    text = body.get("text")
    if not isinstance(text, str) or len(text) > MAX_SEARCH_LENGTH:
        raise bad_request(f"text must be at most {MAX_SEARCH_LENGTH} characters")
    return text


def read_degrees(body, name, limit):
    """Returns a latitude or a longitude."""
    value = body.get(name)
    is_number = isinstance(value, (int, float)) and not isinstance(value, bool)
    # The size comes first, because isfinite() fails on a huge whole number.
    if not is_number or abs(value) > limit or not math.isfinite(value):
        raise bad_request(f"{name} must be a number from -{limit} to {limit}")
    return value


def result_json(result):
    """Makes the JSON for one result. The score only matters for the order."""
    fields = dataclasses.asdict(result)
    del fields["score"]
    fields["distance_km"] = round(result.distance_km, 2)
    return fields


def post_search(request):
    """POST /v1/search

    A search is a POST so that its words and the person's position stay out of
    the address, which proxies write to their logs."""
    body = request.read_json()
    text = read_search_text(body)
    latitude = read_degrees(body, "latitude", 90)
    longitude = read_degrees(body, "longitude", 180)
    search_file = request.server.services.search_file
    if not os.path.exists(search_file):
        raise no_map_yet()
    # Opened for each search, so a new monthly map is used without a restart.
    with contextlib.closing(open_search_file(search_file)) as connection:
        results = search(connection, text, latitude, longitude)
    return 200, {"results": [result_json(result) for result in results]}


ROUTES = {
    ("GET", "/v1/health"): get_health,
    ("POST", "/v1/search"): post_search,
}
PATHS_WITHOUT_LOGIN = ("/v1/health",)
