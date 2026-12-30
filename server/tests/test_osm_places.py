"""Which features of OpenStreetMap become places."""

import os
import tempfile
import unittest

try:
    from mapbuild.osm_places import read_osm_places
except ImportError:
    # The server's own image has none of the build's libraries.
    read_osm_places = None

FEATURES = """<osm version="0.6">
  <node id="1" version="1" lat="42.0" lon="-93.6"><tag k="amenity" v="toilets"/></node>
  <node id="2" version="1" lat="42.1" lon="-93.6">
    <tag k="amenity" v="toilets"/><tag k="access" v="private"/>
  </node>
  <node id="3" version="1" lat="42.2" lon="-93.6">
    <tag k="amenity" v="charging_station"/><tag k="operator" v="Prairie Power"/>
  </node>
  <node id="4" version="1" lat="42.3" lon="-93.6"><tag k="amenity" v="cafe"/></node>
  <node id="5" version="1" lat="41.0" lon="-93.0"/>
  <node id="6" version="1" lat="41.2" lon="-93.2"/>
  <way id="7" version="1">
    <nd ref="5"/><nd ref="6"/>
    <tag k="highway" v="rest_area"/><tag k="name" v="Mitchellville Rest Area"/>
  </way>
</osm>
"""


@unittest.skipIf(read_osm_places is None, "needs the build's libraries")
class OsmPlacesTest(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        path = os.path.join(folder.name, "iowa.osm")
        with open(path, "w", encoding="utf-8") as file:
            file.write(FEATURES)
        # The same file twice, as at a border.
        self.places = list(read_osm_places({"IA": path, "MN": path}))

    def test_public_places_come_once(self):
        names = [place.name for place in self.places]
        self.assertEqual(names, ["Restroom", "Prairie Power", "Mitchellville Rest Area"])
        self.assertEqual(self.places[0].state, "IA")

    def test_a_lot_is_in_the_middle_of_its_corners(self):
        rest_area = self.places[2]
        self.assertAlmostEqual(rest_area.latitude, 41.1)
        self.assertAlmostEqual(rest_area.longitude, -93.1)

    def test_people_find_them_by_other_words(self):
        self.assertIn("bathroom", self.places[0].category)
        self.assertEqual(self.places[1].category_name, "Charging station")


if __name__ == "__main__":
    unittest.main()
