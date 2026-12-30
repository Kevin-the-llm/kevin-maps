"""Downloads the public files that a map is built from."""

import datetime
import hashlib
import time
import urllib.error
import urllib.request

import pyarrow.fs as filesystems

ROADS_URL = "https://download.geofabrik.de/north-america/us"
MAP_URL = "https://build.protomaps.com"
OVERTURE_RELEASES = "overturemaps-us-west-2/release"

# Protomaps refuses a program that only says it is Python.
HEADERS = {"User-Agent": "kevin-maps"}

CHUNK_BYTES = 1024 * 1024
TIMEOUT_SECONDS = 60
TRIES = 3
SECONDS_BETWEEN_TRIES = 30
# Protomaps publishes a map a day, and keeps each for about a week.
OLDEST_MAP_DAYS = 6


def open_url(url, method="GET"):
    """Asks for a URL, and says which program asks."""
    request = urllib.request.Request(url, method=method, headers=HEADERS)
    return urllib.request.urlopen(request, timeout=TIMEOUT_SECONDS)


def fetch(url, path):
    """Writes the file at a URL to a path. Returns its MD5."""
    checksum = hashlib.md5(usedforsecurity=False)
    with open_url(url) as response, open(path, "wb") as file:
        while chunk := response.read(CHUNK_BYTES):
            checksum.update(chunk)
            file.write(chunk)
    return checksum.hexdigest()


def fetch_roads(state, path):
    """Downloads a state's OpenStreetMap file, and checks that it is whole."""
    url = f"{ROADS_URL}/{state}-latest.osm.pbf"
    with open_url(f"{url}.md5") as response:
        expected_checksum = response.read(1024).decode().split()[0]
    if fetch(url, path) != expected_checksum:
        raise OSError(f"The roads of {state} did not arrive whole")


def download_roads(state, path):
    """Downloads a state's roads, and tries again when the connection breaks."""
    for tries_left in reversed(range(TRIES)):
        try:
            fetch_roads(state, path)
            return
        except OSError:
            if tries_left == 0:
                raise
            time.sleep(SECONDS_BETWEEN_TRIES)


def exists(url):
    """Says whether there is a file at a URL."""
    try:
        with open_url(url, method="HEAD"):
            return True
    except urllib.error.HTTPError as error:
        error.close()
        return False


def newest_map_url(today):
    """Finds the newest map of the whole planet."""
    for days_ago in range(OLDEST_MAP_DAYS + 1):
        date = today - datetime.timedelta(days=days_ago)
        url = f"{MAP_URL}/{date:%Y%m%d}.pmtiles"
        if exists(url):
            return url
    raise SystemExit("Protomaps has no map of the last week")


def open_overture():
    """Opens Overture's public files, which need no account."""
    return filesystems.S3FileSystem(anonymous=True, region="us-west-2")


def newest_overture_release(overture):
    """Finds the newest release of places and addresses."""
    folders = overture.get_file_info(filesystems.FileSelector(OVERTURE_RELEASES))
    # The names start with the date, like 2026-12-16.0.
    return max(folder.path for folder in folders)
