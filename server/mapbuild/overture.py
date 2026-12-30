"""Reads places, addresses and towns from Overture's public files, a batch at a time."""

import pyarrow.compute as compute
import pyarrow.dataset as dataset

from kevinmaps.search.index import STATE_NAMES
from mapbuild.rows import (
    address_from_row,
    place_from_row,
    town_from_row,
    usual_cities,
    with_cities,
    without_repeats,
)

PLACE_COLUMNS = [
    "geometry",
    "confidence",
    "websites",
    "phones",
    "addresses",
    "names",
    "operating_status",
    "basic_category",
    "taxonomy",
]
ADDRESS_COLUMNS = ["geometry", "street", "number", "postcode", "postal_city", "address_levels"]
TOWN_COLUMNS = ["geometry", "names", "region", "subtype", "class", "population"]


def inside_box(box):
    """Makes the filter for a box of west, south, east and north."""
    west, south, east, north = box
    longitude = compute.field("bbox", "xmin")
    latitude = compute.field("bbox", "ymin")
    return (longitude >= west) & (longitude <= east) & (latitude >= south) & (latitude <= north)


def read_rows(path, filesystem, columns, box):
    """Yields each row of the files at a path that lies in the box."""
    files = dataset.dataset(path, filesystem=filesystem, format="parquet")
    for batch in files.to_batches(columns=columns, filter=inside_box(box)):
        yield from batch.to_pylist()


def read_places(path, filesystem, box, states=frozenset(STATE_NAMES)):
    """Yields the places of some states."""
    for row in read_rows(path, filesystem, PLACE_COLUMNS, box):
        place = place_from_row(row, states)
        if place is not None:
            yield place


def read_towns(path, filesystem, box, states=frozenset(STATE_NAMES)):
    """Yields the towns of some states."""
    for row in read_rows(path, filesystem, TOWN_COLUMNS, box):
        town = town_from_row(row, states)
        if town is not None:
            yield town


def read_raw_addresses(path, filesystem, box, states):
    """Yields the addresses of some states as they are written."""
    for row in read_rows(path, filesystem, ADDRESS_COLUMNS, box):
        address = address_from_row(row, states)
        if address is not None:
            yield address


def read_addresses(path, filesystem, box, states=frozenset(STATE_NAMES)):
    """Yields the addresses of some states, with their cities filled in."""
    # Two passes over the files take far less memory than one list of them all.
    usual = usual_cities(read_raw_addresses(path, filesystem, box, states))
    addresses = read_raw_addresses(path, filesystem, box, states)
    yield from without_repeats(with_cities(addresses, usual))
