"""Reads and checks the values that a call sends."""

import math

from kevinmaps.api.errors import bad_request


def read_text(body, name, most):
    """Returns a text of at most so many characters."""
    text = body.get(name)
    if not isinstance(text, str) or len(text) > most:
        raise bad_request(f"{name} must be at most {most} characters")
    return text


def read_number(body, name, least, most):
    """Returns a number between two others."""
    value = body.get(name)
    is_number = isinstance(value, (int, float)) and not isinstance(value, bool)
    # The size comes first, because isfinite() fails on a huge whole number.
    if not is_number or not least <= value <= most or not math.isfinite(value):
        raise bad_request(f"{name} must be a number from {least} to {most}")
    return value


def read_degrees(body, name, limit):
    """Returns a latitude or a longitude."""
    return read_number(body, name, -limit, limit)


def read_amount(body, name, most):
    """Returns a number that is not below zero."""
    return read_number(body, name, 0, most)
