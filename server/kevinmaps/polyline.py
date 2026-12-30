"""Reads the packed lines that Valhalla writes."""

PRECISION = 1_000_000
# A number with more bits than this is no position.
MOST_BITS = 35


def read_number(text, position):
    """Returns the number that starts here, and where the next one starts.

    Each letter holds five bits of it, the lowest ones first. The lowest bit of
    the whole says whether the number is negative. Raises ValueError or IndexError
    when the text is no line."""
    value = 0
    shift = 0
    while True:
        bits = ord(text[position]) - 63
        position += 1
        value |= (bits & 0x1F) << shift
        shift += 5
        if bits < 0 or shift > MOST_BITS:
            raise ValueError("no packed line")
        if bits < 0x20:
            break
    if value & 1:
        return ~(value >> 1), position
    return value >> 1, position


def decode_polyline(text):
    """Lists the (latitude, longitude) points of a line."""
    points = []
    position = latitude = longitude = 0
    while position < len(text):
        step_north, position = read_number(text, position)
        step_east, position = read_number(text, position)
        latitude += step_north
        longitude += step_east
        points.append((latitude / PRECISION, longitude / PRECISION))
    return points
