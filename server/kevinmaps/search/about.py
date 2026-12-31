"""Finds what the map knows about one place, for a question to Kevin like
"what is at 12 Main St?"."""

import dataclasses

from kevinmaps.search.find import Result, looks_like_address, search
from kevinmaps.search.words import search_words, split_words
from kevinmaps.search.written import ROOM, find_written_place

# What people want to have near a house: the search, and the word that the
# category of what it finds must have.
KINDS_NEAR_A_HOUSE = {
    "grocery store": "grocery",
    "gas station": "gas",
    "restaurant": "restaurant",
    "park": "park",
}
NEAR_KM = 5
MOST_AT_ADDRESS = 5
MOST_OTHERS = 3


@dataclasses.dataclass
class AboutPlace:
    """A place, and what is around it."""

    place: Result
    # The businesses in the same house.
    at_address: list[Result]
    # One of each kind, for a house only.
    nearby: list[Result]
    # What the words can also mean.
    others: list[Result]


def find_best(connection, text, latitude, longitude):
    """Returns the place that the text means, and what else it can mean."""
    results = search(connection, text, latitude, longitude)
    written_place = find_written_place(connection, text, latitude, longitude)
    if written_place is not None:
        return written_place, results
    # A wrong house is worse than none.
    if not results or looks_like_address(search_words(text)):
        return None, []
    return results[0], results


def is_house(place):
    """Returns whether this is only an address. A town has a category."""
    return place.kind == "address" and not place.category_name


def is_same_place(place, other):
    """Returns whether two results are the same line on the map."""
    return (place.name, place.address, place.city) == (other.name, other.address, other.city)


def is_at_address(place, house_address, city):
    """Returns whether a place is in the house. Its address can end with a suite."""
    house_words = split_words(house_address)
    return place.city == city and split_words(place.address)[: len(house_words)] == house_words


def find_at_address(connection, place):
    """Lists the other businesses in the same house."""
    has_number = place.address[:1].isdigit()
    if not has_number:
        return []
    # With its suite, a business would only find itself.
    house_address = ROOM.sub("", place.address)
    found = []
    text = f"{house_address} {place.city}"
    for result in search(connection, text, place.latitude, place.longitude, most_results=50):
        is_in_house = result.kind == "place" and is_at_address(result, house_address, place.city)
        if is_in_house and not is_same_place(result, place):
            found.append(result)
    return found[:MOST_AT_ADDRESS]


def find_nearby(connection, house):
    """Lists the best place near a house for each kind that people want there."""
    nearby = []
    for text, category_word in KINDS_NEAR_A_HOUSE.items():
        for result in search(connection, text, house.latitude, house.longitude):
            is_kind = category_word in split_words(result.category_name)
            if result.kind == "place" and is_kind and result.distance_km <= NEAR_KM:
                nearby.append(result)
                break
    return nearby


def find_about(connection, text, latitude, longitude):
    """Returns what the map knows about the place in the text, or None."""
    place, results = find_best(connection, text, latitude, longitude)
    if place is None:
        return None
    at_address = find_at_address(connection, place)
    others = []
    for result in results:
        is_shown = is_same_place(result, place) or any(is_same_place(result, other) for other in at_address)
        if not is_shown:
            others.append(result)
    nearby = find_nearby(connection, place) if is_house(place) else []
    return AboutPlace(place, at_address, nearby, others[:MOST_OTHERS])
