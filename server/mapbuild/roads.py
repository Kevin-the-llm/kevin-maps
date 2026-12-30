"""Builds the road data that Valhalla plans routes with, and tries it."""

import json
import os
import subprocess

from valhalla import Actor
from valhalla.config import get_config

ROADS_FILE = "roads.tar"
CONFIG_FILE = "valhalla.json"

# Real trips: start, end and the usual miles by car.
KNOWN_TRIPS = [
    ("Des Moines to Ames", (41.5868, -93.6250), (42.0308, -93.6319), 37),
    ("Des Moines to Iowa City", (41.5868, -93.6250), (41.6611, -91.5302), 114),
    ("Des Moines to Minneapolis", (41.5868, -93.6250), (44.9778, -93.2650), 243),
    ("Omaha to Chicago", (41.2565, -95.9345), (41.8781, -87.6298), 470),
    ("Sioux City to Dubuque", (42.4963, -96.4049), (42.5006, -90.6646), 301),
]
MOST_DIFFERENCE = 0.1


def write_config(path, tile_folder, tile_extract, threads):
    """Writes Valhalla's settings. An empty extract means that it uses the folder."""
    config = get_config(tile_extract="", tile_dir="", verbose=True)
    config["mjolnir"]["tile_dir"] = tile_folder
    config["mjolnir"]["tile_extract"] = tile_extract
    # The driving side otherwise comes from the border of the whole country, which
    # no state's file holds, and then every route drives on the left.
    config["mjolnir"]["data_processing"]["use_admin_db"] = False
    config["mjolnir"]["concurrency"] = threads
    # Valhalla only warns when there is no traffic yet.
    config["mjolnir"].pop("traffic_extract", None)
    # Kubernetes ends a pod after 30 seconds, and Valhalla would take 28 of them.
    config["httpd"]["service"]["drain_seconds"] = 5
    with open(path, "w", encoding="utf-8") as file:
        json.dump(config, file, indent=2)


def build_roads(road_files, work_folder, output_folder, threads):
    """Builds one file of road data from OpenStreetMap files."""
    config_path = os.path.join(work_folder, "build.json")
    tile_folder = os.path.join(work_folder, "tiles")
    roads_path = os.path.join(output_folder, ROADS_FILE)
    os.mkdir(tile_folder)
    write_config(config_path, tile_folder, roads_path, threads)
    subprocess.run(["valhalla_build_tiles", "--config", config_path, *road_files], check=True)
    subprocess.run(["valhalla_build_extract", "--config", config_path, "--overwrite"], check=True)
    write_config(os.path.join(output_folder, CONFIG_FILE), "", roads_path, threads)


def route_miles(actor, start, end):
    """Returns the length of the best route by car, and the side it drives on."""
    question = {
        "locations": [{"lat": start[0], "lon": start[1]}, {"lat": end[0], "lon": end[1]}],
        "costing": "auto",
        "format": "osrm",
    }
    route = json.loads(actor.route(json.dumps(question)))["routes"][0]
    driving_side = route["legs"][0]["steps"][0]["driving_side"]
    return route["distance"] / 1609.344, driving_side


def check_roads(output_folder):
    """Stops the build if a known trip has a wrong length."""
    actor = Actor(os.path.join(output_folder, CONFIG_FILE))
    for name, start, end, usual_miles in KNOWN_TRIPS:
        miles, driving_side = route_miles(actor, start, end)
        print(f"{name}: {miles:.0f} miles, usually {usual_miles}")
        if abs(miles - usual_miles) > usual_miles * MOST_DIFFERENCE:
            raise SystemExit(f"{name} has the wrong length")
        if driving_side != "right":
            raise SystemExit("The routes drive on the left")
