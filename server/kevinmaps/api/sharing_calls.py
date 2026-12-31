"""The calls for sharing a trip with people of the same household.

The app gets an id that stands for a person, and never their email address.
"""

from kevinmaps.api.errors import bad_request
from kevinmaps.api.place_calls import store_of
from kevinmaps.api.values import read_amount, read_degrees, read_text
from kevinmaps.sharing import TripReport

MAX_NAME_LENGTH = 300
MAX_VIEWERS = 20
MAX_ID_LENGTH = 32
MAX_TRIP_SECONDS = 7 * 24 * 60 * 60
MAX_TRIP_KM = 10_000


def list_people(request):
    """Returns the names of the others in the household, by person id.

    They are the people who opened Kevin Maps, and may still use it."""
    services = request.server.services
    people = {}
    for person_id, name in store_of(request).names().items():
        if person_id != request.person.id and services.auth.is_owner(person_id):
            people[person_id] = name
    return people


def get_people(request):
    """GET /v1/people"""
    store = store_of(request)
    people = []
    for person_id, name in list_people(request).items():
        people.append({"id": store.stand_in_id(person_id), "name": name})
    people.sort(key=lambda person: person["name"].lower())
    return 200, {"people": people}


def read_viewers(request, body):
    """Returns the person ids of the people to share with."""
    chosen_ids = body.get("with")
    if not isinstance(chosen_ids, list) or not 1 <= len(chosen_ids) <= MAX_VIEWERS:
        raise bad_request(f"with must be a list of 1 to {MAX_VIEWERS} ids")
    for chosen_id in chosen_ids:
        if not isinstance(chosen_id, str) or len(chosen_id) > MAX_ID_LENGTH:
            raise bad_request("each id in with must be a text")
    store = store_of(request)
    viewer_ids = []
    for person_id in list_people(request):
        if store.stand_in_id(person_id) in chosen_ids:
            viewer_ids.append(person_id)
    return viewer_ids


def read_report(body):
    """Returns where the person is on their trip."""
    destination = body.get("destination")
    if not isinstance(destination, dict):
        raise bad_request("destination must be an object")
    return TripReport(
        latitude=read_degrees(body, "latitude", 90),
        longitude=read_degrees(body, "longitude", 180),
        destination=read_text(destination, "name", MAX_NAME_LENGTH),
        destination_latitude=read_degrees(destination, "latitude", 90),
        destination_longitude=read_degrees(destination, "longitude", 180),
        seconds_left=read_amount(body, "seconds_left", MAX_TRIP_SECONDS),
        km_left=read_amount(body, "km_left", MAX_TRIP_KM))


def post_shared_trip(request):
    """POST /v1/shared/trip

    Each call takes the place of the one before, also its list of people."""
    body = request.read_json()
    report = read_report(body)
    viewer_ids = read_viewers(request, body)
    request.server.services.shared_trips.share(request.person.id, viewer_ids, report)
    return 200, {"shared_with": len(viewer_ids)}


def post_stop_sharing(request):
    """POST /v1/shared/trip/stop"""
    request.server.services.shared_trips.stop(request.person.id)
    return 200, {}


def shared_trip_json(trip, stand_in_id, name):
    """Makes the JSON of a trip that somebody shares."""
    report = trip.report
    return {
        "id": stand_in_id, "name": name, "latitude": report.latitude, "longitude": report.longitude,
        "destination": {
            "name": report.destination, "latitude": report.destination_latitude,
            "longitude": report.destination_longitude},
        "seconds_left": report.seconds_left, "km_left": report.km_left, "seconds_ago": round(trip.seconds_ago)}


def get_shared(request):
    """GET /v1/shared

    Every open app asks this, so it is also where the household's names come from."""
    store = store_of(request)
    store.remember_name(request.person.id, request.person.name)
    names = list_people(request)
    trips = []
    for trip in request.server.services.shared_trips.seen_by(request.person.id):
        name = names.get(trip.person_id)
        if name is not None:
            trips.append(shared_trip_json(trip, store.stand_in_id(trip.person_id), name))
    return 200, {"trips": trips}
