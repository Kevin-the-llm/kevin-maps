"""Which places a search along the route finds, and what their detours cost."""

import contextlib
import io
import json
import os
import tempfile
import unittest

from kevinmaps.routes import NoRoute, RoutesDown, ValhallaRoutes
from kevinmaps.search.along import distances_ahead, find_along_route
from kevinmaps.search.find import open_search_file
from kevinmaps.search.index import add_places, create_search_file, finish_search_file
from tests.test_search import make_place

# 0.1 degrees of latitude are about 11 km, so this drive north is about 44 km.
ROUTE = [(41.6, -93.6), (41.7, -93.6), (41.8, -93.6), (41.9, -93.6), (42.0, -93.6)]
PLACES = [
    make_place("Behind", "gas station", "", "Des Moines", (41.55, -93.6)),
    make_place("Far Off", "gas station", "", "Ankeny", (41.75, -93.5)),
    make_place("Side Road", "gas station", "", "Ankeny", (41.85, -93.62)),
    make_place("New Name", "gas station", "", "Ames", (41.95, -93.6)),
    make_place("Sooner", "gas station", "", "Ankeny", (41.75, -93.601)),
    make_place("Old Name", "gas station", "", "Ames", (41.9501, -93.601)),
    make_place("Casey's", "convenience store", "", "Ankeny", (41.76, -93.6)),
    make_place("Casey Rice, DDS", "dentist", "", "Ankeny", (41.65, -93.6)),
    make_place("Book Shop", "book store", "1 Gas Street", "Station City", (41.7, -93.6)),
]
VALHALLA_URL = "http://kevin-maps-routes.kevin.svc.cluster.local:8002"


def times_answer(to_place, without_stop, back_to_route):
    """Writes the times as Valhalla does."""
    return {
        "sources_to_targets": [
            [{"time": to_place}, {"time": without_stop}],
            [{"time": 0}, {"time": back_to_route}],
        ]
    }


class FindAlongRouteTest(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        path = os.path.join(folder.name, "search.sqlite")
        connection = create_search_file(path)
        add_places(connection, PLACES)
        finish_search_file(connection)
        self.connection = open_search_file(path)
        self.addCleanup(self.connection.close)

    def names(self, text, most_km_off_route=3):
        """Searches along the route, and returns the names."""
        found = find_along_route(self.connection, text, ROUTE, most_km_off_route, 10)
        return [place.place.name for place in found]

    def test_only_places_ahead_and_near_the_route(self):
        self.assertEqual(self.names("gas station", most_km_off_route=1), ["Sooner", "New Name"])

    def test_a_wider_search_finds_the_side_road(self):
        self.assertEqual(self.names("gas station"), ["Sooner", "Side Road", "New Name"])

    def test_a_name_means_the_store_and_not_a_dentist(self):
        self.assertEqual(self.names("caseys"), ["Casey's"])

    def test_nothing_typed_and_nothing_found(self):
        self.assertEqual(self.names(" "), [])
        self.assertEqual(self.names("zoo"), [])

    def test_says_how_far_ahead(self):
        found = find_along_route(self.connection, "gas station", ROUTE, 3, 1)[0]
        self.assertAlmostEqual(found.km_ahead, 16.7, delta=0.3)


class AddedSecondsTest(unittest.TestCase):
    def added_seconds(self, *answers):
        """Asks for the detour to "Sooner", and keeps the questions."""
        self.questions = []
        remaining = list(answers)

        def open_url(request, timeout):
            self.url = request.full_url
            self.questions.append(json.loads(request.data))
            return io.BytesIO(json.dumps(remaining.pop(0)).encode())

        routes = ValhallaRoutes(VALHALLA_URL, open_url)
        with contextlib.redirect_stdout(io.StringIO()):
            return routes.added_seconds(ROUTE, distances_ahead(ROUTE), (41.75, -93.601), 16.7, "drive")

    def test_leaves_the_route_before_the_place_and_rejoins_after_it(self):
        self.assertEqual(self.added_seconds(times_answer(200, 300, 220)), 120)
        self.assertEqual(self.url, VALHALLA_URL + "/sources_to_targets")
        question = self.questions[0]
        self.assertEqual(question["sources"][0]["lat"], 41.7)
        self.assertEqual(question["targets"][1]["lat"], 41.8)
        self.assertEqual(question["sources"][0]["heading"], 0)

    def test_a_parking_lot_without_a_road_uses_the_road_beside_it(self):
        self.assertEqual(self.added_seconds(times_answer(None, 300, None), times_answer(200, 300, 160)), 60)
        self.assertIn("search_filter", self.questions[1]["sources"][1])

    def test_no_way_there(self):
        with self.assertRaises(NoRoute):
            self.added_seconds(times_answer(None, 300, None), times_answer(None, 300, None))

    def test_nonsense_is_trouble(self):
        with self.assertRaises(RoutesDown):
            self.added_seconds({"sources_to_targets": []})


if __name__ == "__main__":
    unittest.main()
