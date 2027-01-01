"""What each call of the API does. A call returns a status and a JSON body,
or a FileAnswer."""

import contextlib
import dataclasses
import math
import os

from kevinmaps.api.calendar_calls import post_calendar_places
from kevinmaps.api.errors import bad_request, no_map_yet, no_route, not_found, routes_down
from kevinmaps.api.hours_calls import post_place_hours
from kevinmaps.api.kevin_calls import post_ask, post_hear
from kevinmaps.api.place_calls import get_places, post_clear_recent, post_recent, post_remove_saved, post_saved
from kevinmaps.api.routing import compile_routes
from kevinmaps.api.service_calls import post_service_place
from kevinmaps.api.sharing_calls import (
    get_people, get_shared, post_shared_place, post_shared_trip, post_stop_place, post_stop_trip)
from kevinmaps.api.values import read_degrees, read_text
from kevinmaps.mapassets import read_letters, read_sprite
from kevinmaps.mapfile import open_map_file, read_photo_year, read_tile
from kevinmaps.polyline import decode_polyline
from kevinmaps.routes import COSTINGS, UNWANTED_ROADS, NoRoute, RoutesDown
from kevinmaps.search.along import distances_ahead, find_along_route
from kevinmaps.search.at_point import find_at_point
from kevinmaps.search.find import open_search_file, search
from kevinmaps.search.written import find_written_place, list_spellings
from kevinmaps.traffic.open_routes import check_route, find_open_routes

MAX_SEARCH_LENGTH = 200
MAX_STOPS = 10
MAX_ROUTE_POINTS = 1000
MAX_ROUTE_KM = 5000
# The whole line of a trip: about 35 KB for each 1,000 km, and more by bike.
MAX_DRIVEN_ROUTE_BYTES = 512 * 1024
# How far off the route a place may be, in kilometers.
OFF_ROUTE_KM = {"drive": 3, "walk": 0.5, "cycle": 1}
# So many places get their added time worked out, and the best of them are shown.
PLACES_COMPARED = 12
PLACES_SHOWN = 3
# Among equal detours, the place that comes 10 km sooner wins one minute.
SECONDS_PER_KM_AHEAD = 6
MAX_ZOOM = 15
MAX_PHOTO_ZOOM = 16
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


def post_search(request):
    """POST /v1/search

    A search is a POST so that its words and the person's position stay out of
    the address, which proxies write to their logs."""
    body = request.read_json()
    text = read_text(body, "text", MAX_SEARCH_LENGTH)
    latitude = read_degrees(body, "latitude", 90)
    longitude = read_degrees(body, "longitude", 180)
    search_file = request.server.services.search_file
    if not os.path.exists(search_file):
        raise no_map_yet()
    # Opened for each search, so a new monthly map is used without a restart.
    with contextlib.closing(open_search_file(search_file)) as connection:
        results = search(connection, text, latitude, longitude)
        # An address from an email can have a suite and a country in it. Other
        # words would only be searched for twice.
        if not results and list_spellings(text) != [text]:
            written_place = find_written_place(connection, text, latitude, longitude)
            results = [written_place] if written_place else []
    return 200, {"results": [result.as_json() for result in results]}


def post_place_at(request):
    """POST /v1/places/at

    Tells what is at a spot of the map. The name is what the map has written
    there, and empty for a spot without a label."""
    body = request.read_json()
    name = read_text(body, "name", MAX_SEARCH_LENGTH)
    latitude = read_degrees(body, "latitude", 90)
    longitude = read_degrees(body, "longitude", 180)
    search_file = request.server.services.search_file
    if not os.path.exists(search_file):
        raise no_map_yet()
    with contextlib.closing(open_search_file(search_file)) as connection:
        found = find_at_point(connection, name, latitude, longitude)
    return 200, {"place": found.as_json() if found else None}


def read_positions(body, name, most):
    """Returns a list of (latitude, longitude), in the order of the trip."""
    items = body.get(name)
    if not isinstance(items, list) or not 2 <= len(items) <= most:
        raise bad_request(f"{name} must be a list of 2 to {most} positions")
    positions = []
    for item in items:
        if not isinstance(item, dict):
            raise bad_request(f"each of the {name} must have a latitude and a longitude")
        positions.append((read_degrees(item, "latitude", 90), read_degrees(item, "longitude", 180)))
    return positions


def read_mode(body):
    """Returns the way to travel."""
    mode = body.get("mode")
    if not isinstance(mode, str) or mode not in COSTINGS:
        raise bad_request(f"mode must be one of: {', '.join(COSTINGS)}")
    return mode


def read_unwanted_roads(body, mode):
    """Returns the kinds of road that the person wants to avoid. An older app
    sends none."""
    names = body.get("avoid", [])
    if not isinstance(names, list):
        raise bad_request("avoid must be a list")
    for name in names:
        if not isinstance(name, str) or name not in UNWANTED_ROADS:
            raise bad_request(f"avoid can have: {', '.join(UNWANTED_ROADS)}")
    # No highway lets anybody walk or cycle on it.
    return names if mode == "drive" else []


