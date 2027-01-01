"""Adds Iowa's speed limits and gravel roads to the roads from OpenStreetMap.

Volunteers entered the limit of about one mile of road in eight, and many gravel
roads without saying that they are gravel. The Iowa DOT publishes nearly all of it, as
lines on a map without OpenStreetMap's names. So each road gets the limit and the
surface of the state's line that runs along it.

License: CC BY 4.0. The layer needs no login.
https://gis.iowadot.gov/agshost/rest/services/RAMS/Road_Network/FeatureServer/0
"""

import collections
import dataclasses
import json
import math
import time
import urllib.parse

import osmium

from mapbuild import download

ROADS_URL = ("https://services.arcgis.com/8lRhdTsQyJpO52F1/arcgis/rest/services"
             "/Road_Network_View/FeatureServer/0/query")
# About 2 meters. Without it, each curve has hundreds of points.
SMALLEST_BEND_DEGREES = 0.00002
# The layer had 352,000 roads with a limit in January 2027. Far fewer means that it
# changed, and then the build has to stop.
FEWEST_ROADS = 300_000

# The state's ramps lie too close to each other to tell them apart.
ROAD_KINDS = {"motorway", "trunk", "primary", "secondary", "tertiary", "unclassified", "residential"}
LIMIT_TAGS = ("maxspeed", "maxspeed:forward", "maxspeed:backward")

# The layer doesn't explain its numbers. Where OpenStreetMap knows the surface of a
# road with one of these, it is dirt or gravel on 99 miles of 100.
STATE_UNPAVED_TYPES = {3, 20}
UNPAVED_SURFACES = {"unpaved", "gravel", "fine_gravel", "compacted", "dirt", "earth", "ground", "grass",
                    "sand", "pebblestone"}
# The limit there is often 55, but almost nobody drives that. A study in Kansas measured
# 36 and 38 mph on average: https://phys.org/news/2009-04-gravel-roads-people-comfortable-limit.html
USUAL_MPH_ON_GRAVEL = 40
# In July 2026 Iowa raised many highways from 55 to 60. OpenStreetMap still has the old limit of most.
OLD_HIGHWAY_LIMIT = 55
NEW_HIGHWAY_LIMIT = 60

METERS_PER_DEGREE = 111_200
# Iowa's middle. At its borders, east to west is off by 2 percent.
METERS_PER_DEGREE_EAST = METERS_PER_DEGREE * math.cos(math.radians(42))
CELL_METERS = 250
MOST_METERS_APART = 15
MOST_DEGREES_APART = 20
METERS_BETWEEN_SPOTS = 100
MOST_SPOTS = 20


@dataclasses.dataclass(frozen=True, slots=True)
class StateRoad:
    """What the state knows about a road. None means that it isn't clear."""

    limit_mph: int | None
    is_unpaved: bool | None


@dataclasses.dataclass(frozen=True, slots=True)
class Line:
    """A straight part of one of the state's roads, in meters east and north."""

    start: tuple
    end: tuple
    road: StateRoad


def to_meters(longitude, latitude):
    """Turns a position into meters east and north."""
    return longitude * METERS_PER_DEGREE_EAST, latitude * METERS_PER_DEGREE


def direction_of(start, end):
    """The direction of a line in degrees, the same both ways."""
    return math.degrees(math.atan2(end[1] - start[1], end[0] - start[0])) % 180


def degrees_between(first, second):
    """The angle between two directions, at most 90."""
    difference = abs(first - second)
    return min(difference, 180 - difference)


def meters_to_line(spot, line):
    """How far a spot is from the nearest point of a line."""
    east = line.end[0] - line.start[0]
    north = line.end[1] - line.start[1]
    length_squared = east * east + north * north
    part = 0
    if length_squared > 0:
        part = ((spot[0] - line.start[0]) * east + (spot[1] - line.start[1]) * north) / length_squared
        part = max(0, min(1, part))
    nearest = (line.start[0] + part * east, line.start[1] + part * north)
    return math.dist(spot, nearest)


def spots_on(points):
    """Yields spots all along a road, each with the road's direction there."""
    parts = list(zip(points, points[1:]))
    length = sum(math.dist(start, end) for start, end in parts)
    count = max(1, min(MOST_SPOTS, round(length / METERS_BETWEEN_SPOTS)))
    # In the middle of equal pieces, so none is on the crossing at the road's end.
    distances = [length * (number + 0.5) / count for number in range(count)]
    passed = 0
    for start, end in parts:
        part_length = math.dist(start, end)
        while distances and distances[0] <= passed + part_length and part_length > 0:
            share = (distances.pop(0) - passed) / part_length
            spot = (start[0] + share * (end[0] - start[0]), start[1] + share * (end[1] - start[1]))
            yield spot, direction_of(start, end)
        passed += part_length


def most_common_value(values):
    """Returns the value that more than half of the list has, or None."""
    if not values:
        return None
    value, count = collections.Counter(values).most_common(1)[0]
    return value if count * 2 > len(values) else None


