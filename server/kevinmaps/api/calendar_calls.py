"""The call that finds an event's place on the map."""

import contextlib
import os

from kevinmaps.api.errors import no_map_yet
from kevinmaps.api.values import read_degrees, read_text
from kevinmaps.search.find import open_search_file
from kevinmaps.search.written import find_written_place

MAX_WORDS_LENGTH = 200
# The next few are enough, and each one is a search on the map.
EVENTS_LOOKED_AT = 5


def post_calendar_places(request):
    """POST /v1/calendar/places

    Without words it looks at the next events."""
    body = request.read_json()
    words = read_text(body, "words", MAX_WORDS_LENGTH)
    latitude = read_degrees(body, "latitude", 90)
    longitude = read_degrees(body, "longitude", 180)
    services = request.server.services
    if services.calendar is None:
        return 200, {"events": []}
    if words.strip():
        events = services.calendar.find_coming(words, request.token)
    else:
        events = services.calendar.list_coming(request.token)
    if not os.path.exists(services.search_file):
        raise no_map_yet()
    found = []
    with contextlib.closing(open_search_file(services.search_file)) as connection:
        for event in events[:EVENTS_LOOKED_AT]:
            place = find_written_place(connection, event.location, latitude, longitude)
            if place is not None:
                found.append({"title": event.title, "start": event.start, "place": place.as_json()})
    return 200, {"events": found}
