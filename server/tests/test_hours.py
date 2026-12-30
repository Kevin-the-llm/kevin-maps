"""Opening hours, as OpenStreetMap writes them."""

import json
import os
import tempfile
import unittest

from kevinmaps.search.index import Place
from mapbuild.hours import read_hours

try:
    from mapbuild.osm_hours import read_osm_hours, with_hours
except ImportError:
    # The server's own image has none of the build's libraries.
    read_osm_hours = None

NINE_TO_FIVE = [[540, 1020]]

FEATURES = """<osm version="0.6">
  <node id="1" version="1" lat="42.0" lon="-93.6">
    <tag k="shop" v="supermarket"/><tag k="name" v="Hill's Foods"/><tag k="opening_hours" v="06:00-22:00"/>
  </node>
  <node id="2" version="1" lat="42.0003" lon="-93.6">
    <tag k="amenity" v="fuel"/><tag k="name" v="Hill's Foods"/><tag k="opening_hours" v="24/7"/>
  </node>
  <node id="3" version="1" lat="42.1" lon="-93.6">
    <tag k="amenity" v="cafe"/><tag k="name" v="The Oak Cafe"/><tag k="opening_hours" v="09:00-17:00"/>
  </node>
  <node id="4" version="1" lat="42.2" lon="-93.6">
    <tag k="name" v="Twins"/><tag k="opening_hours" v="09:00-17:00"/>
  </node>
  <node id="5" version="1" lat="42.2001" lon="-93.6">
    <tag k="name" v="Twins"/><tag k="opening_hours" v="10:00-17:00"/>
  </node>
</osm>
"""


def make_place(name, latitude, category_name=""):
    """Makes a place as it comes from Overture, without hours."""
    return Place(name, "", category_name, "", "Ames", "IA", "", "", "", 0.9, latitude, -93.6)


class ReadHoursTest(unittest.TestCase):
    def test_reads_days_and_times(self):
        week = read_hours("Mo-Fr 09:00-17:00; Sa 08:30-12:00,13:00-15:00")
        self.assertEqual(week, [NINE_TO_FIVE] * 5 + [[[510, 720], [780, 900]], []])
        self.assertEqual(read_hours("Mo,We-Th 09:00-17:00")[:4], [NINE_TO_FIVE, [], NINE_TO_FIVE, NINE_TO_FIVE])
        self.assertEqual(read_hours("09:00-17:00"), [NINE_TO_FIVE] * 7)
        self.assertEqual(read_hours("24/7"), [[[0, 1440]]] * 7)

    def test_a_night_goes_on_after_midnight(self):
        self.assertEqual(read_hours("Fr 17:00-02:00")[4], [[1020, 1560]])
        self.assertEqual(read_hours("Su-Mo 17:00-24:00")[0], [[1020, 1440]])

    def test_a_later_rule_replaces_the_day(self):
        self.assertEqual(read_hours("Mo-Su 09:00-17:00; Su off")[6], [])
        self.assertEqual(read_hours("Mo 08:00-09:00, Mo 09:00-17:00")[0], [[480, 540], [540, 1020]])

    def test_holidays_do_not_hide_the_week(self):
        for text in ("Mo-Su 09:00-17:00; PH off", "Mo-Su 09:00-17:00; Dec 25: off; Nov Th[4] off"):
            with self.subTest(text=text):
                self.assertEqual(read_hours(text), [NINE_TO_FIVE] * 7)

    def test_a_rule_after_a_holiday_still_replaces_the_day(self):
        sunday = read_hours("Mo-Su 09:00-17:00, PH off; Su 10:00-12:00")[6]
        self.assertEqual(sunday, [[600, 720]])

    def test_anything_else_is_unknown(self):
        texts = [
            "", "sunrise-sunset", "Mo-Fr 09:00+", "Apr-Oct 09:00-17:00", 'Mo-Fr 09:00-17:00 "call first"', "off",
            "Mo-Fr 09:00-17:00 || Sa 10:00-12:00", "Mo-Fr 9-5", "Mo-Fr 09:00-17:00; Sa by appointment", "PH off",
            "Mo-Su 09:00-17:00; Nov 01-Mar 31 off"]
        for text in texts:
            with self.subTest(text=text):
                self.assertIsNone(read_hours(text))


@unittest.skipIf(read_osm_hours is None, "needs the build's libraries")
class WithHoursTest(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        path = os.path.join(folder.name, "iowa.osm")
        with open(path, "w", encoding="utf-8") as file:
            file.write(FEATURES)
        # The same file twice, as at a border.
        self.nearby = read_osm_hours({"IA": path, "MN": path})

    def find(self, place):
        """Returns the hours of the place's Monday, or None."""
        [found] = with_hours([place], self.nearby)
        return json.loads(found.hours)[0] if found.hours else None

    def test_the_same_name_nearby_has_the_hours(self):
        self.assertEqual(self.find(make_place("Oak Cafe", 42.1004)), NINE_TO_FIVE)
        self.assertIsNone(self.find(make_place("Oak Cafe", 42.102)))
        self.assertIsNone(self.find(make_place("Oak", 42.1)))

    def test_a_store_does_not_get_the_hours_of_its_gas_station(self):
        self.assertEqual(self.find(make_place("Hill's Foods", 42.0, "Grocery store")), [[360, 1320]])
        self.assertEqual(self.find(make_place("Hill's Foods", 42.0, "Gas station")), [[0, 1440]])

    def test_two_answers_are_none(self):
        self.assertIsNone(self.find(make_place("Twins", 42.2)))


if __name__ == "__main__":
    unittest.main()
