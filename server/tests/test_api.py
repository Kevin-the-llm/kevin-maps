"""The API, asked over HTTP as the app does."""

import contextlib
import http.client
import io
import json
import os
import tempfile
import threading
import time
import unittest

from kevinmaps.api.auth import LoginCheckDown
from kevinmaps.api.server import Services, make_api_server
from kevinmaps.models import Person
from kevinmaps.search.index import Place, add_places, create_search_file, finish_search_file

BAKERY = Place("Secret Bakery", "bakery", "Bakery", "1 Main St", "Ames", "IA", "50010", "", "", 0.9, 42.03, -93.63)
SEARCH = {"text": "bakery", "latitude": 42.0, "longitude": -93.6}


class FakeAuth:
    """Knows one login. "down" is a login that nobody can check right now."""

    def person_for(self, token):
        if token == "down":
            raise LoginCheckDown()
        if token == "good":
            return Person("u_alex@example.com", "Alex")
        return None


class ApiTest(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.search_file = os.path.join(folder.name, "search.sqlite")
        self.log = io.StringIO()
        capture = contextlib.redirect_stdout(self.log)
        capture.__enter__()
        self.addCleanup(capture.__exit__, None, None, None)
        self.server = make_api_server(Services(FakeAuth(), self.search_file), "127.0.0.1", 0)
        self.addCleanup(self.server.server_close)
        threading.Thread(target=self.server.serve_forever, daemon=True).start()
        self.addCleanup(self.server.shutdown)

    def build_map(self):
        """Writes a search file with one bakery."""
        connection = create_search_file(self.search_file)
        add_places(connection, [BAKERY])
        finish_search_file(connection)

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
        self.build_map()
        status, body = self.ask("POST", "/v1/search", SEARCH)
        self.assertEqual(status, 200)
        found = body["results"][0]
        self.assertEqual((found["name"], found["city"], found["kind"]), ("Secret Bakery", "Ames", "place"))
        self.assertNotIn("score", found)

    def test_search_needs_a_known_login(self):
        self.build_map()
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

    def test_unknown_call_is_not_found(self):
        self.assertEqual(self.ask("GET", "/v1/nothing")[0], 404)

    def test_log_holds_no_search_place_or_person(self):
        self.build_map()
        self.ask("POST", "/v1/search", SEARCH)
        log_text = self.wait_for_log("/v1/search")
        self.assertIn("/v1/search", log_text)
        for private_text in ("bakery", "Bakery", "42.0", "-93.6", "alex"):
            self.assertNotIn(private_text, log_text)


if __name__ == "__main__":
    unittest.main()
