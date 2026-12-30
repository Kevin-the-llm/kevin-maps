"""Reads restrooms and charging stations from OpenStreetMap's files.

Overture, where every other place comes from, has almost none of them.
"""

import osmium

from kevinmaps.search.index import Place

# Volunteers entered these by hand, so they are as sure as Overture's best.
CONFIDENCE = 0.9
NOT_PUBLIC = {"private", "no", "customers", "permit", "employees"}

# For each tag: the name for people, and every word that somebody may search for.
KINDS = {
    ("amenity", "toilets"): ("Restroom", "restroom bathroom public toilet"),
    ("highway", "rest_area"): ("Rest area", "rest area restroom bathroom public toilet"),
    ("amenity", "charging_station"): ("Charging station", "ev charging station electric car charger"),
}


def kind_of(tags):
    """Returns the name and the words of a feature's kind, or None."""
    for (key, value), kind in KINDS.items():
        if tags.get(key) == value:
            return kind
    return None


def place_from_tags(tags, state, latitude, longitude):
    """Makes a place, or None for one that is of another kind or not public."""
    kind = kind_of(tags)
    if kind is None or tags.get("access") in NOT_PUBLIC:
        return None
    category_name, category = kind
    street = f"{tags.get('addr:housenumber', '')} {tags.get('addr:street', '')}".strip()
    return Place(
        name=tags.get("name") or tags.get("operator") or category_name,
        category=category,
        category_name=category_name,
        address=street,
        city=tags.get("addr:city", ""),
        state=state,
        postcode=tags.get("addr:postcode", ""),
        phone=tags.get("phone", ""),
        website=tags.get("website", ""),
        confidence=CONFIDENCE,
        latitude=latitude,
        longitude=longitude,
    )


def middle_of(feature):
    """Returns the latitude and longitude of a point, or the middle of a building
    or a lot. None when the file lacks its corners."""
    if feature.is_node():
        return feature.location.lat, feature.location.lon
    corners = [node.location for node in feature.nodes if node.location.valid()]
    if not corners:
        return None
    latitude = sum(corner.lat for corner in corners) / len(corners)
    longitude = sum(corner.lon for corner in corners) / len(corners)
    return latitude, longitude


def read_osm_places(road_files):
    """Reads the places from files by state code, like {"IA": "iowa.osm.pbf"}."""
    wanted_tags = osmium.filter.TagFilter(*KINDS)
    # Two states' files both hold what is at their border.
    seen = set()
    for state, path in road_files.items():
        entities = osmium.osm.NODE | osmium.osm.WAY
        features = osmium.FileProcessor(path, entities).with_locations().with_filter(wanted_tags)
        for feature in features:
            key = (feature.type_str(), feature.id)
            middle = middle_of(feature)
            if key in seen or middle is None:
                continue
            seen.add(key)
            place = place_from_tags(dict(feature.tags), state, *middle)
            if place is not None:
                yield place