def event_on_route_json(found):
    """Makes the JSON of an event, with where the route comes to it."""
    spot = found.first_spot
    return {
        "id": found.event.id, "kind": found.event.kind, "road": found.event.road, "summary": found.event.summary,
        "latitude": spot.latitude, "longitude": spot.longitude, "km_ahead": round(spot.km_ahead, 2),
        "added_seconds": round(found.added_seconds), "km_long": round(found.km_long, 2)}


def known_road_events(services, mode):
    """Lists the state's road events, or returns None when nobody knows them.

    The state's news is about cars. A walk often passes a closure."""
    if mode == "walk" or services.road_news is None:
        return None
    return services.road_news.events()


def known_speeds(services, mode):
    """Lists how fast cars go now, for those who drive one."""
    if mode != "drive" or services.road_news is None:
        return []
    return services.road_news.speeds()


def post_routes(request):
    """POST /v1/routes

    The answer has the routes as Valhalla writes them, which is the format that
    the phone's navigation reads. Next to them are the events on each route, and
    the closed roads that the routes go around. A POST keeps the trip out of the
    address."""
    body = request.read_json()
    stops = read_positions(body, "stops", MAX_STOPS)
    mode = read_mode(body)
    unwanted_roads = read_unwanted_roads(body, mode)
    services = request.server.services
    if services.routes is None:
        raise routes_down()
    road_events = known_road_events(services, mode)
    speeds = known_speeds(services, mode)
    try:
        found = find_open_routes(services.routes, stops, mode, road_events or [], speeds, unwanted_roads)
    except NoRoute:
        raise no_route() from None
    except RoutesDown:
        raise routes_down() from None
    events_by_route = []
    for checked in found.routes:
        events_by_route.append([event_on_route_json(event) for event in checked.events_on_route])
    return 200, {
        "routes": [checked.route for checked in found.routes],
        "events": events_by_route,
        "avoided": [event_on_route_json(closure) for closure in found.avoided],
        "knows_events": road_events is not None,
        "knows_traffic": bool(speeds)}


def read_step(item):
    """Returns the parts of a route's step that tell its road, its line and its speed."""
    if not isinstance(item, dict):
        raise bad_request("each of the steps must be an object")
    step = {}
    for name in ("name", "ref", "geometry"):
        value = item.get(name, "")
        if not isinstance(value, str):
            raise bad_request(f"{name} of a step must be text")
        step[name] = value
    for name in ("distance", "duration"):
        # An older app sends neither, and then nobody can tell what is slow.
        value = item.get(name, 0)
        if isinstance(value, bool) or not isinstance(value, (int, float)) or not 0 <= value < math.inf:
            raise bad_request(f"{name} of a step must be a number")
        step[name] = value
    return step


def read_steps(body):
    """Returns the steps of a route that Valhalla wrote, checked."""
    items = body.get("steps")
    if not isinstance(items, list) or not items:
        raise bad_request("steps must be a list with the steps of a route")
    steps = [read_step(item) for item in items]
    route_km = 0
    for step in steps:
        try:
            points = decode_polyline(step["geometry"])
        except (ValueError, IndexError):
            raise bad_request("geometry of a step must be a packed line") from None
        route_km += distances_ahead(points)[-1]
    # The search for events looks at every 25 m of it.
    if route_km > MAX_ROUTE_KM:
        raise bad_request(f"the route must be at most {MAX_ROUTE_KM} km long")
    return steps


def post_route_events(request):
    """POST /v1/routes/events

    Tells what happens on a route that somebody already drives. The best route
    from here can be another one, so its events would not do."""
    body = request.read_json(MAX_DRIVEN_ROUTE_BYTES)
    steps = read_steps(body)
    mode = read_mode(body)
    services = request.server.services
    road_events = known_road_events(services, mode)
    speeds = known_speeds(services, mode)
    checked = check_route({"legs": [{"steps": steps}]}, road_events or [], speeds)
    return 200, {
        "events": [event_on_route_json(event) for event in checked.events_on_route],
        "knows_events": road_events is not None,
        "knows_traffic": bool(speeds)}


def compare_detours(routes, route, distances, places, mode):
    """Lists the best places as (added seconds, place), in the order the trip
    reaches them."""
    choices = []
    for found in places:
        position = (found.place.latitude, found.place.longitude)
        try:
            added_seconds = routes.added_seconds(route, distances, position, found.km_ahead, mode)
        except NoRoute:
            continue
        choices.append((added_seconds, found))
    choices.sort(key=lambda choice: choice[0] + SECONDS_PER_KM_AHEAD * choice[1].km_ahead)
    best = choices[:PLACES_SHOWN]
    best.sort(key=lambda choice: choice[1].km_ahead)
    return best


