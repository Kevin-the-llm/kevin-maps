"""Finds places along a route, for somebody who is on the way."""

import math
from dataclasses import dataclass

from kevinmaps.search.find import (
    KM_PER_DEGREE,
    Result,
    corrected_words,
    is_kind_of_place,
    match_expression,
    place_result,
)
from kevinmaps.search.words import joined_words, search_words, split_words

# The route is cut into short pieces, so its nearest point is a good enough
# distance. The cells are wider than the longest way off the route.
PIECE_KM = 0.25
CELL_DEGREES = 0.05
# Closer than this, it is too late to turn off.
SHORTEST_AHEAD_KM = 0.3
NEIGHBOR_KM = 0.1
MOST_COMPARED = 100
# One kilometer off the route costs about as much time as three along it.
OFF_ROUTE_COST = 3


@dataclass
class PlaceAhead:
    """A place near the route, and where on the route it comes."""

    place: Result
    km_ahead: float
    km_off_route: float


@dataclass
class RoutePiece:
    """A point on the route, and how far ahead it is."""

    latitude: float
    longitude: float
    km_ahead: float


def km_between(latitude, longitude, other_latitude, other_longitude):
    """The distance in a straight line, good enough for short ways."""
    north = (other_latitude - latitude) * KM_PER_DEGREE
    east = (other_longitude - longitude) * KM_PER_DEGREE * math.cos(math.radians(latitude))
    return math.hypot(north, east)


def distances_ahead(route):
    """Lists how far ahead each point of the route is, in kilometers."""
    distances = [0.0]
    for before, after in zip(route, route[1:]):
        distances.append(distances[-1] + km_between(*before, *after))
    return distances


def cut_route(route):
    """Cuts the route into pieces of at most PIECE_KM."""
    distances = distances_ahead(route)
    pieces = [RoutePiece(*route[0], 0.0)]
    for position in range(1, len(route)):
        start_latitude, start_longitude = route[position - 1]
        end_latitude, end_longitude = route[position]
        length = distances[position] - distances[position - 1]
        piece_count = max(1, math.ceil(length / PIECE_KM))
        for number in range(1, piece_count + 1):
            share = number / piece_count
            pieces.append(RoutePiece(
                latitude=start_latitude + (end_latitude - start_latitude) * share,
                longitude=start_longitude + (end_longitude - start_longitude) * share,
                km_ahead=distances[position - 1] + length * share,
            ))
    return pieces


def cell_of(latitude, longitude):
    """Names the square of the map that holds a point."""
    return math.floor(latitude / CELL_DEGREES), math.floor(longitude / CELL_DEGREES)


def pieces_by_cell(pieces):
    """Sorts the pieces into cells, so a place is compared with few of them."""
    cells = {}
    for piece in pieces:
        cells.setdefault(cell_of(piece.latitude, piece.longitude), []).append(piece)
    return cells


def nearest_piece(cells, latitude, longitude):
    """Returns the nearest piece in the cells around a point, and its distance.
    The piece is None when the route is far away."""
    row, column = cell_of(latitude, longitude)
    nearest = None
    nearest_km = math.inf
    for near_row in range(row - 1, row + 2):
        for near_column in range(column - 1, column + 2):
            for piece in cells.get((near_row, near_column), []):
                kilometers = km_between(latitude, longitude, piece.latitude, piece.longitude)
                if kilometers < nearest_km:
                    nearest = piece
                    nearest_km = kilometers
    return nearest, nearest_km


def rows_around_route(connection, words, pieces):
    """Reads the places that have every word, in the box around the route."""
    latitudes = [piece.latitude for piece in pieces]
    longitudes = [piece.longitude for piece in pieces]
    query = """
        SELECT places.*, 0 AS square_degrees FROM places
        WHERE id IN (SELECT rowid FROM place_words WHERE place_words MATCH :match)
        AND latitude BETWEEN :south AND :north
        AND longitude BETWEEN :west AND :east
    """
    values = {
        "match": match_expression(words),
        "south": min(latitudes) - CELL_DEGREES,
        "north": max(latitudes) + CELL_DEGREES,
        "west": min(longitudes) - CELL_DEGREES,
        "east": max(longitudes) + CELL_DEGREES,
    }
    return connection.execute(query, values)


def is_named(row, words):
    """Says whether the words are in the name, and not only in the street or city."""
    name_words = split_words(row["name"]) + joined_words(row["name"])
    if not all(word in name_words for word in words[:-1]):
        return False
    return any(name_word.startswith(words[-1]) for name_word in name_words)


def with_the_exact_name(places, words):
    """Keeps only the places with just this name, if there are any. "Casey's"
    means the stores, and not a dentist called Casey."""
    exact = [found for found in places if split_words(found.place.name) == words]
    return exact or places


def places_for_words(connection, words, pieces, most_km_off_route):
    """Finds the places that fit the words and are near the route."""
    cells = pieces_by_cell(pieces)
    kinds = []
    named = []
    for row in rows_around_route(connection, words, pieces):
        piece, km_off_route = nearest_piece(cells, row["latitude"], row["longitude"])
        if km_off_route > most_km_off_route or piece.km_ahead < SHORTEST_AHEAD_KM:
            continue
        found = PlaceAhead(place_result(row, words), piece.km_ahead, km_off_route)
        if is_kind_of_place(row, words):
            kinds.append(found)
        elif is_named(row, words):
            named.append(found)
    if kinds:
        return kinds + named
    return with_the_exact_name(named, words)


def without_neighbors(places):
    """Keeps one place of those side by side. Often they are one place with an old
    and a new name, and three choices at one corner are no choice."""
    kept = []
    for found in places:
        is_neighbor = False
        for other in kept:
            kilometers = km_between(
                found.place.latitude, found.place.longitude, other.place.latitude, other.place.longitude)
            if kilometers < NEIGHBOR_KM:
                is_neighbor = True
        if not is_neighbor:
            kept.append(found)
    return kept


def find_along_route(connection, text, route, most_km_off_route, most_results):
    """Finds the next places near a route, a list of (latitude, longitude) that
    starts where the person is."""
    words = search_words(text)
    if not words:
        return []
    pieces = cut_route(route)
    places = places_for_words(connection, words, pieces, most_km_off_route)
    if not places:
        corrected = corrected_words(connection, words)
        if corrected != words:
            places = places_for_words(connection, corrected, pieces, most_km_off_route)
    places.sort(key=lambda found: found.km_ahead + OFF_ROUTE_COST * found.km_off_route)
    # Only the first ones are compared with each other, because a city has thousands.
    return without_neighbors(places[:MOST_COMPARED])[:most_results]
