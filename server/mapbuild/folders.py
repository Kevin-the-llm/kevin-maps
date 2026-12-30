"""The folders that hold the maps, and which one is in use.

/data/maps/2026-12-30/   one build
/data/current            a link to the build in use
"""

import os
import shutil

MAPS = "maps"
CURRENT = "current"
WORK = "work"


def make_empty_folder(path):
    """Makes a folder, without what an earlier try left in it."""
    shutil.rmtree(path, ignore_errors=True)
    os.makedirs(path)


def map_in_use(data_folder):
    """Returns the name of the map in use, or None before the first."""
    link = os.path.join(data_folder, CURRENT)
    if not os.path.islink(link):
        return None
    return os.path.basename(os.readlink(link))


def use_map(data_folder, name):
    """Puts a map in use, in one step, so that nobody sees half of it."""
    new_link = os.path.join(data_folder, f"{CURRENT}.new")
    if os.path.lexists(new_link):
        os.remove(new_link)
    # A relative link works wherever the volume is mounted.
    os.symlink(os.path.join(MAPS, name), new_link)
    os.replace(new_link, os.path.join(data_folder, CURRENT))


def remove_other_maps(data_folder, names_to_keep):
    """Deletes the maps that nobody needs any more."""
    maps_folder = os.path.join(data_folder, MAPS)
    for name in os.listdir(maps_folder):
        if name not in names_to_keep:
            shutil.rmtree(os.path.join(maps_folder, name))
