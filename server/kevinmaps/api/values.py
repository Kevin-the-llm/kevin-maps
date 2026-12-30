"""Reads and checks the values that a call sends."""

import math

from kevinmaps.api.errors import bad_request


def read_text(body, name, most):
    """Returns a text of at most so many characters."""
    text = body.get(name)
    if not isinstance(text, str) or len(text) > most:
        raise bad_request(f"{name} must be at most {most} characters")
    return text


def read_degrees(body, name, limit):
    """Returns a latitude or a longitude."""
    value = body.get(name)
    is_number = isinstance(value, (int, float)) and not isinstance(value, bool)
    # The size comes first, because isfinite() fails on a huge whole number.
    if not is_number or abs(value) > limit or not math.isfinite(value):
        raise bad_request(f"{name} must be a number from -{limit} to {limit}")
    return value
