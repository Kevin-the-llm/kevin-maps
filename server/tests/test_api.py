"""The API, asked over HTTP as the app does."""

import base64
import contextlib
import http.client
import io
import gzip
import json
import os
import tempfile
import threading
import time
import unittest

from kevinmaps.api.auth import LoginCheckDown
from kevinmaps.appointments import CalendarEvent
from kevinmaps.api.server import Services, make_api_server
from kevinmaps.kevin import KevinBusy
from kevinmaps.kevin.client import ScriptedKevin
from kevinmaps.kevin.service import MapsKevin
from kevinmaps.mapfile import add_tile, create_map_file, finish_map_file, write_photo_year
from kevinmaps.models import Person
from kevinmaps.polyline import decode_polyline
from kevinmaps.routes import NoRoute, RoutesDown
from kevinmaps.store.crypto import Keyring
from kevinmaps.store.places import PlaceStore
from kevinmaps.search.index import Place, add_places, create_search_file, finish_search_file
from kevinmaps.traffic.events import ROADWORK, RoadEvent
from kevinmaps.traffic.sensors import RoadSpeed
from kevinmaps.web import WebResult

BAKERY = Place("Secret Bakery", "bakery", "Bakery", "1 Main St", "Ames", "IA", "50010", "", "", 0.9, 42.03, -93.63)
SEARCH = {"text": "bakery", "latitude": 42.0, "longitude": -93.6}

TRIP = {
    "mode": "drive",
    "stops": [{"latitude": 41.59, "longitude": -93.61}, {"latitude": 42.03, "longitude": -93.63}],
}


SEARCH_ALONG = {
    "text": "bakery",
    "mode": "drive",
    "route": [{"latitude": 41.59, "longitude": -93.61}, {"latitude": 42.1, "longitude": -93.63}],
}


SAVED_BAKERY = {
    "kind": "place", "label": "home", "name": "Secret Bakery", "category_name": "Bakery", "address": "1 Main St",
    "city": "Ames", "state": "IA", "postcode": "50010", "phone": "", "website": "",
    "latitude": 42.03, "longitude": -93.63,
}

SAMS_PLACE = {"latitude": 41.62, "longitude": -93.72}
SAMS_TRIP = {
    "latitude": 41.59, "longitude": -93.61, "seconds_left": 720, "km_left": 8.2,
    "destination": {"name": "Dentist", "latitude": 41.6, "longitude": -93.7},
}


class FakeRoutes:
    """Remembers what it is asked. Raises the trouble that a test sets."""

    def __init__(self):
        self.asked = []
        self.trouble = None

    def find(self, stops, mode, avoid=(), unwanted_roads=()):
        self.asked.append((stops, mode))
        self.unwanted_roads = unwanted_roads
        if self.trouble:
            raise self.trouble
        # The packed line goes 111 m to the north.
        step = {"name": "Elm Street", "ref": "", "geometry": "_eywnA~xaxqDo}@?"}
        return [{"distance": 58657, "duration": 2306, "legs": [{"steps": [step]}]}]

    def added_seconds(self, route, distances, place, km_ahead, mode):
        if self.trouble:
            raise self.trouble
        return 90


class FakeRoadNews:
    """Knows these road events."""

    def __init__(self, road_events, road_speeds=()):
        self.road_events = road_events
        self.road_speeds = list(road_speeds)

    def events(self):
        return self.road_events

    def speeds(self):
        return self.road_speeds


class FakeEars:
    """Hears the same words in every recording, or nothing when there are none."""

    def __init__(self, words):
        self.words = words
        self.asked = []

    def hear(self, sound, token):
        self.asked.append((sound, token))
        if self.words is None:
            raise KevinBusy("no speech program")
        return self.words


class FakeCalendar:
    """Has these events for every search."""

    def __init__(self, events):
        self.events = events
        self.asked = []

    def find_coming(self, words, token):
        self.asked.append((words, token))
        return self.events

    def list_coming(self, token):
        return self.events[1:]


class FakeWeb:
    """Has one search result for every business."""

    def __init__(self):
        self.asked = []

    def find_hours(self, name, town, token):
        self.asked.append((name, town, token))
        return [WebResult(name, "Open daily 7 am to 3 pm", "https://bakery.example/")]


