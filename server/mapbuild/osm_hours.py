"""Adds OpenStreetMap's opening hours to the places, which come from Overture
and have none."""

import collections
import dataclasses
import json
import math

import osmium

from kevinmaps.search.words import split_words
from mapbuild.hours import read_hours
from mapbuild.osm_places import middle_of

FURTHEST_METERS = 100
METERS_PER_DEGREE = 111_320
# About 550 m, so a place's neighbors are in the cells around its own.
CELLS_PER_DEGREE = 200
KIND_KEYS = ("shop", "amenity")
# A big store's gas station, pharmacy or bank often has its name, and other hours.
BIG_SHOPS = {"supermarket", "department_store", "wholesale"}
PARTS_OF_BIG_SHOPS = {"fuel", "pharmacy", "bank", "optician", "car_repair", "car_wash", "tyres"}
BIG_SHOP_NAMES = {
    "Grocery store", "Discount store", "Department store", "Warehouse club store", "Specialty foods store",
    "Wholesale grocer"}
WORDS_THAT_DO_NOT_MATTER = {"the", "and", "inc", "llc", "co", "ltd"}


@dataclasses.dataclass
class NamedHours:
    """The hours of one place in OpenStreetMap."""

    name_words: frozenset
    kind: str
    week: list
    latitude: float
    longitude: float


def name_words(name):
    """Returns the words of a name that tell it from others."""
    return frozenset(split_words(name)) - WORDS_THAT_DO_NOT_MATTER


def cell_of(latitude, longitude):
    """Returns the square of the map that a point is in."""
    return round(latitude * CELLS_PER_DEGREE), round(longitude * CELLS_PER_DEGREE)


def kind_of(tags):
    """Returns the kind of shop or service, or "" for another place."""
    for key in KIND_KEYS:
        if key in tags:
            return tags[key]
    return ""


def fits_kind(kind, category_name):
    """Returns whether the hours can be this place's, and not another part's."""
    is_big = category_name in BIG_SHOP_NAMES
    if kind in BIG_SHOPS:
        return is_big
    return not (is_big and kind in PARTS_OF_BIG_SHOPS)


def meters_between(hours, place):
    """Returns the distance of two near points."""
    north = (hours.latitude - place.latitude) * METERS_PER_DEGREE
    east = (hours.longitude - place.longitude) * METERS_PER_DEGREE * math.cos(math.radians(place.latitude))
    return math.hypot(north, east)


class HoursNearby:
    """Every place with hours, found by where it is."""

    def __init__(self):
        self._by_cell = collections.defaultdict(list)

    def add(self, hours):
        self._by_cell[cell_of(hours.latitude, hours.longitude)].append(hours)

    def _list_near(self, place):
        """Returns all hours in the place's square and those around it."""
        row, column = cell_of(place.latitude, place.longitude)
        near = []
        for near_row in range(row - 1, row + 2):
            for near_column in range(column - 1, column + 2):
                near.extend(self._by_cell.get((near_row, near_column), ()))
        return near

    def find(self, place):
        """Returns the hours of a place, or None when they are not certain."""
        words = name_words(place.name)
        found = []
        for hours in self._list_near(place):
            is_same = hours.name_words == words and fits_kind(hours.kind, place.category_name)
            if is_same and meters_between(hours, place) <= FURTHEST_METERS and hours.week not in found:
                found.append(hours.week)
        # Two places with one name and other hours: nobody can tell which it is.
        return found[0] if len(found) == 1 else None


def read_osm_hours(road_files):
    """Reads the hours from files by state code, like {"IA": "iowa.osm.pbf"}."""
    nearby = HoursNearby()
    for path in road_files.values():
        entities = osmium.osm.NODE | osmium.osm.WAY
        has_hours = osmium.filter.KeyFilter("opening_hours")
        for feature in osmium.FileProcessor(path, entities).with_locations().with_filter(has_hours):
            tags = dict(feature.tags)
            week = read_hours(tags["opening_hours"])
            middle = middle_of(feature)
            words = name_words(tags.get("name", ""))
            if week is not None and middle is not None and words:
                nearby.add(NamedHours(words, kind_of(tags), week, *middle))
    return nearby


def with_hours(places, nearby):
    """Yields the places, with their hours where they are certain."""
    for place in places:
        week = nearby.find(place)
        if week is not None:
            place = dataclasses.replace(place, hours=json.dumps(week))
        yield place
