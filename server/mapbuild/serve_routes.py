"""Runs Valhalla, and stops it when a new map comes into use.

python -m mapbuild.serve_routes

Valhalla reads the road data once, when it starts. So this ends when the map
changes, and Kubernetes starts it again with the new one.
"""

import os
import signal
import subprocess
import time

import valhalla

from mapbuild import folders, roads
from mapbuild.monthly import DEFAULT_DATA_FOLDER, DEFAULT_THREADS

SECONDS_BETWEEN_LOOKS = 60
# The program itself. The package's own starter for it wouldn't pass on a stop.
VALHALLA_SERVICE = os.path.join(os.path.dirname(valhalla.__file__), "bin", "valhalla_service")


def wait_for_a_map(data_folder):
    """Waits until the first build is done. Returns the name of its map."""
    while folders.map_in_use(data_folder) is None:
        print("No map yet. The first build is still running.", flush=True)
        time.sleep(SECONDS_BETWEEN_LOOKS)
    return folders.map_in_use(data_folder)


def is_running_after(service, seconds):
    """Waits, but no longer than Valhalla runs. Says whether it still does."""
    try:
        service.wait(timeout=seconds)
        return False
    except subprocess.TimeoutExpired:
        return True


def main():
    """Runs Valhalla until it ends or the map changes."""
    # Kubernetes asks nicely first. Without this, Python would end alone.
    signal.signal(signal.SIGTERM, signal.default_int_handler)
    data_folder = os.environ.get("KEVINMAPS_DATA_FOLDER") or DEFAULT_DATA_FOLDER
    threads = os.environ.get("KEVINMAPS_ROUTE_THREADS") or str(DEFAULT_THREADS)
    name = wait_for_a_map(data_folder)
    config = os.path.join(data_folder, folders.MAPS, name, roads.CONFIG_FILE)
    # Its own log would hold every trip, so nothing of it is kept.
    service = subprocess.Popen([VALHALLA_SERVICE, config, threads], stdout=subprocess.DEVNULL)
    try:
        while is_running_after(service, SECONDS_BETWEEN_LOOKS):
            if folders.map_in_use(data_folder) != name:
                print("A new map is in use. Starting again.", flush=True)
                return
        raise SystemExit(f"Valhalla ended by itself, with {service.returncode}")
    except KeyboardInterrupt:
        print("Stopped", flush=True)
    finally:
        service.terminate()
        service.wait()


if __name__ == "__main__":
    main()
