"""Turns Overture's rows into places and addresses."""

import string
import struct
from collections import Counter, defaultdict

from kevinmaps.search.index import Address, Place, Town

# Overture is less than half sure that places below this still exist.
LEAST_CONFIDENCE = 0.5
# Overture's other localities are townships, which nobody drives to.
TOWN_SIZES = {"city", "town", "village", "hamlet"}


def read_point(geometry):
    """Reads longitude and latitude from a little-endian WKB point."""
    byte_order, geometry_type, longitude, latitude = struct.unpack("<BIdd", geometry[:21])
    if byte_order != 1 or geometry_type != 1:
        raise ValueError("Expected a little-endian point")
    return longitude, latitude


def state_code(region):
    """Turns "US-IA" into "IA"."""
    return (region or "").removeprefix("US-")


def category_text(row):
    """Joins the broad and the narrow category, like "restaurant pizza restaurant"."""
    broad = row["basic_category"] or ""
    narrow = (row["taxonomy"] or {}).get("primary") or ""
    if narrow == broad:
        narrow = ""
    return f"{broad} {narrow}".replace("_", " ").strip()


def category_name(row):
    """Names the narrow category for people, like "Pizza restaurant"."""
    narrow = (row["taxonomy"] or {}).get("primary") or ""
    name = narrow or row["basic_category"] or ""
    return name.replace("_", " ").capitalize()


def first_of(values):
    """Returns the first value of a list that may be missing."""
    return values[0] if values else ""


def place_from_row(row, states):
    """Makes a place, or None for one that is closed, unsure or elsewhere."""
    name = (row["names"] or {}).get("primary")
    address = first_of(row["addresses"]) or {}
    state = state_code(address.get("region"))
    if not name or state not in states:
        return None
    if row["operating_status"] == "permanently_closed" or row["confidence"] < LEAST_CONFIDENCE:
        return None
    longitude, latitude = read_point(row["geometry"])
    return Place(
        name=name,
        category=category_text(row),
        category_name=category_name(row),
        address=address.get("freeform") or "",
        city=address.get("locality") or "",
        state=state,
        postcode=address.get("postcode") or "",
        phone=first_of(row["phones"]),
        website=first_of(row["websites"]),
        confidence=row["confidence"],
        latitude=latitude,
        longitude=longitude,
    )


def town_from_row(row, states):
    """Makes a town, or None for a district, a township or one elsewhere."""
    name = (row["names"] or {}).get("primary")
    state = state_code(row["region"])
    if not name or state not in states:
        return None
    if row["subtype"] != "locality" or row["class"] not in TOWN_SIZES:
        return None
    longitude, latitude = read_point(row["geometry"])
    return Town(
        name=name,
        size_name=row["class"],
        state=state,
        population=row["population"] or 0,
        latitude=latitude,
        longitude=longitude,
    )


def address_city(row):
    """Finds the city, which the counties write in two different columns."""
    levels = row["address_levels"] or []
    if len(levels) > 1 and levels[1]["value"]:
        return string.capwords(levels[1]["value"])
    return string.capwords(row["postal_city"] or "")


def address_from_row(row, states):
    """Makes an address, or None for one without a number or elsewhere."""
    levels = row["address_levels"] or []
    state = levels[0]["value"] if levels else ""
    if state not in states or not row["number"] or not row["street"]:
        return None
    longitude, latitude = read_point(row["geometry"])
    return Address(
        number=row["number"],
        street=string.capwords(row["street"]),
        city=address_city(row),
        state=state,
        postcode=row["postcode"] or "",
        latitude=latitude,
        longitude=longitude,
    )


def usual_cities(addresses):
    """Finds the most common city of each postcode."""
    cities_by_postcode = defaultdict(Counter)
    for address in addresses:
        if address.city and address.postcode:
            cities_by_postcode[address.postcode][address.city] += 1
    usual = {}
    for postcode, cities in cities_by_postcode.items():
        usual[postcode] = cities.most_common(1)[0][0]
    return usual


def with_cities(addresses, usual):
    """Gives an address without a city the usual city of its postcode."""
    for address in addresses:
        if not address.city:
            address.city = usual.get(address.postcode, "")
        yield address


def without_repeats(addresses):
    """Keeps one of each address. The flats of a building all repeat it."""
    # Only hashes are kept: seven states have millions of addresses.
    seen = set()
    for address in addresses:
        key = hash((address.number, address.street, address.city, address.state))
        if key not in seen:
            seen.add(key)
            yield address
