"""Finds the road events that a route passes.

An event is a point near a road, and that point is often right where another
road crosses. So the route must be on a road with the event's name, and go the
event's way, or the event is not on it.
"""

import dataclasses
import math

from kevinmaps.polyline import decode_polyline
from kevinmaps.routes import heading_between
from kevinmaps.search.along import km_between
from kevinmaps.search.words import split_words
from kevinmaps.traffic.events import RoadEvent

# The route is looked at every 25 m, and an event is on it when it is this near.
SPOT_KM = 0.025
NEAR_KM = 0.03
# Wider than any "near" everywhere in the region, so neighbor cells are enough.
CELL_DEGREES = 0.001
# Valhalla takes only so many points, and one closure must leave room for more.
SPOTS_AVOIDED = 4
HEADINGS = {"NB": 0, "EB": 90, "SB": 180, "WB": 270}
SIDES = {"n", "e", "s", "w", "ne", "nw", "se", "sw", "nb", "eb", "sb", "wb"}


@dataclasses.dataclass(frozen=True)
class Spot:
    """A point on the route, and which way the trip goes there."""

    latitude: float
    longitude: float
    heading: float
    km_ahead: float
    # The names of the road, each as a tuple of plain words.
    roads: frozenset
    # How fast the route expects to go here, or None when it doesn't say.
    kmh: float | None = None


@dataclasses.dataclass(frozen=True)
class EventOnRoute:
    """An event, and the places in the list of spots where the route meets it."""

    event: RoadEvent
    spot_numbers: tuple
    first_spot: Spot
    # How much longer the trip takes because of it, as far as anybody knows.
    added_seconds: float = 0
    # How far it goes on after the first spot, for traffic jams only.
    km_long: float = 0


def road_words(name):
    """Makes "I-80 EB", "I 80 East" and "I 80" the same, and streets too."""
    words = [word for word in split_words(name) if word not in SIDES]
    return tuple(words)


def step_roads(step):
    """Lists the names of a step's road: its own, and its highway numbers."""
    names = f"{step.get('name') or ''};{step.get('ref') or ''}".split(";")
    return frozenset(road_words(name) for name in names) - {()}


def step_kmh(step):
    """Returns the speed that Valhalla expects on a step, or None."""
    meters, seconds = step.get("distance"), step.get("duration")
    if not meters or not seconds:
        return None
    return meters / seconds * 3.6


def route_spots(route):
    """Lists points every 25 m along a route that Valhalla wrote."""
    spots = []
    km_ahead = 0.0
    for leg in route["legs"]:
        for step in leg["steps"]:
            roads = step_roads(step)
            kmh = step_kmh(step)
            points = decode_polyline(step["geometry"])
            for start, end in zip(points, points[1:]):
                length = km_between(*start, *end)
                heading = heading_between(start, end)
                pieces = max(1, math.ceil(length / SPOT_KM))
                for piece in range(pieces):
                    part = piece / pieces
                    spots.append(Spot(
                        start[0] + (end[0] - start[0]) * part,
                        start[1] + (end[1] - start[1]) * part,
                        heading, km_ahead + length * part, roads, kmh))
                km_ahead += length
    return spots


def cell_of(latitude, longitude):
    """The square of the map that a point is in."""
    return math.floor(latitude / CELL_DEGREES), math.floor(longitude / CELL_DEGREES)


def spots_by_cell(spots):
    """Sorts the numbers of the spots into squares, to find near ones fast."""
    cells = {}
    for number, spot in enumerate(spots):
        cells.setdefault(cell_of(spot.latitude, spot.longitude), []).append(number)
    return cells


def goes_the_same_way(heading, direction):
    """Says whether a trip is on the side of the road that an event is on."""
    if not direction:
        return True
    difference = abs(heading - HEADINGS[direction]) % 360
    return min(difference, 360 - difference) <= 90


def nearest_spot(position, direction, road, spots, cells, near_km=NEAR_KM):
    """Returns the number of the spot where the route meets a position, or None."""
    row, column = cell_of(*position)
    nearest = None
    nearest_km = near_km
    for near_row in range(row - 1, row + 2):
        for near_column in range(column - 1, column + 2):
            for number in cells.get((near_row, near_column), ()):
                spot = spots[number]
                if road not in spot.roads or not goes_the_same_way(spot.heading, direction):
                    continue
                distance = km_between(*position, spot.latitude, spot.longitude)
                if distance <= nearest_km:
                    nearest = number
                    nearest_km = distance
    return nearest


def events_on(spots, events):
    """Lists the events that a route passes, in the order it comes to them."""
    cells = spots_by_cell(spots)
    roads_of_route = set()
    for spot in spots:
        roads_of_route |= spot.roads
    found = []
    for event in events:
        road = road_words(event.road)
        if road not in roads_of_route:
            continue
        numbers = {nearest_spot(position, event.direction, road, spots, cells) for position in event.positions}
        numbers.discard(None)
        if numbers:
            in_order = tuple(sorted(numbers))
            found.append(EventOnRoute(event, in_order, spots[in_order[0]]))
    found.sort(key=lambda on_route: on_route.spot_numbers[0])
    return found


def spread_out(numbers, most):
    """Returns at most this many of the numbers, with the first and the last."""
    if len(numbers) <= most:
        return numbers
    last = len(numbers) - 1
    return [numbers[part * last // (most - 1)] for part in range(most)]


def points_to_avoid(on_route, spots):
    """Lists a few points of the closed road for Valhalla to stay away from.

    An event's own point can be where two roads cross. So these are on the route a
    little before and after it, where only the closed road is."""
    road = road_words(on_route.event.road)
    points = []
    for number in spread_out(on_route.spot_numbers, SPOTS_AVOIDED):
        for neighbor in (number - 1, number + 1):
            if 0 <= neighbor < len(spots) and road in spots[neighbor].roads:
                points.append((spots[neighbor].latitude, spots[neighbor].longitude))
    return points
