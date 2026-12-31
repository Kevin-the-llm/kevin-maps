"""The call that Kevin's own server makes when somebody asks him about a place.

It has no login of the person. The shared secret proves that it is Kevin's
server, which says who asks.
"""

import contextlib
import hmac
import os

from kevinmaps.api.auth import user_id_for
from kevinmaps.api.errors import ApiError, bad_request, no_map_yet
from kevinmaps.api.values import read_text
from kevinmaps.search.about import find_about
from kevinmaps.search.find import open_search_file

MAX_TEXT_LENGTH = 200
# Where a search starts for a person without a saved home, like the app's map.
DOWNTOWN_DES_MOINES = (41.5868, -93.625)


def not_allowed():
    """The caller is not Kevin's server, or the person may not use Kevin Maps."""
    return ApiError(403, "not allowed", code="not_allowed")


def read_asker(request):
    """Returns the id of the person who asks Kevin."""
    services = request.server.services
    sent_secret = request.headers.get("X-MCP-Secret", "")
    is_kevin = bool(services.service_secret) and hmac.compare_digest(
        sent_secret.encode(), services.service_secret.encode())
    if not is_kevin:
        raise not_allowed()
    person_id = user_id_for(request.headers.get("X-User-Email", ""))
    if not services.auth.is_owner(person_id):
        raise not_allowed()
    return person_id


def find_home(places, person_id):
    """Returns the position of the person's saved home, or None."""
    if places is None:
        return None
    for saved in places.read(person_id)["saved"]:
        if saved["label"] == "home":
            return saved["latitude"], saved["longitude"]
    return None


def write_place(result):
    """Makes the JSON of a place. Its distance is from the person's home, which
    Kevin doesn't need to know."""
    fields = result.as_json()
    del fields["distance_km"]
    return fields


def post_service_place(request):
    """POST /v1/service/place

    Says what the map knows about a place. A saved home only decides which of
    several places is the nearest, and is not in the answer."""
    person_id = read_asker(request)
    text = read_text(request.read_json(), "text", MAX_TEXT_LENGTH)
    if not text.strip():
        raise bad_request("text must not be empty")
    services = request.server.services
    if not os.path.exists(services.search_file):
        raise no_map_yet()
    latitude, longitude = find_home(services.places, person_id) or DOWNTOWN_DES_MOINES
    with contextlib.closing(open_search_file(services.search_file)) as connection:
        about = find_about(connection, text, latitude, longitude)
    if about is None:
        return 200, {"place": None}
    return 200, {
        "place": write_place(about.place),
        "at_address": [write_place(result) for result in about.at_address],
        "nearby": [write_place(result) for result in about.nearby],
        "others": [write_place(result) for result in about.others]}
