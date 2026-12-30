"""Places as people write them into an event."""

import os
import tempfile
import unittest

from kevinmaps.search.find import open_search_file
from kevinmaps.search.index import Address, Place, add_addresses, add_places, create_search_file, finish_search_file
from kevinmaps.search.written import find_written_place, list_spellings


def make_place(name, address):
    """Makes a place in Ames."""
    return Place(name, "dentist", "Dentist", address, "Ames", "IA", "50010", "", "", 0.9, 42.03, -93.63)


class WrittenPlaceTest(unittest.TestCase):
    def find(self, text):
        """Returns the name of the place that the text means."""
        with tempfile.TemporaryDirectory() as folder:
            path = os.path.join(folder, "search.sqlite")
            connection = create_search_file(path)
            add_places(connection, [make_place("Oak Dental", "12 Main St"), make_place("Room 4 More", "9 Elm St")])
            add_addresses(connection, [Address("7", "Oak Street", "Ames", "IA", "50010", 42.0, -93.6)])
            finish_search_file(connection)
            connection = open_search_file(path)
            self.addCleanup(connection.close)
            found = find_written_place(connection, text, 42.0, -93.6)
        return found.name if found else None

    def test_an_address_can_have_a_room_and_a_country(self):
        self.assertEqual(self.find("Oak Dental\n12 Main Street, Suite 3\nAmes, IA 50010\nUnited States"), "Oak Dental")
        self.assertEqual(self.find("7 Oak St #2, Ames, IA 50010, USA"), "7 Oak Street")

    def test_a_house_is_enough_when_the_name_is_unknown(self):
        self.assertEqual(self.find("Grandma, 7 Oak Street, Ames"), "7 Oak Street")

    def test_a_name_alone_must_be_whole(self):
        self.assertEqual(self.find("Oak Dental, Ames"), "Oak Dental")
        for text in ("Room 4", "Oak", "Mom's house", "12", ""):
            with self.subTest(text=text):
                self.assertIsNone(self.find(text))

    def test_the_whole_text_comes_first(self):
        self.assertEqual(list_spellings("Oak Dental, 12 Main St, USA"), ["Oak Dental, 12 Main St", "12 Main St"])


if __name__ == "__main__":
    unittest.main()
