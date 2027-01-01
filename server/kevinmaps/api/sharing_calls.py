"""The calls for sharing a trip or a place with people of the same household.

The app gets an id that stands for a person, and never their email address.
"""

from kevinmaps.api.errors import bad_request
from kevinmaps.api.place_calls import store_of
from kevinmaps.api.values import read_amount, read_degrees, read_text
from kevinmaps.sharing import SILENT_PLACE_SECONDS, SILENT_TRIP_SECONDS, PlaceReport, TripReport

MAX_NAME_LENGTH = 300
MAX_VIEWERS = 20
MAX_ID_LENGTH = 32
MAX_TRIP_SECONDS = 7 * 24 * 60 * 60
MAX_TRIP_KM = 10_000


def list_people(request):
    """Returns the names of the others in the household, by person id.

    They are the people who used Kevin Maps lately, and may still use it."""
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


def read_trip(body):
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
    report = read_trip(body)
    viewer_ids = read_viewers(request, body)
    request.server.services.shared_trips.share(
        request.person.id, viewer_ids, report, SILENT_TRIP_SECONDS)
    return 200, {"shared_with": len(viewer_ids)}


def post_stop_trip(request):
    """POST /v1/shared/trip/stop"""
    request.server.services.shared_trips.stop(request.person.id)
    return 200, {}


def read_place_seconds(body):
    """Returns how long a place may show without a newer report.

    The phone says how much is left of "1 hour" or "today", and leaves it out
    when the person shares until they stop. So sharing ends in time, even when
    the phone is off by then."""
    if "seconds_left" not in body:
        return SILENT_PLACE_SECONDS
    return read_amount(body, "seconds_left", SILENT_PLACE_SECONDS)


def post_shared_place(request):
    """POST /v1/shared/place

    Each call takes the place of the one before, also its list of people."""
    body = request.read_json()
    report = PlaceReport(
        latitude=read_degrees(body, "latitude", 90), longitude=read_degrees(body, "longitude", 180))
    most_seconds = read_place_seconds(body)
    # The phone reports for weeks while nobody opens the app.
    store_of(request).remember_name(request.person.id, request.person.name)
    viewer_ids = read_viewers(request, body)
    request.server.services.shared_places.share(request.person.id, viewer_ids, report, most_seconds)
    return 200, {"shared_with": len(viewer_ids)}


def post_stop_place(request):
    """POST /v1/shared/place/stop"""
    request.server.services.shared_places.stop(request.person.id)
    return 200, {}


def trip_json(report):
    """Makes the JSON of where somebody is on their trip."""
    return {
        **place_json(report),
        "destination": {
            "name": report.destination, "latitude": report.destination_latitude,
            "longitude": report.destination_longitude},
        "seconds_left": report.seconds_left, "km_left": report.km_left}


def place_json(report):
    """Makes the JSON of where somebody is."""
    return {"latitude": report.latitude, "longitude": report.longitude}


def list_shared(request, shared_reports, names, report_json):
    """Makes the JSON of the reports that the person may see, each with whose it is."""
    store = store_of(request)
    answers = []
    for shared in shared_reports.seen_by(request.person.id):
        name = names.get(shared.person_id)
        if name is None:
            continue
        answers.append({
            "id": store.stand_in_id(shared.person_id), "name": name,
            "seconds_ago": round(shared.seconds_ago), **report_json(shared.report)})
    return answers


def get_shared(request):
    """GET /v1/shared

    Every open app asks this, so most of the household's names come from here."""
    services = request.server.services
    store_of(request).remember_name(request.person.id, request.person.name)
    names = list_people(request)
    return 200, {
        "trips": list_shared(request, services.shared_trips, names, trip_json),
        "places": list_shared(request, services.shared_places, names, place_json)}
