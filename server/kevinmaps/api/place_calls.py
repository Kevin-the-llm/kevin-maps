"""The calls for saved places and recent searches. Each one answers with the
person's whole lists, so the app never has to work out what changed."""

from kevinmaps.api.errors import ApiError, bad_request
from kevinmaps.api.values import read_degrees, read_text
from kevinmaps.store.places import TooManyPlaces

LABELS = ("", "home", "work")
KINDS = ("place", "address")
MAX_FIELD_LENGTH = 300
TEXT_FIELDS = ("name", "category_name", "address", "city", "state", "postcode", "phone", "website")


def store_of(request):
    """Returns the store, or stops the call when the home has none."""
    store = request.server.services.places
    if store is None:
        raise ApiError(503, "Saving places isn't set up on the home server.", code="no_store")
    return store


def read_place(body):
    """Returns the place, in the form that a search answers."""
    place = {}
    for name in TEXT_FIELDS:
        place[name] = read_text(body, name, MAX_FIELD_LENGTH)
    if not place["name"].strip():
        raise bad_request("name must not be empty")
    if body.get("kind") not in KINDS:
        raise bad_request(f"kind must be one of: {', '.join(KINDS)}")
    place["kind"] = body["kind"]
    place["latitude"] = read_degrees(body, "latitude", 90)
    place["longitude"] = read_degrees(body, "longitude", 180)
    return place


def get_places(request):
    """GET /v1/places"""
    return 200, store_of(request).read(request.person.id)


def post_saved(request):
    """POST /v1/places/saved

    A "label" of "home" or "work" replaces the place that had it."""
    store = store_of(request)
    body = request.read_json()
    place = read_place(body)
    if body.get("label") not in LABELS:
        raise bad_request('label must be "home", "work" or empty')
    place["label"] = body["label"]
    try:
        return 200, store.save(request.person.id, place)
    except TooManyPlaces:
        raise ApiError(409, "You have too many saved places. Remove one first.", code="too_many") from None


def post_remove_saved(request):
    """POST /v1/places/saved/remove"""
    store = store_of(request)
    place_id = read_text(request.read_json(), "id", MAX_FIELD_LENGTH)
    return 200, store.remove(request.person.id, place_id)


def post_recent(request):
    """POST /v1/places/recent"""
    store = store_of(request)
    return 200, store.add_recent(request.person.id, read_place(request.read_json()))


def post_clear_recent(request):
    """POST /v1/places/recent/clear"""
    return 200, store_of(request).clear_recent(request.person.id)