class FakeAuth:
    """Knows two logins. "down" is a login that nobody can check right now."""

    def is_owner(self, person_id):
        return person_id in ("u_alex@example.com", "u_sam@example.com")

    def person_for(self, token):
        if token == "down":
            raise LoginCheckDown()
        if token == "good":
            return Person("u_alex@example.com", "Alex")
        if token == "sam":
            return Person("u_sam@example.com", "Sam")
        return None


class ApiTest(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.search_file = os.path.join(folder.name, "search.sqlite")
        self.map_file = os.path.join(folder.name, "map.sqlite")
        self.log = io.StringIO()
        capture = contextlib.redirect_stdout(self.log)
        capture.__enter__()
        self.addCleanup(capture.__exit__, None, None, None)
        self.routes = FakeRoutes()
        self.places = PlaceStore(os.path.join(folder.name, "places.sqlite"), Keyring(b"k" * 32))
        self.addCleanup(self.places.close)
        self.services = Services(FakeAuth(), self.search_file, self.map_file, self.routes, self.places)
        self.server = make_api_server(self.services, "127.0.0.1", 0)
        self.addCleanup(self.server.server_close)
        threading.Thread(target=self.server.serve_forever, daemon=True).start()
        self.addCleanup(self.server.shutdown)

    def build_search(self):
        """Writes a search file with one bakery."""
        connection = create_search_file(self.search_file)
        add_places(connection, [BAKERY])
        finish_search_file(connection)

    def build_map(self):
        """Writes a map file with one tile."""
        connection = create_map_file(self.map_file)
        add_tile(connection, 14, 3930, 6080, gzip.compress(b"a tile"))
        finish_map_file(connection)

    def load(self, path):
        """Returns the response and the bytes of a file, without a login."""
        connection = http.client.HTTPConnection("127.0.0.1", self.server.server_port)
        self.addCleanup(connection.close)
        connection.request("GET", path)
        response = connection.getresponse()
        return response, response.read()

    def ask(self, method, path, body=None, token="good"):
        """Returns the status and the JSON of one request."""
        connection = http.client.HTTPConnection("127.0.0.1", self.server.server_port)
        self.addCleanup(connection.close)
        headers = {"Content-Type": "application/json"}
        if token:
            headers["Authorization"] = f"Bearer {token}"
        connection.request(method, path, json.dumps(body), headers)
        response = connection.getresponse()
        return response.status, json.loads(response.read())

    def wait_for_log(self, text):
        """Returns the log once it has the text: a line comes after its answer."""
        give_up_at = time.monotonic() + 5
        while text not in self.log.getvalue() and time.monotonic() < give_up_at:
            time.sleep(0.01)
        return self.log.getvalue()

    def test_health_needs_no_login(self):
        self.assertEqual(self.ask("GET", "/v1/health", token=None), (200, {"ok": True}))

    def test_search_finds_a_place(self):
        self.build_search()
        status, body = self.ask("POST", "/v1/search", SEARCH)
        self.assertEqual(status, 200)
        found = body["results"][0]
        self.assertEqual((found["name"], found["city"], found["kind"]), ("Secret Bakery", "Ames", "place"))
        self.assertNotIn("score", found)

    def test_search_finds_an_address_from_an_email(self):
        self.build_search()
        pasted = {**SEARCH, "text": "Secret Bakery, 1 Main Street, Suite 3, Ames, IA 50010, USA"}
        status, body = self.ask("POST", "/v1/search", pasted)
        self.assertEqual((status, [found["name"] for found in body["results"]]), (200, ["Secret Bakery"]))

    def test_tells_what_is_at_a_spot(self):
        self.build_search()
        spot = {"name": "Secret Bakery", "latitude": 42.0301, "longitude": -93.63}
        status, body = self.ask("POST", "/v1/places/at", spot)
        self.assertEqual((status, body["place"]["address"]), (200, "1 Main St"))
        self.assertNotIn("42.03", self.wait_for_log("/v1/places/at"))
        self.assertEqual(self.ask("POST", "/v1/places/at", {**spot, "name": ""}), (200, {"place": None}))
        self.assertEqual(self.ask("POST", "/v1/places/at", {**spot, "name": None})[0], 400)
        self.assertEqual(self.ask("POST", "/v1/places/at", spot, token=None)[0], 401)

    def test_search_needs_a_known_login(self):
        self.build_search()
        self.assertEqual(self.ask("POST", "/v1/search", SEARCH, token=None)[0], 401)
        self.assertEqual(self.ask("POST", "/v1/search", SEARCH, token="stranger")[0], 401)

    def test_trouble_checking_the_login_does_not_sign_out(self):
        status, body = self.ask("POST", "/v1/search", SEARCH, token="down")
        self.assertEqual((status, body["code"]), (503, "login_check_down"))

    def test_search_before_the_first_map_says_so(self):
        status, body = self.ask("POST", "/v1/search", SEARCH)
        self.assertEqual((status, body["code"]), (503, "no_map_yet"))

    def test_wrong_values_are_refused(self):
        wrong_changes = [
            {"text": None},
            {"text": "x" * 201},
            {"latitude": "42"},
            {"latitude": 91},
            {"latitude": 10**400},
            {"longitude": True},
            {"longitude": float("nan")},
        ]
        for change in wrong_changes:
            with self.subTest(change=change):
                self.assertEqual(self.ask("POST", "/v1/search", {**SEARCH, **change})[0], 400)
        self.assertEqual(self.ask("POST", "/v1/search", ["bakery"])[0], 400)

    def test_routes_between_the_stops(self):
        status, body = self.ask("POST", "/v1/routes", TRIP)
        self.assertEqual(status, 200)
        self.assertEqual(body["routes"][0]["distance"], 58657)
        self.assertEqual((body["events"], body["avoided"], body["knows_events"]), ([[]], [], False))
        self.assertEqual(self.routes.asked, [([(41.59, -93.61), (42.03, -93.63)], "drive")])

    def test_routes_without_the_roads_that_somebody_avoids(self):
        self.ask("POST", "/v1/routes", {**TRIP, "avoid": ["tolls"]})
        self.assertEqual(self.routes.unwanted_roads, ["tolls"])
        self.ask("POST", "/v1/routes", {**TRIP, "mode": "walk", "avoid": ["tolls"]})
        self.assertEqual(self.routes.unwanted_roads, [])
        for wrong in ["tolls", ["hills"], [3], None]:
            with self.subTest(wrong=wrong):
                self.assertEqual(self.ask("POST", "/v1/routes", {**TRIP, "avoid": wrong})[0], 400)

    def test_routes_tell_what_happens_on_them(self):
        position = decode_polyline("_eywnA~xaxqDo}@?")[0]
        event = RoadEvent("IA-1", ROADWORK, "Elm St", "", "Road Construction", (position,))
        self.services.road_news = FakeRoadNews([event])
        body = self.ask("POST", "/v1/routes", TRIP)[1]
        self.assertTrue(body["knows_events"])
        self.assertEqual(body["events"], [[{
            "id": "IA-1", "kind": "roadwork", "road": "Elm St", "summary": "Road Construction",
            "latitude": position[0], "longitude": position[1], "km_ahead": 0.0,
            "added_seconds": 0, "km_long": 0}]])
        self.assertFalse(body["knows_traffic"])

    def test_tells_what_happens_on_the_route_somebody_drives(self):
        step = {"name": "Elm Street", "ref": "", "geometry": "_eywnA~xaxqDo}@?"}
        question = {"mode": "drive", "steps": [step]}
        body = self.ask("POST", "/v1/routes/events", question)[1]
        self.assertEqual(body, {"events": [], "knows_events": False, "knows_traffic": False})
        position = decode_polyline(step["geometry"])[0]
        on_it = RoadEvent("IA-1", ROADWORK, "Elm St", "", "Road Construction", (position,))
        crossing_it = RoadEvent("IA-2", ROADWORK, "Oak St", "", "Road Construction", (position,))
        self.services.road_news = FakeRoadNews([on_it, crossing_it])
        body = self.ask("POST", "/v1/routes/events", question)[1]
        self.assertTrue(body["knows_events"])
        self.assertEqual([event["id"] for event in body["events"]], ["IA-1"])
        self.assertEqual(self.routes.asked, [])
        self.assertEqual(self.ask("POST", "/v1/routes/events", question, token=None)[0], 401)

    def test_checks_a_route_as_long_as_a_tour_of_the_whole_map(self):
        # Back and forth 111 m, 25,000 times: 2,775 km and 100 KB.
        line = "_eywnA~xaxqD" + "o}@?n}@?" * 12500
        question = {"mode": "drive", "steps": [{"name": "Elm Street", "ref": "", "geometry": line}]}
        self.assertGreater(len(json.dumps(question)), 64 * 1024)
        position = decode_polyline(line)[0]
        self.services.road_news = FakeRoadNews([RoadEvent("IA-1", ROADWORK, "Elm St", "", "", (position,))])
        status, body = self.ask("POST", "/v1/routes/events", question)
        self.assertEqual((status, len(body["events"])), (200, 1))
        question["steps"][0]["name"] = "x" * 512 * 1024
        self.assertEqual(self.ask("POST", "/v1/routes/events", question)[0], 413)

    def test_wrong_routes_to_check_are_refused(self):
        # One line with half a number, one with a huge number, and one around the world.
        wrong_lines = ["_", "~" * 50 + "?", "??" + "_c`|@_c`|@~b`|@~b`|@" * 200]
        wrong_steps = [None, [], ["Elm Street"], [{"name": 3}], [{"name": None}]]
        wrong_steps += [[{"geometry": line}] for line in wrong_lines]
        for steps in wrong_steps:
            with self.subTest(steps=steps):
                question = {"mode": "drive", "steps": steps}
                self.assertEqual(self.ask("POST", "/v1/routes/events", question)[0], 400)

    def test_slow_traffic_on_the_route_somebody_drives(self):
        position = decode_polyline("_eywnA~xaxqDo}@?")[0]
        speed = RoadSpeed("CBDS01-NB", "I-35", "NB", 5, position)
        self.services.road_news = FakeRoadNews([], [speed])
        step = {"name": "", "ref": "I 35", "geometry": "_eywnA~xaxqDo}@?", "distance": 111, "duration": 4}
        question = {"mode": "drive", "steps": [step]}
        body = self.ask("POST", "/v1/routes/events", question)[1]
        self.assertTrue(body["knows_traffic"])
        [jam] = body["events"]
        self.assertEqual(jam["kind"], "slow")
        self.assertGreater(jam["added_seconds"], 60)
        question["mode"] = "cycle"
        self.assertEqual(self.ask("POST", "/v1/routes/events", question)[1]["events"], [])

    def test_a_step_has_real_numbers(self):
        for wrong_number in (-1, "4", True, None, float("nan"), float("inf")):
            with self.subTest(wrong_number=wrong_number):
                step = {"geometry": "_eywnA~xaxqDo}@?", "distance": 111, "duration": wrong_number}
                question = {"mode": "drive", "steps": [step]}
                self.assertEqual(self.ask("POST", "/v1/routes/events", question)[0], 400)

    def test_routes_need_a_login(self):
        self.assertEqual(self.ask("POST", "/v1/routes", TRIP, token=None)[0], 401)
        self.assertEqual(self.routes.asked, [])

    def test_wrong_trips_are_refused(self):
        stop = TRIP["stops"][0]
        wrong_changes = [
            {"mode": "fly"},
            {"mode": ["drive"]},
            {"stops": None},
            {"stops": [stop]},
            {"stops": [stop] * 11},
            {"stops": [stop, "home"]},
            {"stops": [stop, {"latitude": 42}]},
        ]
        for change in wrong_changes:
            with self.subTest(change=change):
                self.assertEqual(self.ask("POST", "/v1/routes", {**TRIP, **change})[0], 400)

    def test_trouble_with_routes_has_its_own_code(self):
        self.routes.trouble = NoRoute()
        status, body = self.ask("POST", "/v1/routes", TRIP)
        self.assertEqual((status, body["code"]), (404, "no_route"))
        self.routes.trouble = RoutesDown()
        status, body = self.ask("POST", "/v1/routes", TRIP)
        self.assertEqual((status, body["code"]), (503, "routes_down"))

    def test_without_valhalla_there_are_no_directions(self):
        self.server.services.routes = None
        status, body = self.ask("POST", "/v1/routes", TRIP)
        self.assertEqual((status, body["code"]), (503, "routes_down"))

    def test_the_log_never_holds_a_trip(self):
        self.ask("POST", "/v1/routes", TRIP)
        log = self.wait_for_log("/v1/routes")
        self.assertIn("/v1/routes", log)
        self.assertNotIn("41.59", log)

    def test_search_along_the_route(self):
        self.build_search()
        status, body = self.ask("POST", "/v1/search/along", SEARCH_ALONG)
        self.assertEqual(status, 200)
        result = body["results"][0]
        self.assertEqual((result["name"], result["added_seconds"]), ("Secret Bakery", 90))
        self.assertAlmostEqual(result["distance_km"], 49, delta=1)
        self.assertNotIn("41.59", self.wait_for_log("/v1/search/along"))

    def test_search_along_leaves_out_what_no_road_reaches(self):
        self.build_search()
        self.routes.trouble = NoRoute()
        self.assertEqual(self.ask("POST", "/v1/search/along", SEARCH_ALONG), (200, {"results": []}))
        self.routes.trouble = RoutesDown()
        self.assertEqual(self.ask("POST", "/v1/search/along", SEARCH_ALONG)[0], 503)

    def test_wrong_searches_along_are_refused(self):
        point = SEARCH_ALONG["route"][0]
        wrong_changes = [
            {"text": None},
            {"mode": "fly"},
            {"route": [point]},
            {"route": [point] * 1001},
            # Around the world and back, which would take all the memory.
            {"route": [{"latitude": 0, "longitude": -180}, {"latitude": 0, "longitude": 180}]},
        ]
        for change in wrong_changes:
            with self.subTest(change=str(change)[:60]):
                self.assertEqual(self.ask("POST", "/v1/search/along", {**SEARCH_ALONG, **change})[0], 400)
        self.assertEqual(self.ask("POST", "/v1/search/along", SEARCH_ALONG, token=None)[0], 401)

    def test_places_are_saved_and_removed(self):
        status, body = self.ask("POST", "/v1/places/saved", SAVED_BAKERY)
        self.assertEqual((status, body["saved"][0]["name"]), (200, "Secret Bakery"))
        self.assertEqual(self.ask("GET", "/v1/places"), (200, body))
        place_id = body["saved"][0]["id"]
        self.assertEqual(self.ask("POST", "/v1/places/saved/remove", {"id": place_id})[1]["saved"], [])
        self.assertNotIn("Bakery", self.wait_for_log("/v1/places/saved/remove"))

    def test_recent_searches_are_kept_and_cleared(self):
        self.assertEqual(len(self.ask("POST", "/v1/places/recent", SAVED_BAKERY)[1]["recent"]), 1)
        self.assertEqual(self.ask("POST", "/v1/places/recent/clear", {})[1]["recent"], [])

    def test_wrong_places_are_refused(self):
        for change in [{"name": " "}, {"kind": "city"}, {"label": "gym"}, {"latitude": 91}, {"phone": "5" * 301}]:
            with self.subTest(change=str(change)[:40]):
                self.assertEqual(self.ask("POST", "/v1/places/saved", {**SAVED_BAKERY, **change})[0], 400)
        self.assertEqual(self.ask("GET", "/v1/places", token=None)[0], 401)

    def test_without_a_key_nothing_is_saved(self):
        self.server.services.places = None
        status, body = self.ask("POST", "/v1/places/saved", SAVED_BAKERY)
        self.assertEqual((status, body["code"]), (503, "no_store"))

    def share_with_alex(self, path="/v1/shared/trip", report=None):
        """Sam shares a trip to the dentist, or another report, with Alex."""
        self.ask("GET", "/v1/shared")
        people = self.ask("GET", "/v1/people", token="sam")[1]["people"]
        self.assertEqual([person["name"] for person in people], ["Alex"])
        body = {**(report or SAMS_TRIP), "with": [people[0]["id"]]}
        # Sam's own app asks this too, which tells the service their name.
        self.ask("GET", "/v1/shared", token="sam")
        self.assertEqual(self.ask("POST", path, body, token="sam"), (200, {"shared_with": 1}))

    def test_a_trip_is_shown_until_it_ends(self):
        self.share_with_alex()
        trips = self.ask("GET", "/v1/shared")[1]["trips"]
        self.assertEqual([(trip["name"], trip["destination"]["name"]) for trip in trips], [("Sam", "Dentist")])
        self.assertEqual((trips[0]["seconds_left"], trips[0]["seconds_ago"]), (720, 0))
        self.assertEqual(self.ask("GET", "/v1/shared", token="sam")[1]["trips"], [])
        self.ask("POST", "/v1/shared/trip/stop", {}, token="sam")
        self.assertEqual(self.ask("GET", "/v1/shared")[1]["trips"], [])

    def test_a_place_is_shown_beside_a_trip_until_it_ends(self):
        self.share_with_alex()
        self.share_with_alex("/v1/shared/place", SAMS_PLACE)
        shared = self.ask("GET", "/v1/shared")[1]
        self.assertEqual((len(shared["trips"]), len(shared["places"])), (1, 1))
        sam = shared["places"][0]
        self.assertEqual((sam["name"], sam["latitude"], sam["seconds_ago"]), ("Sam", 41.62, 0))
        self.assertEqual(self.ask("GET", "/v1/shared", token="sam")[1]["places"], [])
        self.ask("POST", "/v1/shared/place/stop", {}, token="sam")
        shared = self.ask("GET", "/v1/shared")[1]
        self.assertEqual((len(shared["trips"]), len(shared["places"])), (1, 0))

    def test_a_place_can_have_an_end(self):
        self.share_with_alex("/v1/shared/place", {**SAMS_PLACE, "seconds_left": 3600})
        self.assertEqual(len(self.ask("GET", "/v1/shared")[1]["places"]), 1)
        self.share_with_alex("/v1/shared/place", {**SAMS_PLACE, "seconds_left": 0})
        self.assertEqual(self.ask("GET", "/v1/shared")[1]["places"], [])

    def test_wrong_places_are_not_shared(self):
        place = {**SAMS_PLACE, "with": ["a"]}
        for change in [{"with": []}, {"longitude": None}, {"seconds_left": -1}, {"seconds_left": 86401},
                       {"seconds_left": None}]:
            with self.subTest(change=str(change)):
                self.assertEqual(self.ask("POST", "/v1/shared/place", {**place, **change})[0], 400)

    def test_sharing_tells_no_email_address_and_logs_no_trip(self):
        self.share_with_alex()
        self.share_with_alex("/v1/shared/place", SAMS_PLACE)
        self.assertNotIn("example.com", json.dumps(self.ask("GET", "/v1/shared")))
        self.assertNotIn("example.com", json.dumps(self.ask("GET", "/v1/people")))
        log = self.wait_for_log("/v1/people")
        for secret in ("Dentist", "Sam", "41.59", "41.62"):
            self.assertNotIn(secret, log)

    def test_who_may_not_use_the_app_any_more_is_not_shown(self):
        self.places.remember_name("u_robin@example.com", "Robin")
        self.assertEqual(self.ask("GET", "/v1/people")[1], {"people": []})

    def test_a_trip_for_an_unknown_person_is_shown_to_nobody(self):
        trip = {**SAMS_TRIP, "with": ["nobody"]}
        self.assertEqual(self.ask("POST", "/v1/shared/trip", trip, token="sam")[1], {"shared_with": 0})
        self.assertEqual(self.ask("GET", "/v1/shared")[1]["trips"], [])

    def test_wrong_trips_are_not_shared(self):
        trip = {**SAMS_TRIP, "with": ["a"]}
        for change in [{"with": []}, {"with": "a"}, {"with": [1]}, {"with": ["a" * 33]}, {"latitude": 91},
                       {"seconds_left": -1}, {"km_left": True}, {"destination": "Dentist"}]:
            with self.subTest(change=str(change)[:40]):
                self.assertEqual(self.ask("POST", "/v1/shared/trip", {**trip, **change})[0], 400)
        self.assertEqual(self.ask("GET", "/v1/shared", token=None)[0], 401)

    def test_kevin_says_what_a_sentence_means(self):
        self.server.services.kevin = MapsKevin(ScriptedKevin("DO: go\nWHAT: none\nTO: my dentist\nMODE: none"))
        status, body = self.ask("POST", "/v1/kevin/ask", {"sentence": "Take me to my dentist"})
        self.assertEqual((status, body), (200, {"do": "go", "what": "", "to": "my dentist", "mode": ""}))
        self.assertNotIn("dentist", self.wait_for_log("/v1/kevin/ask"))

    def test_kevin_hears_a_sentence(self):
        recording = b"RIFF" + bytes(300 * 1024)
        question = {"sound": base64.b64encode(recording).decode()}
        self.assertEqual(self.ask("POST", "/v1/kevin/hear", question)[0], 503)
        ears = FakeEars("Take me to my dentist")
        self.server.services.ears = ears
        answer = self.ask("POST", "/v1/kevin/hear", question)
        self.assertEqual(answer, (200, {"text": "Take me to my dentist"}))
        self.assertEqual(ears.asked, [(recording, "good")])
        self.assertNotIn("dentist", self.wait_for_log("/v1/kevin/hear"))
        self.assertEqual(self.ask("POST", "/v1/kevin/hear", question, token=None)[0], 401)
        self.server.services.ears = FakeEars(None)
        self.assertEqual(self.ask("POST", "/v1/kevin/hear", question)[1]["code"], "kevin_busy")
        too_long = base64.b64encode(b"RIFF" + bytes(640 * 1024)).decode()
        for sound in (None, "not base64!", base64.b64encode(b"MP3").decode(), too_long):
            self.assertEqual(self.ask("POST", "/v1/kevin/hear", {"sound": sound})[0], 400)

    def test_the_calendar_says_where_an_event_is(self):
        self.build_search()
        question = {"words": "dentist", "latitude": 42.0, "longitude": -93.6}
        self.assertEqual(self.ask("POST", "/v1/calendar/places", question), (200, {"events": []}))
        calendar = FakeCalendar([
            CalendarEvent("Dentist, online", "Room 4", "2026-12-31"),
            CalendarEvent("Dentist", "Secret Bakery, 1 Main Street, Ames", "2027-01-02T15:00:00Z")])
        self.server.services.calendar = calendar
        status, body = self.ask("POST", "/v1/calendar/places", question)
        self.assertEqual(status, 200)
        [event] = body["events"]
        self.assertEqual((event["title"], event["start"]), ("Dentist", "2027-01-02T15:00:00Z"))
        self.assertEqual(event["place"]["address"], "1 Main St")
        self.assertEqual(calendar.asked, [("dentist", "good")])
        status, body = self.ask("POST", "/v1/calendar/places", {**question, "words": ""})
        self.assertEqual((status, len(body["events"])), (200, 1))
        self.assertNotIn("dentist", self.wait_for_log("/v1/calendar/places").lower())
        self.assertEqual(self.ask("POST", "/v1/calendar/places", question, token=None)[0], 401)

    def test_looks_up_hours_on_the_web(self):
        self.build_search()
        question = {"name": "Secret Bakery", "latitude": 42.03, "longitude": -93.63}
        self.assertEqual(self.ask("POST", "/v1/places/hours", question)[1]["code"], "kevin_busy")
        web = FakeWeb()
        self.server.services.web = web
        days = "\n".join(f"{day}: 07:00-15:00" for day in ("MO", "TU", "WE", "TH", "FR", "SA", "SU"))
        self.server.services.kevin = MapsKevin(ScriptedKevin("RESULT: 1\n" + days))
        answer = self.ask("POST", "/v1/places/hours", question)
        self.assertEqual(answer, (200, {"hours": [[[420, 900]]] * 7, "url": "https://bakery.example/"}))
        self.assertEqual(web.asked, [("Secret Bakery", "Ames, IA", "good")])
        self.assertNotIn("Bakery", self.wait_for_log("/v1/places/hours"))
        self.assertEqual(self.ask("POST", "/v1/places/hours", question, token=None)[0], 401)

    def test_only_places_of_the_map_go_to_the_web(self):
        self.build_search()
        web = FakeWeb()
        self.server.services.web = web
        self.server.services.kevin = MapsKevin(ScriptedKevin(""))
        for name, latitude in (("Mom's house", 42.03), ("Secret", 42.03), ("Secret Bakery", 42.5)):
            question = {"name": name, "latitude": latitude, "longitude": -93.63}
            self.assertEqual(self.ask("POST", "/v1/places/hours", question), (200, {"hours": None, "url": ""}))
        self.assertEqual(web.asked, [])

    def test_kevin_can_be_missing_or_busy(self):
        self.assertEqual(self.ask("POST", "/v1/kevin/ask", {"sentence": "Gas"})[1]["code"], "kevin_busy")
        self.server.services.kevin = MapsKevin(ScriptedKevin("I like gas."))
        self.assertEqual(self.ask("POST", "/v1/kevin/ask", {"sentence": "Gas"})[1]["code"], "kevin_busy")
        self.assertEqual(self.ask("POST", "/v1/kevin/ask", {"sentence": " "})[0], 400)
        self.assertEqual(self.ask("POST", "/v1/kevin/ask", {"sentence": "Gas"}, token=None)[0], 401)

    def test_tile_comes_gzipped(self):
        self.build_map()
        response, content = self.load("/v1/map/tiles/14/3930/6080")
        self.assertEqual((response.status, gzip.decompress(content)), (200, b"a tile"))
        self.assertEqual(response.headers["Content-Encoding"], "gzip")

    def test_nothing_outside_the_map_is_no_error(self):
        self.build_map()
        response, content = self.load("/v1/map/tiles/14/0/0")
        self.assertEqual((response.status, content), (204, b""))

    def test_impossible_tiles_are_not_found(self):
        self.build_map()
        for tile in ("16/0/0", "1/2/0", "1/-1/0", "one/0/0", "1/0/99999999999999999999"):
            with self.subTest(tile=tile):
                self.assertEqual(self.load(f"/v1/map/tiles/{tile}")[0].status, 404)

    def test_tile_before_the_first_map_says_so(self):
        self.assertEqual(self.load("/v1/map/tiles/0/0/0")[0].status, 503)

    def test_photos_from_above(self):
        self.services.satellite_file = self.map_file
        self.assertEqual(self.ask("GET", "/v1/map/satellite", token=None), (200, {"year": None}))
        self.assertEqual(self.load("/v1/map/satellite/16/3930/6080")[0].status, 404)
        connection = create_map_file(self.map_file)
        add_tile(connection, 16, 3930, 6080, b"a photo")
        write_photo_year(connection, 2023)
        finish_map_file(connection)
        self.assertEqual(self.ask("GET", "/v1/map/satellite", token=None), (200, {"year": 2023}))
        response, content = self.load("/v1/map/satellite/16/3930/6080")
        self.assertEqual((response.status, response.headers["Content-Type"]), (200, "image/webp"))
        self.assertEqual(content, b"a photo")
        for outside in ("16/0/0", "17/0/0"):
            self.assertEqual(self.load(f"/v1/map/satellite/{outside}")[0].status, 404)

    def test_fonts_and_icons(self):
        response, content = self.load("/v1/map/fonts/Noto%20Sans%20Regular/0-255.pbf")
        self.assertEqual(response.status, 200)
        self.assertTrue(content)
        response, content = self.load("/v1/map/sprites/light@2x.png")
        self.assertEqual((response.status, response.headers["Content-Type"]), (200, "image/png"))

    def test_letters_the_fonts_lack_are_empty(self):
        response, content = self.load("/v1/map/fonts/Noto%20Sans%20Regular/19968-20223.pbf")
        self.assertEqual((response.status, content), (200, b""))

    def test_other_files_are_out_of_reach(self):
        wrong_paths = [
            "fonts/OFL.txt/0-255.pbf",
            "fonts/Other%20Font/0-255.pbf",
            "fonts/Noto%20Sans%20Regular/..%2F0-255.pbf",
            "fonts/../0-255.pbf",
            "sprites/LICENSE.md",
            "sprites/..%2F__init__.py",
            "sprites/..%2F..%2Fsecret.json",
        ]
        for path in wrong_paths:
            with self.subTest(path=path):
                self.assertEqual(self.load(f"/v1/map/{path}")[0].status, 404)

    def test_unknown_call_is_not_found(self):
        self.assertEqual(self.ask("GET", "/v1/nothing")[0], 404)

    def test_log_holds_no_search_place_or_person(self):
        self.build_search()
        self.build_map()
        self.ask("POST", "/v1/search", SEARCH)
        self.load("/v1/map/tiles/14/3930/6080")
        log_text = self.wait_for_log("/v1/map/tiles")
        self.assertIn("/v1/search", log_text)
        self.assertIn("/v1/search", log_text)
        for private_text in ("bakery", "Bakery", "42.0", "-93.6", "3930", "6080", "alex"):
            self.assertNotIn(private_text, log_text)


if __name__ == "__main__":
    unittest.main()
