"""Saved places and recent searches: whose they are, and that the file hides them."""

import datetime
import os
import tempfile
import unittest

from kevinmaps.store.crypto import Keyring, StoreKeyError
from kevinmaps.store.places import MOST_RECENT, MOST_SAVED, PlaceStore, TooManyPlaces

ALEX = "u_alex@example.com"
SAM = "u_sam@example.com"


def make_place(name, label=""):
    """Makes the part of a place that the store looks at."""
    return {"name": name, "label": label, "address": "14 Grand Avenue"}


class PlaceStoreTest(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.path = os.path.join(folder.name, "places.sqlite")
        self.today = datetime.date(2027, 1, 1)
        self.store = self.open(b"k" * 32)

    def open(self, key):
        """Opens the store with a key."""
        store = PlaceStore(self.path, Keyring(key), find_today=lambda: self.today)
        self.addCleanup(store.close)
        return store

    def test_each_person_has_their_own_places(self):
        self.store.save(ALEX, make_place("Grandma"))
        self.assertEqual(self.store.read(SAM), {"saved": [], "recent": []})
        reopened = self.open(b"k" * 32)
        self.assertEqual(reopened.read(ALEX)["saved"][0]["name"], "Grandma")

    def test_names_are_kept_and_hidden(self):
        self.store.remember_name(ALEX, "Alex")
        self.store.remember_name(SAM, "Sam")
        reopened = self.open(b"k" * 32)
        self.assertEqual(reopened.names(), {ALEX: "Alex", SAM: "Sam"})
        self.assertEqual(reopened.stand_in_id(ALEX), self.store.stand_in_id(ALEX))
        with open(self.path, "rb") as file:
            content = file.read()
        self.assertNotIn(b"Alex", content)
        self.assertNotIn(b"example.com", content)

    def test_a_name_goes_when_the_person_stays_away(self):
        self.store.remember_name(ALEX, "Alex")
        self.store.remember_name(SAM, "Sam")
        self.today = datetime.date(2027, 1, 20)
        self.store.remember_name(ALEX, "Alex")
        self.today = datetime.date(2027, 1, 31)
        self.assertEqual(self.store.names(), {ALEX: "Alex", SAM: "Sam"})
        self.today = datetime.date(2027, 2, 1)
        self.assertEqual(self.store.names(), {ALEX: "Alex"})
        self.store.remember_name(SAM, "Sam")
        self.assertEqual(self.store.names(), {ALEX: "Alex", SAM: "Sam"})

    def test_there_is_one_home(self):
        self.store.save(ALEX, make_place("Old house", "home"))
        self.store.save(ALEX, make_place("Office", "work"))
        lists = self.store.save(ALEX, make_place("New house", "home"))
        self.assertEqual([place["name"] for place in lists["saved"]], ["Office", "New house"])

    def test_a_removed_place_is_gone(self):
        place_id = self.store.save(ALEX, make_place("Grandma"))["saved"][0]["id"]
        self.assertEqual(self.store.remove(SAM, place_id)["saved"], [])
        self.assertEqual(len(self.store.read(ALEX)["saved"]), 1)
        self.assertEqual(self.store.remove(ALEX, place_id)["saved"], [])

    def test_too_many_places_are_refused(self):
        for number in range(MOST_SAVED):
            self.store.save(ALEX, make_place(f"Place {number}"))
        with self.assertRaises(TooManyPlaces):
            self.store.save(ALEX, make_place("One more"))
        self.assertEqual(len(self.store.read(ALEX)["saved"]), MOST_SAVED)

    def test_the_newest_search_is_on_top_and_comes_once(self):
        for number in range(MOST_RECENT + 5):
            self.store.add_recent(ALEX, make_place(f"Place {number}"))
        recent = self.store.add_recent(ALEX, make_place("Place 20"))["recent"]
        self.assertEqual(len(recent), MOST_RECENT)
        self.assertEqual([place["name"] for place in recent[:2]], ["Place 20", "Place 24"])
        self.assertEqual(self.store.clear_recent(ALEX)["recent"], [])

    def test_the_file_shows_no_place_and_no_person(self):
        self.store.save(ALEX, make_place("Grandma"))
        with open(self.path, "rb") as file:
            content = file.read()
        self.assertNotIn(b"Grandma", content)
        self.assertNotIn(b"alex", content)
        self.assertEqual(os.stat(self.path).st_mode & 0o777, 0o600)

    def test_another_key_is_refused(self):
        with self.assertRaises(StoreKeyError):
            self.open(b"x" * 32)


if __name__ == "__main__":
    unittest.main()
