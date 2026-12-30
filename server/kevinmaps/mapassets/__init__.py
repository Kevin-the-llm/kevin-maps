"""The fonts and icons that the phone and the browser need to draw the map."""

import os
import re

ASSETS_FOLDER = os.path.dirname(__file__)
FONTS_FOLDER = os.path.join(ASSETS_FOLDER, "fonts")
SPRITES_FOLDER = os.path.join(ASSETS_FOLDER, "sprites")
SPRITE_TYPES = {".json": "application/json", ".png": "image/png"}


def read_file(folder, name):
    """Returns a file's bytes, or None when the folder has no such file.

    Only names from the folder's own list are opened, so that a name with "../"
    can't reach another file."""
    if name not in os.listdir(folder):
        return None
    with open(os.path.join(folder, name), "rb") as asset:
        return asset.read()


def read_letters(font, letters):
    """Returns 256 letters of a font, like "0-255", or None for no such font."""
    if font not in os.listdir(FONTS_FOLDER) or not re.fullmatch(r"\d+-\d+", letters):
        return None
    font_folder = os.path.join(FONTS_FOLDER, font)
    if not os.path.isdir(font_folder):
        return None
    # An empty file means "no such letters". A 404 would hide every label nearby.
    return read_file(font_folder, f"{letters}.pbf") or b""


def read_sprite(name):
    """Returns the bytes and the type of an icon file, or None."""
    content_type = SPRITE_TYPES.get(os.path.splitext(name)[1])
    if content_type is None:
        return None
    content = read_file(SPRITES_FOLDER, name)
    if content is None:
        return None
    return content, content_type