def post_search_along(request):
    """POST /v1/search/along

    Finds places near the rest of a trip. The distance of each result is the way
    along the route, and not a straight line."""
    body = request.read_json()
    text = read_text(body, "text", MAX_SEARCH_LENGTH)
    mode = read_mode(body)
    route = read_positions(body, "route", MAX_ROUTE_POINTS)
    distances = distances_ahead(route)
    if distances[-1] > MAX_ROUTE_KM:
        raise bad_request(f"route must be at most {MAX_ROUTE_KM} km long")
    services = request.server.services
    if services.routes is None:
        raise routes_down()
    if not os.path.exists(services.search_file):
        raise no_map_yet()
    with contextlib.closing(open_search_file(services.search_file)) as connection:
        places = find_along_route(connection, text, route, OFF_ROUTE_KM[mode], PLACES_COMPARED)
    try:
        best = compare_detours(services.routes, route, distances, places, mode)
    except RoutesDown:
        raise routes_down() from None
    results = []
    for added_seconds, found in best:
        fields = found.place.as_json()
        fields["distance_km"] = round(found.km_ahead, 2)
        fields["added_seconds"] = round(added_seconds)
        results.append(fields)
    return 200, {"results": results}


def read_tile_number(text, end):
    """Returns a number of a tile's address, from 0 up to the end."""
    if not (text.isascii() and text.isdigit() and len(text) <= 9) or int(text) >= end:
        raise not_found()
    return int(text)


def read_tile_address(request, max_zoom):
    """Returns the zoom, x and y of a tile."""
    zoom = read_tile_number(request.path_values["zoom"], max_zoom + 1)
    tiles_across = 2**zoom
    x = read_tile_number(request.path_values["x"], tiles_across)
    y = read_tile_number(request.path_values["y"], tiles_across)
    return zoom, x, y


def get_tile(request):
    """GET /v1/map/tiles/{zoom}/{x}/{y}"""
    zoom, x, y = read_tile_address(request, MAX_ZOOM)
    map_file = request.server.services.map_file
    if not os.path.exists(map_file):
        raise no_map_yet()
    with contextlib.closing(open_map_file(map_file)) as connection:
        content = read_tile(connection, zoom, x, y)
    if content is None:
        # The map ends here. That is no error.
        return FileAnswer(b"", TILE_TYPE, status=204)
    return FileAnswer(content, TILE_TYPE, is_gzipped=True)


def get_satellite(request):
    """GET /v1/map/satellite

    The year of the photos, or null for a home that has none."""
    return 200, {"year": read_photo_year(request.server.services.satellite_file)}


def get_satellite_tile(request):
    """GET /v1/map/satellite/{zoom}/{x}/{y}"""
    zoom, x, y = read_tile_address(request, MAX_PHOTO_ZOOM)
    satellite_file = request.server.services.satellite_file
    if not os.path.exists(satellite_file):
        raise not_found()
    with contextlib.closing(open_map_file(satellite_file)) as connection:
        content = read_tile(connection, zoom, x, y)
    # The map would try to draw an empty answer.
    if content is None:
        raise not_found()
    return FileAnswer(content, "image/webp")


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
    ("POST", "/v1/search/along", post_search_along, True),
    ("POST", "/v1/routes", post_routes, True),
    ("POST", "/v1/routes/events", post_route_events, True),
    ("GET", "/v1/places", get_places, True),
    ("POST", "/v1/places/at", post_place_at, True),
    ("POST", "/v1/places/saved", post_saved, True),
    ("POST", "/v1/places/saved/remove", post_remove_saved, True),
    ("POST", "/v1/places/recent", post_recent, True),
    ("POST", "/v1/places/recent/clear", post_clear_recent, True),
    ("POST", "/v1/kevin/ask", post_ask, True),
    ("POST", "/v1/kevin/hear", post_hear, True),
    ("POST", "/v1/calendar/places", post_calendar_places, True),
    ("POST", "/v1/places/hours", post_place_hours, True),
    # Kevin's server asks it, and proves itself with the shared secret.
    ("POST", "/v1/service/place", post_service_place, False),
    ("GET", "/v1/people", get_people, True),
    ("GET", "/v1/shared", get_shared, True),
    ("POST", "/v1/shared/trip", post_shared_trip, True),
    ("POST", "/v1/shared/trip/stop", post_stop_trip, True),
    ("POST", "/v1/shared/place", post_shared_place, True),
    ("POST", "/v1/shared/place/stop", post_stop_place, True),
    ("GET", "/v1/map/tiles/{zoom}/{x}/{y}", get_tile, False),
    ("GET", "/v1/map/satellite", get_satellite, False),
    ("GET", "/v1/map/satellite/{zoom}/{x}/{y}", get_satellite_tile, False),
    ("GET", "/v1/map/fonts/{font}/{letters}.pbf", get_letters, False),
    ("GET", "/v1/map/sprites/{name}", get_sprite, False),
])
