"""Builds the search file.

python -m mapbuild.build_search --places PATH --addresses PATH --towns PATH --box W,S,E,N --output search.sqlite
"""

import argparse
import os

from kevinmaps.search.index import add_addresses, add_places, add_towns, create_search_file, finish_search_file
from mapbuild.osm_hours import HoursNearby, with_hours
from mapbuild.overture import read_addresses, read_places, read_towns


def read_box(text):
    """Reads "west,south,east,north"."""
    box = [float(part) for part in text.split(",")]
    if len(box) != 4:
        raise argparse.ArgumentTypeError("A box is west,south,east,north")
    return box


def read_arguments():
    """Reads the command line."""
    parser = argparse.ArgumentParser(description="Builds the search file from Overture's data.")
    parser.add_argument("--places", required=True, help="a file or folder of Overture places")
    parser.add_argument("--addresses", required=True, help="a file or folder of Overture addresses")
    parser.add_argument("--towns", required=True, help="a file or folder of Overture divisions")
    parser.add_argument("--box", required=True, type=read_box, help="west,south,east,north")
    parser.add_argument("--output", required=True, help="the search file to write")
    return parser.parse_args()


def build(
        places_path, addresses_path, towns_path, box, output_path, filesystem=None, more_places=(), hours=None):
    """Writes a finished search file, or leaves none. More places are those that
    Overture lacks, and the hours are for all of them."""
    unfinished_path = f"{output_path}.unfinished"
    if os.path.exists(unfinished_path):
        os.remove(unfinished_path)
    connection = create_search_file(unfinished_path)
    hours = hours or HoursNearby()
    add_places(connection, with_hours(read_places(places_path, filesystem, box), hours))
    add_places(connection, with_hours(more_places, hours))
    add_addresses(connection, read_addresses(addresses_path, filesystem, box))
    add_towns(connection, read_towns(towns_path, filesystem, box))
    finish_search_file(connection)
    os.replace(unfinished_path, output_path)


def main():
    """Builds the search file that the command line asks for."""
    arguments = read_arguments()
    build(arguments.places, arguments.addresses, arguments.towns, arguments.box, arguments.output)


if __name__ == "__main__":
    main()
