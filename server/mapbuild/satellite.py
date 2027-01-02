"""Downloads photos of Iowa from above, and cuts them into the tiles of a map.

python -m mapbuild.satellite

The photos are from the U.S. Geological Survey. They are in the public domain, and
need no login. The state gets new ones every two or three years. So this runs apart
from the monthly map, and ends at once when it already has the newest.

It takes a day or more. When it stops in the middle, the next run goes on from there.
While the survey's server is down, it waits. Whoever starts it sets when to give up.
"""

import concurrent.futures
import contextlib
import fcntl
import io
import json
import math
import os
import sqlite3
import time
import urllib.parse

from PIL import Image

from kevinmaps.mapfile import SCHEMA, add_tile, read_photo_year, read_tile, write_photo_year
from mapbuild import download
from mapbuild.monthly import DEFAULT_DATA_FOLDER

PHOTOS_URL = "https://imagery.nationalmap.gov/arcgis/rest/services/USGSNAIPImagery/ImageServer"
FOLDER = "satellite"
FINISHED_FILE = "satellite.sqlite"

# A little outside of Iowa's border, as (longitude, latitude).
OUTLINE = [
    (-96.70, 43.55), (-91.15, 43.55), (-91.00, 42.75), (-90.58, 42.55), (-90.08, 41.95),
    (-90.25, 41.70), (-90.98, 41.20), (-90.88, 40.90), (-91.35, 40.33), (-91.80, 40.55),
    (-95.83, 40.53), (-95.80, 41.00), (-95.98, 41.70), (-96.30, 42.30), (-96.60, 42.55)]

TILE_PIXELS = 512
# One pixel is about 0.9 meters there. One zoom more would take four times the space.
BEST_ZOOM = 16
FIRST_ZOOM = 5
# One photo is as big as a tile at this zoom, and holds 16 of the best tiles.
PHOTO_ZOOM = 14
PHOTO_PIXELS = TILE_PIXELS * 2 ** (BEST_ZOOM - PHOTO_ZOOM)
# The photo only makes the way here. Its own tiles are smaller.
DOWNLOAD_QUALITY = 90
TILE_QUALITY = 60
# The server is public, and slow on some days. So this stays gentle.
DOWNLOADS_AT_ONCE = 4
PHOTOS_BETWEEN_SAVES = 40
MINUTES_OF_REST = 15
# What can go wrong with an answer. A picture that Pillow can't read is an OSError too.
ANSWER_ERRORS = (OSError, ValueError, KeyError)
# Half of the world's width in the map's own meters.
HALF_WORLD = math.pi * 6378137


def tile_at(longitude, latitude, zoom):
    """Returns the x and y of the tile that holds a position."""
    tiles_across = 2**zoom
    x = (longitude + 180) / 360 * tiles_across
    y = (1 - math.asinh(math.tan(math.radians(latitude))) / math.pi) / 2 * tiles_across
    return math.floor(x), math.floor(y)


def corner_of(x, y, zoom):
    """Returns the longitude and latitude of a tile's top left corner."""
    tiles_across = 2**zoom
    latitude = math.degrees(math.atan(math.sinh(math.pi * (1 - 2 * y / tiles_across))))
    return x / tiles_across * 360 - 180, latitude


def is_in_iowa(longitude, latitude):
    """Counts how often a line to the west crosses the outline. Odd is inside."""
    is_inside = False
    for (start_x, start_y), (end_x, end_y) in zip(OUTLINE, OUTLINE[1:] + OUTLINE[:1]):
        if (start_y > latitude) == (end_y > latitude):
            continue
        crossing = start_x + (latitude - start_y) / (end_y - start_y) * (end_x - start_x)
        if crossing < longitude:
            is_inside = not is_inside
    return is_inside


def list_photos():
    """Lists the x and y of each photo with a corner in Iowa, from north to south."""
    longitudes = [point[0] for point in OUTLINE]
    latitudes = [point[1] for point in OUTLINE]
    first_x, first_y = tile_at(min(longitudes), max(latitudes), PHOTO_ZOOM)
    last_x, last_y = tile_at(max(longitudes), min(latitudes), PHOTO_ZOOM)
    photos = []
    for y in range(first_y, last_y + 1):
        for x in range(first_x, last_x + 1):
            corners = [(x, y), (x + 1, y), (x, y + 1), (x + 1, y + 1)]
            if any(is_in_iowa(*corner_of(*corner, PHOTO_ZOOM)) for corner in corners):
                photos.append((x, y))
    return photos


