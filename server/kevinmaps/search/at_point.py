"""Finds what is at one spot of the map, for somebody who tapped or held it."""

import math

from kevinmaps.search.find import KM_PER_DEGREE, address_result, nearest_rows, place_result
from kevinmaps.search.words import search_words, split_words

# The label of a big park can be far from where the search file has the park.
SAME_PLACE_KM = 0.5
# A house stands a little away from where its yard ends.
NEAR_ADDRESS_KM = 0.08


def find_named_place(connection, name, latitude, longitude):
    """Returns the nearest place with all words of a name, or None."""
    words = search_words(name)
    if not words:
        return None
    for row in nearest_rows(connection, "places", words, latitude, longitude):
        place = place_result(row, words)
        if place.distance_km > SAME_PLACE_KM:
            return None
        # The words can also be in the address, like "Elm" of "12 Elm Street".
        name_words = split_words(place.name)
        if all(word in name_words for word in split_words(name)):
            return place
    return None


def can_find_addresses(connection):
    """Says whether the addresses have an index by place. A map from before that
    stays in use until the next build, and would take many seconds."""
    query = "SELECT 1 FROM sqlite_master WHERE name = 'addresses_by_place'"
    return connection.execute(query).fetchone() is not None


def find_nearest_address(connection, latitude, longitude):
    """Returns the address at a point, or None when no house is near."""
    if not can_find_addresses(connection):
        return None
    scale = math.cos(math.radians(latitude))
    near_degrees = NEAR_ADDRESS_KM / KM_PER_DEGREE
    query = """
        SELECT addresses.*,
            (latitude - :latitude) * (latitude - :latitude)
            + (longitude - :longitude) * (longitude - :longitude) * :scale * :scale AS square_degrees
        FROM addresses
        WHERE latitude BETWEEN :latitude - :near_degrees AND :latitude + :near_degrees
        AND square_degrees <= :near_degrees * :near_degrees
        ORDER BY square_degrees
        LIMIT 1
    """
    values = {"latitude": latitude, "longitude": longitude, "scale": scale, "near_degrees": near_degrees}
    row = connection.execute(query, values).fetchone()
    if row is None:
        return None
    return address_result(row, split_words(row["number"]))


def find_at_point(connection, name, latitude, longitude):
    """Returns the place with this name at a point, else the address there, or
    None. The name is empty when nothing is written there."""
    place = find_named_place(connection, name, latitude, longitude)
    return place or find_nearest_address(connection, latitude, longitude)
