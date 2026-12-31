"""What Kevin learns about a place, as his server asks for it."""

import contextlib
import http.client
import io
import json
import os
import tempfile
import threading
import unittest

from kevinmaps.api.server import Services, make_api_server
from kevinmaps.search.index import (
    Address, Place, Town, add_addresses, add_places, add_towns, create_search_file, finish_search_file)
from kevinmaps.store.crypto import Keyring
from kevinmaps.store.places import PlaceStore

SECRET = "made-up-secret"
HOME = {
    "kind": "address", "label": "home", "name": "5 Hidden Ln", "category_name": "", "address": "5 Hidden Ln",
    "city": "Ames", "state": "IA", "postcode": "50010", "phone": "", "website": "",
    "latitude": 42.0, "longitude": -93.6,
}


def make_place(name, category, address, latitude=42.03):
    """Makes a place in Ames."""
    category_name = category.replace("_", " ").capitalize()
    return Place(name, category, category_name, address, "Ames", "IA", "50010", "", "", 0.9, latitude, -93.63)


class OwnerList:
    """Knows one person who may use the app."""

    def is_owner(self, person_id):
        return person_id == "u_alex@example.com"


class ServicePlaceTest(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        search_file = os.path.join(folder.name, "search.sqlite")
        self.build_search(search_file)
        self.log = io.StringIO()
        capture = contextlib.redirect_stdout(self.log)
        capture.__enter__()
        self.addCleanup(capture.__exit__, None, None, None)
        self.places = PlaceStore(os.path.join(folder.name, "places.sqlite"), Keyring(b"k" * 32))
        self.addCleanup(self.places.close)
        self.services = Services(
            OwnerList(), search_file, "", places=self.places, service_secret=SECRET)
        self.server = make_api_server(self.services, "127.0.0.1", 0)
        self.addCleanup(self.server.server_close)
        threading.Thread(target=self.server.serve_forever, daemon=True).start()
        self.addCleanup(self.server.shutdown)

    def build_search(self, path):
        """Writes a search file with a few places."""
        connection = create_search_file(path)
        add_places(connection, [
            make_place("Oak Dental", "dentist", "12 Main St Ste 3"),
            make_place("Main Street Bakery", "bakery", "12 Main St"),
            make_place("Corner Grocery", "grocery_store", "40 Elm St", latitude=42.04),
            make_place("Far Grocery", "grocery_store", "900 Elm St", latitude=42.5),
            make_place("Corner Shop", "gift_shop", "1 North St", latitude=42.0),
            make_place("Corner Shop", "gift_shop", "1 South St", latitude=41.6),
            make_place("Park Street Diner", "restaurant", "2 Park St", latitude=42.031),
        ])
        add_addresses(connection, [
            Address("12", "Main Street", "Ames", "IA", "50010", 42.03, -93.63),
            Address("7", "Oak Street", "Ames", "IA", "50010", 42.03, -93.63),
        ])
        add_towns(connection, [Town("Ames", "city", "IA", 66000, 42.03, -93.62)])
        finish_search_file(connection)

    def ask(self, text, secret=SECRET, email="Alex@example.com"):
        """Returns the status and the JSON of a question by Kevin's server."""
        connection = http.client.HTTPConnection("127.0.0.1", self.server.server_port)
        self.addCleanup(connection.close)
        headers = {"Content-Type": "application/json", "X-MCP-Secret": secret, "X-User-Email": email}
        connection.request("POST", "/v1/service/place", json.dumps({"text": text}), headers)
        response = connection.getresponse()
        return response.status, json.loads(response.read())

    def names(self, results):
        """Returns only the names of some results."""
        return [result["name"] for result in results]

    def test_an_address_has_its_businesses(self):
        status, body = self.ask("12 Main Street, Ames, IA")
        self.assertEqual((status, body["place"]["name"]), (200, "12 Main Street"))
        self.assertEqual(sorted(self.names(body["at_address"])), ["Main Street Bakery", "Oak Dental"])
        self.assertEqual(body["others"], [])

    def test_a_house_has_the_nearest_of_each_kind_around_it(self):
        body = self.ask("7 Oak St, Ames")[1]
        # The diner is on Park Street, and is no park.
        self.assertEqual(self.names(body["nearby"]), ["Corner Grocery", "Park Street Diner"])
        self.assertEqual(body["at_address"], [])

    def test_a_business_is_found_by_its_name(self):
        body = self.ask("Oak Dental in Ames")[1]
        self.assertEqual(body["place"]["name"], "Oak Dental")
        self.assertEqual(body["nearby"], [])

    def test_a_business_in_a_suite_has_the_others_in_its_house(self):
        body = self.ask("Oak Dental in Ames")[1]
        self.assertEqual(self.names(body["at_address"]), ["Main Street Bakery"])

    def test_a_town_is_no_house(self):
        body = self.ask("Ames")[1]
        self.assertEqual((body["place"]["name"], body["nearby"]), ("Ames", []))

    def test_an_unknown_house_is_not_another_one(self):
        for text in ("13 Main St, Ames", "7000 Oak St, Ames", "zzyzx"):
            with self.subTest(text=text):
                self.assertEqual(self.ask(text), (200, {"place": None}))

    def test_takes_the_nearest_one_to_a_saved_home_and_keeps_it_secret(self):
        self.assertEqual(self.ask("Corner Shop")[1]["place"]["address"], "1 South St")
        self.places.save("u_alex@example.com", HOME)
        body = self.ask("Corner Shop")[1]
        self.assertEqual(body["place"]["address"], "1 North St")
        self.assertNotIn("Hidden", json.dumps(body))
        self.assertNotIn("distance_km", json.dumps(body))

    def test_only_kevins_server_may_ask_and_only_for_an_owner(self):
        self.assertEqual(self.ask("Ames", secret="wrong")[0], 403)
        self.assertEqual(self.ask("Ames", email="guest@example.com")[0], 403)
        self.services.service_secret = ""
        self.assertEqual(self.ask("Ames", secret="")[0], 403)

    def test_wrong_words_are_refused_and_none_are_logged(self):
        for text in (" ", None, "x" * 201):
            self.assertEqual(self.ask(text)[0], 400)
        self.ask("7 Oak St, Ames")
        self.assertNotIn("Oak", self.log.getvalue())


if __name__ == "__main__":
    unittest.main()