class StateRoads:
    """The state's roads, kept by the square of the map that they cross."""

    def __init__(self):
        self._lines_by_cell = collections.defaultdict(list)

    def add(self, positions, road):
        """Adds a road with its (longitude, latitude) points."""
        points = [to_meters(*position[:2]) for position in positions]
        for start, end in zip(points, points[1:]):
            line = Line(start, end, road)
            for cell in self._cells_along(start, end):
                self._lines_by_cell[cell].append(line)

    def road_at(self, spot, direction):
        """Returns the nearest road that runs in the same direction."""
        nearest_line = None
        nearest_meters = MOST_METERS_APART
        for line in self._lines_near(spot):
            if degrees_between(direction, direction_of(line.start, line.end)) > MOST_DEGREES_APART:
                continue
            meters = meters_to_line(spot, line)
            if meters < nearest_meters:
                nearest_line = line
                nearest_meters = meters
        return nearest_line.road if nearest_line else StateRoad(None, None)

    def road_along(self, positions):
        """Returns what is true for most of the road with these (longitude, latitude) points."""
        points = [to_meters(*position) for position in positions]
        roads = [self.road_at(spot, direction) for spot, direction in spots_on(points)]
        return StateRoad(
            limit_mph=most_common_value([road.limit_mph for road in roads]),
            is_unpaved=most_common_value([road.is_unpaved for road in roads]))

    def _cells_along(self, start, end):
        """Returns the squares of a line, closer together than a square is wide."""
        steps = math.ceil(math.dist(start, end) / (CELL_METERS / 2)) or 1
        cells = set()
        for step in range(steps + 1):
            share = step / steps
            cells.add(self._cell_of((start[0] + share * (end[0] - start[0]),
                                     start[1] + share * (end[1] - start[1]))))
        return cells

    def _lines_near(self, spot):
        """Yields the lines in the spot's square and the eight around it."""
        column, row = self._cell_of(spot)
        for near_column in range(column - 1, column + 2):
            for near_row in range(row - 1, row + 2):
                yield from self._lines_by_cell.get((near_column, near_row), ())

    @staticmethod
    def _cell_of(point):
        return math.floor(point[0] / CELL_METERS), math.floor(point[1] / CELL_METERS)


def ask_for_roads(last_id):
    """Downloads the next page of the state's roads."""
    question = urllib.parse.urlencode({
        "where": f"SPEED_LIMIT > 0 AND OBJECTID > {last_id}", "orderByFields": "OBJECTID",
        "outFields": "OBJECTID,SPEED_LIMIT,SURFACE_TYPE", "outSR": 4326, "geometryPrecision": 5,
        "maxAllowableOffset": SMALLEST_BEND_DEGREES, "f": "json"})
    for tries_left in reversed(range(download.TRIES)):
        try:
            with download.open_url(f"{ROADS_URL}?{question}") as response:
                # The layer answers its own errors with status 200.
                return json.loads(response.read())["features"]
        except (OSError, ValueError, KeyError):
            if tries_left == 0:
                raise
            time.sleep(download.SECONDS_BETWEEN_TRIES)
    return []


def download_state_roads():
    """Downloads every road in Iowa that has a limit."""
    roads = StateRoads()
    count = 0
    last_id = 0
    while features := ask_for_roads(last_id):
        for feature in features:
            road = StateRoad(
                limit_mph=feature["attributes"]["SPEED_LIMIT"],
                is_unpaved=feature["attributes"]["SURFACE_TYPE"] in STATE_UNPAVED_TYPES)
            for path in (feature.get("geometry") or {}).get("paths", []):
                roads.add(path, road)
        count += len(features)
        last_id = features[-1]["attributes"]["OBJECTID"]
    if count < FEWEST_ROADS:
        raise SystemExit(f"The Iowa DOT's layer has only {count} roads with a speed limit")
    return roads


def miles_per_hour(limit):
    """Reads a limit like "55 mph". Returns None for anything else."""
    number, _, unit = (limit or "").partition(" ")
    return int(number) if unit == "mph" and number.isdecimal() else None


def add_what_the_state_knows(tags, road):
    """Returns a road's tags with the state's limit and surface where they help."""
    new_tags = dict(tags)
    has_limit = any(tag in tags for tag in LIMIT_TAGS)
    was_raised = (miles_per_hour(tags.get("maxspeed")) == OLD_HIGHWAY_LIMIT
                  and road.limit_mph == NEW_HIGHWAY_LIMIT)
    if road.limit_mph and (was_raised or not has_limit):
        new_tags["maxspeed"] = f"{road.limit_mph} mph"
    if road.is_unpaved and "surface" not in tags:
        new_tags["surface"] = "unpaved"
    limit_mph = miles_per_hour(new_tags.get("maxspeed"))
    is_unpaved = new_tags.get("surface") in UNPAVED_SURFACES
    if is_unpaved and limit_mph and limit_mph > USUAL_MPH_ON_GRAVEL:
        # Valhalla plans with this speed, and still shows the limit.
        new_tags.setdefault("maxspeed:practical", f"{USUAL_MPH_ON_GRAVEL} mph")
    return new_tags


def positions_of(way):
    """Returns the (longitude, latitude) points of a way that the file has."""
    return [(node.lon, node.lat) for node in way.nodes if node.location.valid()]


def add_limits(road_file, new_file, state_roads):
    """Copies an OpenStreetMap file, with what the state knows about its roads."""
    changed = 0
    without_limit = 0
    with osmium.SimpleWriter(new_file, overwrite=True) as writer:
        # Everything but the roads goes straight into the new file.
        ways = (osmium.FileProcessor(road_file)
                .with_locations()
                .with_filter(osmium.filter.EntityFilter(osmium.osm.WAY))
                .with_filter(osmium.filter.KeyFilter("highway"))
                .handler_for_filtered(writer))
        for way in ways:
            tags = dict(way.tags)
            if tags["highway"] not in ROAD_KINDS:
                writer.add(way)
                continue
            new_tags = add_what_the_state_knows(tags, state_roads.road_along(positions_of(way)))
            changed += new_tags != tags
            without_limit += not any(tag in new_tags for tag in LIMIT_TAGS)
            writer.add(way.replace(tags=new_tags))
    print(f"Changed {changed} roads, {without_limit} have no speed limit", flush=True)