def ask(path, question, read):
    """Asks the survey's server, and returns what read makes of the answer. Tries again
    when the connection breaks or the server answers with an error."""
    url = f"{PHOTOS_URL}/{path}?{urllib.parse.urlencode(question)}"
    for tries_left in reversed(range(download.TRIES)):
        try:
            with download.open_url(url) as response:
                return read(response.read())
        except ANSWER_ERRORS:
            if tries_left == 0:
                raise
            time.sleep(download.SECONDS_BETWEEN_TRIES)
    return None


def read_newest_year(content):
    """Reads the newest year out of the survey's list."""
    return max(int(feature["attributes"]["Year"]) for feature in json.loads(content)["features"])


def rest():
    """Waits until the survey's server had some time to recover."""
    print(f"The survey's server is down. Waiting {MINUTES_OF_REST} minutes", flush=True)
    time.sleep(MINUTES_OF_REST * 60)


def newest_year():
    """Returns the year of the newest photos of Iowa."""
    question = {
        "where": "State='IA'", "returnDistinctValues": "true", "outFields": "Year",
        "returnGeometry": "false", "f": "json"}
    while True:
        try:
            return ask("query", question, read_newest_year)
        except ANSWER_ERRORS as error:
            print(f"The newest year did not arrive: {error!r}", flush=True)
            rest()


def read_photo(content):
    """Opens a picture, all of it, so that a broken one fails here."""
    return Image.open(io.BytesIO(content)).convert("RGB")


def download_photo(x, y):
    """Downloads the photo of one tile at the photos' zoom."""
    meters = 2 * HALF_WORLD / 2**PHOTO_ZOOM
    west = x * meters - HALF_WORLD
    north = HALF_WORLD - y * meters
    question = {
        "bbox": f"{west},{north - meters},{west + meters},{north}", "bboxSR": 3857, "imageSR": 3857,
        "size": f"{PHOTO_PIXELS},{PHOTO_PIXELS}", "format": "jpg", "compressionQuality": DOWNLOAD_QUALITY,
        "interpolation": "RSP_BilinearInterpolation", "f": "image"}
    return ask("exportImage", question, read_photo)


def pack(tile):
    """Writes a tile as a small picture."""
    file = io.BytesIO()
    tile.save(file, "WEBP", quality=TILE_QUALITY)
    return file.getvalue()


def cut_photo(photo, x, y):
    """Lists the tiles of a photo at each of its zooms, as (zoom, x, y, content)."""
    tiles = []
    for zoom in range(PHOTO_ZOOM, BEST_ZOOM + 1):
        across = 2 ** (zoom - PHOTO_ZOOM)
        picture = photo.resize((across * TILE_PIXELS, across * TILE_PIXELS))
        for row in range(across):
            for column in range(across):
                left = column * TILE_PIXELS
                top = row * TILE_PIXELS
                tile = picture.crop((left, top, left + TILE_PIXELS, top + TILE_PIXELS))
                tiles.append((zoom, x * across + column, y * across + row, pack(tile)))
    return tiles


def make_tiles(position):
    """Downloads and cuts the photo at a position. Returns no tiles when it does not
    arrive, so that one slow photo doesn't end a run of a day."""
    try:
        photo = download_photo(*position)
    except ANSWER_ERRORS as error:
        print(f"Photo {position} did not arrive: {error!r}", flush=True)
        return []
    return cut_photo(photo, *position)


def open_unfinished(path):
    """Opens the file of an earlier run, or a new one."""
    is_new = not os.path.exists(path)
    connection = sqlite3.connect(path)
    if is_new:
        connection.executescript(SCHEMA)
    return connection


def list_missing(connection):
    """Lists the photos that the file lacks."""
    known = set(connection.execute("SELECT x, y FROM tiles WHERE zoom = ?", (PHOTO_ZOOM,)))
    missing = [photo for photo in list_photos() if photo not in known]
    print(f"{len(missing)} photos to download, {len(known)} are there", flush=True)
    return missing


