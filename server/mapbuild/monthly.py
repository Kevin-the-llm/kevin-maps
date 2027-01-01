"""Makes a new map from public data, tries it, and puts it in use.

python -m mapbuild.monthly

It runs once a month. When a step fails, the old map stays in use. The map
before the new one stays too, for going back.
"""

import datetime
import os
import shutil
import subprocess

from mapbuild import build_map, build_search, check_searches, download, folders, roads, speed_limits
from mapbuild.osm_hours import read_osm_hours
from mapbuild.osm_places import read_osm_places

STATES = {
    "IA": "iowa",
    "MN": "minnesota",
    "WI": "wisconsin",
    "IL": "illinois",
    "MO": "missouri",
    "NE": "nebraska",
    "SD": "south-dakota",
}
REGION_FILE = os.path.join(os.path.dirname(__file__), "region.geojson")
# The region's west, south, east and north.
REGION_BOX = [-104.06, 35.99, -86.8, 49.4]

DEFAULT_DATA_FOLDER = "/data"
DEFAULT_THREADS = 4


def download_states(work_folder):
    """Downloads OpenStreetMap's file of each state. Returns their paths."""
    road_files = {}
    for code, state in STATES.items():
        path = os.path.join(work_folder, f"{state}.osm.pbf")
        print(f"Downloading the roads of {state}", flush=True)
        download.download_roads(state, path)
        road_files[code] = path
    return road_files


def add_state_limits(road_files, work_folder):
    """Returns the road files, with Iowa's own speed limits in Iowa's file."""
    print("Adding the speed limits of the Iowa DOT", flush=True)
    new_file = os.path.join(work_folder, "iowa-with-limits.osm.pbf")
    speed_limits.add_limits(road_files["IA"], new_file, speed_limits.download_state_roads())
    return road_files | {"IA": new_file}


def make_roads(road_files, work_folder, map_folder, threads):
    """Builds and tries the road data."""
    road_files = add_state_limits(road_files, work_folder)
    roads.build_roads(list(road_files.values()), work_folder, map_folder, threads)
    roads.check_roads(map_folder)


def make_map(work_folder, map_folder, today):
    """Cuts the region out of the planet's map, and builds the map file."""
    planet_url = download.newest_map_url(today)
    print(f"Cutting the region out of {planet_url}", flush=True)
    cutout = os.path.join(work_folder, "cutout.pmtiles")
    subprocess.run(["go-pmtiles", "extract", planet_url, cutout, f"--region={REGION_FILE}"], check=True)
    build_map.build(cutout, os.path.join(map_folder, "map.sqlite"))


def make_search(road_files, map_folder):
    """Builds the search file, and tries it."""
    overture = download.open_overture()
    release = download.newest_overture_release(overture)
    print(f"Reading places and addresses from {release}", flush=True)
    search_file = os.path.join(map_folder, "search.sqlite")
    build_search.build(
        f"{release}/theme=places/type=place",
        f"{release}/theme=addresses/type=address",
        f"{release}/theme=divisions/type=division",
        REGION_BOX, search_file, overture, read_osm_places(road_files), read_osm_hours(road_files))
    check_searches.check(search_file)


def make_all(data_folder, today, threads):
    """Makes a whole new map, and puts it in use only at the end."""
    name = today.isoformat()
    old_name = folders.map_in_use(data_folder)
    if name == old_name:
        raise SystemExit("Today's map is already in use")
    map_folder = os.path.join(data_folder, folders.MAPS, name)
    work_folder = os.path.join(data_folder, folders.WORK)
    folders.make_empty_folder(map_folder)
    folders.make_empty_folder(work_folder)
    make_map(work_folder, map_folder, today)
    road_files = download_states(work_folder)
    make_search(road_files, map_folder)
    make_roads(road_files, work_folder, map_folder, threads)
    folders.use_map(data_folder, name)
    folders.remove_other_maps(data_folder, {name, old_name})
    shutil.rmtree(work_folder)
    print(f"The map of {name} is in use", flush=True)


def main():
    """Reads the settings, and makes a map."""
    data_folder = os.environ.get("KEVINMAPS_DATA_FOLDER") or DEFAULT_DATA_FOLDER
    threads = int(os.environ.get("KEVINMAPS_BUILD_THREADS") or DEFAULT_THREADS)
    make_all(data_folder, datetime.date.today(), threads)


if __name__ == "__main__":
    main()
