"""Builds the map file from a cutout of the Protomaps planet file.

pmtiles extract https://build.protomaps.com/DATE.pmtiles cutout.pmtiles --region region.geojson
python -m mapbuild.build_map --cutout cutout.pmtiles --output map.sqlite
"""

import argparse
import os

from pmtiles.reader import MmapSource, Reader, all_tiles
from pmtiles.tile import Compression, TileType

from kevinmaps.mapfile import add_tile, create_map_file, finish_map_file


def read_arguments():
    """Reads the command line."""
    parser = argparse.ArgumentParser(description="Builds the map file from a Protomaps cutout.")
    parser.add_argument("--cutout", required=True, help="a .pmtiles file of the region")
    parser.add_argument("--output", required=True, help="the map file to write")
    return parser.parse_args()


def check_format(header):
    """Stops if the tiles are not what the server says it sends."""
    if header["tile_type"] != TileType.MVT or header["tile_compression"] != Compression.GZIP:
        raise SystemExit("Expected gzipped vector tiles")


def build(cutout_path, output_path):
    """Writes a finished map file, or leaves none."""
    unfinished_path = f"{output_path}.unfinished"
    if os.path.exists(unfinished_path):
        os.remove(unfinished_path)
    with open(cutout_path, "rb") as cutout:
        read_bytes = MmapSource(cutout)
        check_format(Reader(read_bytes).header())
        connection = create_map_file(unfinished_path)
        for (zoom, x, y), content in all_tiles(read_bytes):
            add_tile(connection, zoom, x, y, content)
        finish_map_file(connection)
    os.replace(unfinished_path, output_path)


def main():
    """Builds the map file that the command line asks for."""
    arguments = read_arguments()
    build(arguments.cutout, arguments.output)


if __name__ == "__main__":
    main()