def add_group(connection, downloads, group):
    """Downloads and saves a few photos. Returns how many arrived."""
    arrived = 0
    for tiles in downloads.map(make_tiles, group):
        if tiles:
            arrived += 1
        for tile in tiles:
            add_tile(connection, *tile)
    connection.commit()
    return arrived


def add_missing(connection, missing):
    """Downloads these photos. Skips one that does not arrive. When a full group does
    not, the survey's server is down: then it rests, and asks for the same group again."""
    with concurrent.futures.ThreadPoolExecutor(DOWNLOADS_AT_ONCE) as downloads:
        # Little by little, so that finished tiles don't wait in the memory.
        for first in range(0, len(missing), PHOTOS_BETWEEN_SAVES):
            group = missing[first:first + PHOTOS_BETWEEN_SAVES]
            arrived = add_group(connection, downloads, group)
            while arrived == 0 and len(group) == PHOTOS_BETWEEN_SAVES:
                rest()
                arrived = add_group(connection, downloads, group)


def add_photos(connection):
    """Downloads every photo that the file lacks. Asks again for those that did not
    arrive, and rests first when none of them did."""
    missing = list_missing(connection)
    while missing:
        add_missing(connection, missing)
        still_missing = list_missing(connection)
        if len(still_missing) == len(missing):
            rest()
        missing = still_missing


def join_tiles(connection, zoom, x, y):
    """Makes one tile from the four below it. Iowa's edge can lack some of them, and
    stays clear there, so that the map's own ground shows."""
    joined = Image.new("RGBA", (2 * TILE_PIXELS, 2 * TILE_PIXELS))
    for column in range(2):
        for row in range(2):
            content = read_tile(connection, zoom + 1, 2 * x + column, 2 * y + row)
            if content:
                joined.paste(Image.open(io.BytesIO(content)), (column * TILE_PIXELS, row * TILE_PIXELS))
    return pack(joined.resize((TILE_PIXELS, TILE_PIXELS)))


def add_overview(connection):
    """Makes the tiles for looking at all of Iowa from far away."""
    for zoom in range(PHOTO_ZOOM - 1, FIRST_ZOOM - 1, -1):
        # An earlier run can have stopped here.
        connection.execute("DELETE FROM tiles WHERE zoom = ?", (zoom,))
        below = connection.execute("SELECT DISTINCT x / 2, y / 2 FROM tiles WHERE zoom = ?", (zoom + 1,))
        for x, y in below.fetchall():
            add_tile(connection, zoom, x, y, join_tiles(connection, zoom, x, y))
    connection.commit()


def remove_other_unfinished(folder, year):
    """Deletes what a run began for another year. It can be 14 GB, and nothing would
    finish it."""
    for name in os.listdir(folder):
        if ".unfinished" in name and not name.startswith(f"{year}."):
            os.remove(os.path.join(folder, name))


def is_only_run(folder):
    """Says whether no other run is at work, and keeps others out from now on."""
    # The handle stays open on purpose: the lock ends with the program.
    handle = os.open(folder, os.O_RDONLY)
    try:
        fcntl.flock(handle, fcntl.LOCK_EX | fcntl.LOCK_NB)
        return True
    except BlockingIOError:
        os.close(handle)
        return False


def make_satellite(data_folder):
    """Makes the file of the newest photos, and puts it in use only at the end."""
    folder = os.path.join(data_folder, FOLDER)
    finished_path = os.path.join(folder, FINISHED_FILE)
    os.makedirs(folder, exist_ok=True)
    if not is_only_run(folder):
        print("Another run downloads the photos already", flush=True)
        return
    year = newest_year()
    if read_photo_year(finished_path) == year:
        print(f"The photos of {year} are in use already", flush=True)
        return
    remove_other_unfinished(folder, year)
    unfinished_path = os.path.join(folder, f"{year}.unfinished")
    with contextlib.closing(open_unfinished(unfinished_path)) as connection:
        add_photos(connection)
        add_overview(connection)
        write_photo_year(connection, year)
    os.replace(unfinished_path, finished_path)
    print(f"The photos of {year} are in use", flush=True)


def main():
    """Reads the settings, and makes the file."""
    make_satellite(os.environ.get("KEVINMAPS_DATA_FOLDER") or DEFAULT_DATA_FOLDER)


if __name__ == "__main__":
    main()
