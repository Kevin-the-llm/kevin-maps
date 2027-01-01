"""What the map knows about one spot."""

import os
import sqlite3
import tempfile
import unittest

from kevinmaps.search.at_point import find_at_point
from kevinmaps.search.find import open_search_file
from kevinmaps.search.index import add_addresses, add_places, create_search_file, finish_search_file
from tests.test_search import make_address, make_place

CORNER = (42.03, -93.63)
PLACES = [
    make_place("Elm Dental", "dentist", "12 Oak Street", "Ames", CORNER),
    make_place("Oak Park", "park", "", "Ames", (42.033, -93.63)),
    make_place("Oak Park", "park", "", "Des Moines", (41.6, -93.6)),
]
ADDRESSES = [
    make_address("12", "Oak Street", "Ames", CORNER),
    # About 50 m to the east.
    make_address("14", "Oak Street", "Ames", (42.03, -93.6294)),
]


class FindAtPointTest(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.path = os.path.join(folder.name, "search.sqlite")
        connection = create_search_file(self.path)
        add_places(connection, PLACES)
        add_addresses(connection, ADDRESSES)
        finish_search_file(connection)

    def find(self, name, latitude, longitude):
        """Asks for a spot of the map."""
        connection = open_search_file(self.path)
        self.addCleanup(connection.close)
        return find_at_point(connection, name, latitude, longitude)

    def test_a_label_is_the_place_with_that_name(self):
        found = self.find("Oak Park", *CORNER)
        self.assertEqual((found.name, found.city, found.kind), ("Oak Park", "Ames", "place"))

    def test_a_far_place_with_the_same_name_is_another_one(self):
        self.assertIsNone(self.find("Oak Park", 41.7, -93.6))

    def test_words_of_an_address_are_no_name(self):
        self.assertEqual(self.find("Oak", 42.03, -93.63).name, "Oak Park")
        self.assertEqual(self.find("Oak Street", 42.03, -93.63).kind, "address")

    def test_a_spot_without_a_label_is_the_nearest_address(self):
        self.assertEqual(self.find("", *CORNER).name, "12 Oak Street")
        self.assertEqual(self.find("", 42.03, -93.6293).name, "14 Oak Street")

    def test_a_field_has_no_address(self):
        self.assertIsNone(self.find("", 42.04, -93.63))

    def test_a_map_without_the_index_still_finds_places(self):
        with sqlite3.connect(self.path) as connection:
            connection.execute("DROP INDEX addresses_by_place")
        connection.close()
        self.assertIsNone(self.find("", *CORNER))
        self.assertEqual(self.find("Elm Dental", *CORNER).name, "Elm Dental")


if __name__ == "__main__":
    unittest.main()
