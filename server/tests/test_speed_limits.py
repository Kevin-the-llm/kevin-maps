"""The state's speed limits on the roads from OpenStreetMap."""

import contextlib
import io
import json
import os
import tempfile
import unittest
from unittest import mock

try:
    import osmium

    from mapbuild import speed_limits
except ImportError:
    # The server's own image has none of the build's libraries.
    speed_limits = None

# Lincoln Way goes east, and Duff Avenue north from the middle of it. One degree is
# about 83 km to the east and 111 km to the north here.
LINCOLN_WAY = [(-93.620, 42.020), (-93.610, 42.020)]
DUFF_AVENUE = [(-93.615, 42.020), (-93.615, 42.030)]


@unittest.skipIf(speed_limits is None, "needs the build's libraries")
class StateRoadsTest(unittest.TestCase):
    def setUp(self):
        self.roads = speed_limits.StateRoads()
        self.roads.add(LINCOLN_WAY, speed_limits.StateRoad(35, False))
        self.roads.add(DUFF_AVENUE, speed_limits.StateRoad(25, True))

    def limit_of(self, positions):
        return self.roads.road_along(positions).limit_mph

    def test_a_road_beside_the_states_line_gets_its_limit(self):
        # About 6 meters to the north, and drawn the other way.
        self.assertEqual(self.limit_of([(-93.611, 42.02005), (-93.619, 42.02005)]), 35)

    def test_a_crossing_road_gets_no_limit_from_the_other(self):
        self.assertEqual(self.limit_of([(-93.615, 42.0201), (-93.615, 42.0205)]), 25)
        self.assertIsNone(self.limit_of([(-93.617, 42.0199), (-93.617, 42.0201)]))

    def test_a_road_further_away_gets_none(self):
        # A frontage road, about 30 meters beside the highway.
        self.assertIsNone(self.limit_of([(-93.619, 42.0203), (-93.611, 42.0203)]))

    def test_a_road_gets_a_limit_only_when_most_of_it_has_that(self):
        self.roads.add([(-93.610, 42.020), (-93.600, 42.020)], speed_limits.StateRoad(55, False))
        self.assertEqual(self.limit_of([(-93.612, 42.020), (-93.601, 42.020)]), 55)
        half_and_half = self.roads.road_along([(-93.615, 42.020), (-93.605, 42.020)])
        self.assertEqual(half_and_half, speed_limits.StateRoad(None, False))

    def test_a_road_with_one_known_point_gets_none(self):
        self.assertIsNone(self.limit_of([(-93.615, 42.020)]))

    def test_the_new_file_has_the_old_roads_and_the_new_limits(self):
        ways = [
            {"highway": "primary", "name": "Lincoln Way"},
            {"highway": "primary", "maxspeed": "30 mph"},
            {"highway": "service"},
            {"waterway": "stream"},
        ]
        with tempfile.TemporaryDirectory() as folder:
            old_file = os.path.join(folder, "iowa.osm.pbf")
            new_file = os.path.join(folder, "new.osm.pbf")
            with osmium.SimpleWriter(old_file) as writer:
                for number, position in enumerate(LINCOLN_WAY, start=1):
                    writer.add_node(osmium.osm.mutable.Node(id=number, location=position))
                for number, tags in enumerate(ways, start=1):
                    writer.add_way(osmium.osm.mutable.Way(id=number, nodes=[1, 2], tags=tags))
            with contextlib.redirect_stdout(io.StringIO()):
                speed_limits.add_limits(old_file, new_file, self.roads)
            kinds = [thing.type_str() for thing in osmium.FileProcessor(new_file)]
            new_tags = [dict(way.tags) for way in osmium.FileProcessor(new_file, osmium.osm.WAY)]
        self.assertEqual(kinds, ["n", "n", "w", "w", "w", "w"])
        self.assertEqual(new_tags, [ways[0] | {"maxspeed": "35 mph"}, *ways[1:]])


@unittest.skipIf(speed_limits is None, "needs the build's libraries")
class TagsTest(unittest.TestCase):
    def added(self, tags, limit_mph, is_unpaved):
        """Returns the tags that a road gets or changes."""
        new_tags = speed_limits.add_what_the_state_knows(
            tags, speed_limits.StateRoad(limit_mph, is_unpaved))
        return {tag: value for tag, value in new_tags.items() if tags.get(tag) != value}

    def test_a_limit_from_openstreetmap_stays(self):
        self.assertEqual(self.added({"maxspeed": "45 mph"}, 55, False), {})
        self.assertEqual(self.added({"maxspeed:forward": "45 mph"}, 55, False), {})

    def test_a_highway_raised_to_60_gets_the_new_limit(self):
        self.assertEqual(self.added({"maxspeed": "55 mph"}, 60, False), {"maxspeed": "60 mph"})

    def test_trips_on_gravel_count_with_the_usual_speed(self):
        self.assertEqual(self.added({}, 55, True), {
            "maxspeed": "55 mph", "surface": "unpaved", "maxspeed:practical": "40 mph"})
        self.assertEqual(self.added({"surface": "gravel", "maxspeed": "50 mph"}, None, None),
                         {"maxspeed:practical": "40 mph"})

    def test_gravel_with_a_low_limit_needs_no_other_speed(self):
        self.assertEqual(self.added({}, 25, True), {"maxspeed": "25 mph", "surface": "unpaved"})

    def test_a_surface_from_openstreetmap_stays(self):
        self.assertEqual(self.added({"surface": "asphalt"}, 55, True), {"maxspeed": "55 mph"})

    def test_a_road_the_state_does_not_know_stays_as_it_is(self):
        self.assertEqual(self.added({"maxspeed": "90"}, None, None), {})


@unittest.skipIf(speed_limits is None, "needs the build's libraries")
class DownloadTest(unittest.TestCase):
    def download(self, pages):
        """Downloads from a layer that answers with these pages."""
        answers = [io.BytesIO(json.dumps({"features": page}).encode()) for page in pages]
        with mock.patch.object(speed_limits.download, "open_url", side_effect=answers) as open_url:
            roads = speed_limits.download_state_roads()
        self.urls = [call.args[0] for call in open_url.call_args_list]
        return roads

    def test_asks_for_page_after_page(self):
        first = {"attributes": {"OBJECTID": 7, "SPEED_LIMIT": 35, "SURFACE_TYPE": 70}, "geometry": {"paths": [LINCOLN_WAY]}}
        second = {"attributes": {"OBJECTID": 9, "SPEED_LIMIT": 25, "SURFACE_TYPE": 20}}
        with mock.patch.object(speed_limits, "FEWEST_ROADS", 2):
            roads = self.download([[first], [second], []])
        self.assertEqual(roads.road_along(LINCOLN_WAY), speed_limits.StateRoad(35, False))
        self.assertIn("OBJECTID+%3E+9", self.urls[2])

    def test_stops_when_the_layer_is_almost_empty(self):
        with self.assertRaises(SystemExit):
            self.download([[]])
