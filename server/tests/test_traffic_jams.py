"""Reading Iowa's road sensors, and finding slow traffic on a route."""

import contextlib
import io
import json
import unittest

from kevinmaps.traffic.client import RoadNews
from kevinmaps.traffic.events import SLOW
from kevinmaps.traffic.jams import find_jams
from kevinmaps.traffic.on_route import route_spots
from kevinmaps.traffic.open_routes import find_open_routes
from kevinmaps.traffic.sensors import RoadSpeed, fetch_speeds, speed_json
from test_road_events import FakeRoutes, make_route, make_step

NOW = 1_800_000_000
TRAFFIC_URL = "http://kevin-maps-traffic.kevin.svc.cluster.local:8090"
START = (41.6, -93.6)
# About 11 km to the north.
END = (41.7, -93.6)


def sensor_feature(**fields):
    """Makes a sensor as the feed writes it."""
    usual = {"approach_direction": "e", "detector_id": "CBDS01-EB", "route_designator": "I-80W",
             "total_count": 60, "avg_speed": 50, "EditDate": (NOW - 60) * 1000}
    return {"geometry": {"type": "Point", "coordinates": [-95.9, 41.2]}, "properties": usual | fields}


def read_feed(*features):
    """Returns the speeds that a feed with these features gives."""
    content = json.dumps({"features": list(features)}).encode()
    with contextlib.redirect_stdout(io.StringIO()):
        return fetch_speeds(lambda _request, timeout: io.BytesIO(content), NOW)


def make_speed(latitude, kmh, road="I-35", direction="NB"):
    """Makes a sensor beside the road from START to END."""
    return RoadSpeed(f"S{latitude}", road, direction, kmh, (latitude, -93.6002))


class SensorFeedTest(unittest.TestCase):
    def test_reads_a_speed(self):
        self.assertEqual(read_feed(sensor_feature()), [RoadSpeed("CBDS01-EB", "I-80", "EB", 80.5, (41.2, -95.9))])

    def test_leaves_out_what_says_too_little(self):
        useless = [
            {"approach_direction": "n/a"}, {"approach_direction": "w"}, {"total_count": 2},
            {"avg_speed": 0}, {"avg_speed": None}, {"total_count": None}, {"EditDate": (NOW - 3600) * 1000}]
        for fields in useless:
            with self.subTest(fields=fields):
                self.assertEqual(read_feed(sensor_feature(**fields)), [])

    def test_an_empty_field_hides_no_other_sensor(self):
        for name in sensor_feature()["properties"]:
            with self.subTest(name=name):
                self.assertEqual(len(read_feed(sensor_feature(**{name: None}), sensor_feature())), 1)

    def test_trouble_is_no_speeds(self):
        self.assertEqual(read_feed({"geometry": None, "properties": {}}), [])


class JamsTest(unittest.TestCase):
    route = make_route(make_step([START, END], "", "I 35", kmh=100))

    def jams(self, *speeds):
        """Finds the jams on the way from START to END."""
        return find_jams(route_spots(self.route), list(speeds))

    def test_a_slow_part_takes_longer(self):
        [jam] = self.jams(make_speed(41.65, 50))
        self.assertEqual((jam.event.kind, jam.event.road, jam.event.summary), (SLOW, "I-35", "Cars go about 31 mph"))
        self.assertAlmostEqual(jam.first_spot.latitude, 41.65, places=3)
        # 3 km at 50 km/h and not at 100.
        self.assertAlmostEqual(jam.added_seconds, 108, delta=1)
        self.assertAlmostEqual(jam.km_long, 1.5, delta=0.01)

    def test_usual_traffic_is_no_jam(self):
        self.assertEqual(self.jams(make_speed(41.65, 80)), [])

    def test_a_few_seconds_are_no_jam(self):
        # Free road on both sides leaves only 300 m of slow road.
        free = [make_speed(41.6473, 100), make_speed(41.6527, 100)]
        self.assertEqual(self.jams(make_speed(41.65, 60), *free), [])

    def test_only_the_road_and_side_of_the_trip(self):
        self.assertEqual(self.jams(make_speed(41.65, 20, direction="SB"), make_speed(41.65, 20, road="US 6")), [])

    def test_slow_sensors_in_a_row_are_one_jam(self):
        [jam] = self.jams(make_speed(41.65, 50), make_speed(41.66, 25))
        self.assertIn("16 mph", jam.event.summary)
        self.assertEqual(len(jam.spot_numbers), 2)
        # 1.11 km between the sensors, and 1.5 km after the last one.
        self.assertAlmostEqual(jam.km_long, 2.61, delta=0.05)

    def test_free_road_between_makes_two_jams(self):
        jams = self.jams(make_speed(41.64, 50), make_speed(41.65, 100), make_speed(41.66, 50))
        self.assertEqual(len(jams), 2)

    def test_the_next_sensor_ends_the_slow_part(self):
        [jam] = self.jams(make_speed(41.65, 50), make_speed(41.655, 100))
        # 1.5 km before it, and half of the 0.56 km after it.
        self.assertAlmostEqual(jam.added_seconds, 1.78 * 36, delta=1)

    def test_a_route_without_times_has_no_jams(self):
        route = make_route(make_step([START, END], "", "I 35"))
        self.assertEqual(find_jams(route_spots(route), [make_speed(41.65, 20)]), [])

    def test_the_route_that_is_faster_now_comes_first(self):
        other_way = make_route(make_step([START, (41.65, -93.55), END], "Oak Street", kmh=100))
        routes = FakeRoutes([self.route, other_way])
        found = find_open_routes(routes, [START, END], "drive", [], [make_speed(41.65, 10)])
        self.assertEqual([checked.route for checked in found.routes], [other_way, self.route])

    def test_without_a_jam_the_order_is_valhallas(self):
        long_way = make_route(make_step([START, (41.65, -93.55), END], "Oak Street", kmh=100))
        routes = FakeRoutes([long_way, self.route])
        found = find_open_routes(routes, [START, END], "cycle", [], [])
        self.assertEqual([checked.route for checked in found.routes], [long_way, self.route])


class SpeedNewsTest(unittest.TestCase):
    def test_old_speeds_are_no_speeds(self):
        now = NOW
        speed = make_speed(41.65, 50)
        content = json.dumps({"fetched_at": NOW, "events": [], "speeds": [speed_json(speed)]}).encode()
        news = RoadNews(TRAFFIC_URL, lambda _request, timeout: io.BytesIO(content), lambda: now)
        self.assertEqual(news.speeds(), [speed])
        now += 16 * 60
        self.assertEqual(news.speeds(), [])
        self.assertEqual(news.events(), [])

    def test_an_older_fetcher_sends_no_speeds(self):
        content = json.dumps({"fetched_at": NOW, "events": []}).encode()
        news = RoadNews(TRAFFIC_URL, lambda _request, timeout: io.BytesIO(content), lambda: NOW)
        self.assertEqual((news.events(), news.speeds()), ([], []))


if __name__ == "__main__":
    unittest.main()
