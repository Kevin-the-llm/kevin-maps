"""What Valhalla is asked, and how its answers are read."""

import contextlib
import io
import json
import unittest
import urllib.error

from kevinmaps.routes import NoRoute, RoutesDown, ValhallaRoutes, route_question

VALHALLA_URL = "http://kevin-maps-routes.kevin.svc.cluster.local:8002"
HOME = (41.59, -93.61)
AMES = (42.03, -93.63)
BAKERY = (41.8, -93.6)


class FakeValhalla:
    """Answers with this text, or raises this error."""

    def __init__(self, answer):
        self.answer = answer
        self.request = None

    def __call__(self, request, timeout):
        self.request = request
        if isinstance(self.answer, Exception):
            raise self.answer
        return io.BytesIO(self.answer.encode())


def http_error(status):
    """Makes the error for an answer with this status."""
    return urllib.error.HTTPError(VALHALLA_URL, status, "no", {}, io.BytesIO())


class ValhallaRoutesTest(unittest.TestCase):
    def find(self, answer, stops=(HOME, AMES), mode="drive"):
        """Asks for a route, and keeps the question."""
        valhalla = FakeValhalla(answer)
        self.log = io.StringIO()
        try:
            with contextlib.redirect_stdout(self.log):
                return ValhallaRoutes(VALHALLA_URL, valhalla).find(stops, mode)
        finally:
            self.url = valhalla.request.full_url
            self.question = json.loads(valhalla.request.data)

    def test_asks_for_other_ways_and_spoken_words(self):
        self.assertEqual(self.find('{"routes": [{"distance": 5}]}'), [{"distance": 5}])
        self.assertEqual(self.url, VALHALLA_URL + "/route")
        self.assertEqual(self.question["locations"][0], {"lat": 41.59, "lon": -93.61})
        self.assertEqual(self.question["costing"], "auto")
        self.assertEqual(self.question["alternates"], 2)
        self.assertTrue(self.question["voice_instructions"])

    def test_a_stop_between_has_no_other_ways(self):
        self.find('{"routes": [{}]}', stops=(HOME, BAKERY, AMES), mode="cycle")
        self.assertEqual(len(self.question["locations"]), 3)
        self.assertEqual(self.question["costing"], "bicycle")
        self.assertNotIn("alternates", self.question)

    def test_avoids_what_the_person_does_not_want(self):
        question = route_question((HOME, AMES), "drive", unwanted_roads=["tolls", "highways"])
        self.assertEqual(question["costing_options"], {"auto": {"use_tolls": 0, "use_highways": 0}})
        self.assertNotIn("costing_options", route_question((HOME, AMES), "drive"))

    def test_no_road_is_not_trouble(self):
        with self.assertRaises(NoRoute):
            self.find(http_error(400))

    def test_trouble_and_nonsense(self):
        for answer in [http_error(500), TimeoutError(), "<html>", "[]", '{"routes": []}', '{"routes": 3}']:
            with self.subTest(answer=answer):
                with self.assertRaises(RoutesDown):
                    self.find(answer)
                self.assertIn("routes_failed", self.log.getvalue())
                self.assertNotIn("41.59", self.log.getvalue())

    def test_a_trip_never_leaves_the_cluster_over_plain_http(self):
        with self.assertRaises(ValueError):
            ValhallaRoutes("http://valhalla.example.com", None)


if __name__ == "__main__":
    unittest.main()
