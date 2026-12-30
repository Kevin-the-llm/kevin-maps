"""What each call of the API does. A call returns a status and a JSON body,
or a FileAnswer."""

import contextlib
import dataclasses
import math
import os

from kevinmaps.api.errors import bad_request, no_map_yet, no_route, not_found, routes_down
from kevinmaps.api.routing import compile_routes
from kevinmaps.mapassets import read_letters, read_sprite
from kevinmaps.mapfile import open_map_file, read_tile
from kevinmaps.routes import COSTINGS, NoRoute, RoutesDown
from kevinmaps.search.find import open_search_file, search

MAX_SEARCH_LENGTH = 200
MAX_STOPS = 10
MAX_ZOOM = 15
ONE_DAY_SECONDS = 24 * 60 * 60
TILE_TYPE = "application/vnd.mapbox-vector-tile"


@dataclasses.dataclass
class FileAnswer:
    """An answer that is a file and not JSON. The app keeps it for a day."""

    content: bytes
    content_type: str
    is_gzipped: bool = False
    status: int = 200
    keep_seconds: int = ONE_DAY_SECONDS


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


def read_stops(body):
    """Returns the trip's stops, from the start to the destination."""
    stops = body.get("stops")
    if not isinstance(stops, list) or not 2 <= len(stops) <= MAX_STOPS:
        raise bad_request(f"stops must be a list of 2 to {MAX_STOPS} positions")
    positions = []
    for stop in stops:
        if not isinstance(stop, dict):
            raise bad_request("each stop must have a latitude and a longitude")
        positions.append((read_degrees(stop, "latitude", 90), read_degrees(stop, "longitude", 180)))
    return positions


def post_routes(request):
    """POST /v1/routes

    The answer has the routes as Valhalla writes them, which is the format that
    the phone's navigation reads. A POST keeps the trip out of the address."""
    body = request.read_json()
    stops = read_stops(body)
    mode = body.get("mode")
    if not isinstance(mode, str) or mode not in COSTINGS:
        raise bad_request(f"mode must be one of: {', '.join(COSTINGS)}")
    routes = request.server.services.routes
    if routes is None:
        raise routes_down()
    try:
        return 200, {"routes": routes.find(stops, mode)}
    except NoRoute:
        raise no_route() from None
    except RoutesDown:
        raise routes_down() from None


def read_tile_number(text, end):
    """Returns a number of a tile's address, from 0 up to the end."""
    if not (text.isascii() and text.isdigit() and len(text) <= 9) or int(text) >= end:
        raise not_found()
    return int(text)


def get_tile(request):
    """GET /v1/map/tiles/{zoom}/{x}/{y}"""
    zoom = read_tile_number(request.path_values["zoom"], MAX_ZOOM + 1)
    tiles_across = 2**zoom
    x = read_tile_number(request.path_values["x"], tiles_across)
    y = read_tile_number(request.path_values["y"], tiles_across)
    map_file = request.server.services.map_file
    if not os.path.exists(map_file):
        raise no_map_yet()
    with contextlib.closing(open_map_file(map_file)) as connection:
        content = read_tile(connection, zoom, x, y)
    if content is None:
        # The map ends here. That is no error.
        return FileAnswer(b"", TILE_TYPE, status=204)
    return FileAnswer(content, TILE_TYPE, is_gzipped=True)


def get_letters(request):
    """GET /v1/map/fonts/{font}/{letters}.pbf"""
    content = read_letters(request.path_values["font"], request.path_values["letters"])
    if content is None:
        raise not_found()
    return FileAnswer(content, "application/x-protobuf")


def get_sprite(request):
    """GET /v1/map/sprites/{name}"""
    sprite = read_sprite(request.path_values["name"])
    if sprite is None:
        raise not_found()
    content, content_type = sprite
    return FileAnswer(content, content_type)


# The map needs no login. It is public OpenStreetMap data, and the map view can't
# renew a login that ends while somebody drives.
ROUTES = compile_routes([
    ("GET", "/v1/health", get_health, False),
    ("POST", "/v1/search", post_search, True),
    ("POST", "/v1/routes", post_routes, True),
    ("GET", "/v1/map/tiles/{zoom}/{x}/{y}", get_tile, False),
    ("GET", "/v1/map/fonts/{font}/{letters}.pbf", get_letters, False),
    ("GET", "/v1/map/sprites/{name}", get_sprite, False),
])
