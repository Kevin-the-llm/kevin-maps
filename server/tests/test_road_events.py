"""Reading Iowa's road events, and finding them on a route."""

import contextlib
import http.client
import io
import json
import unittest

from kevinmaps.polyline import decode_polyline
from kevinmaps.routes import NoRoute, route_question
from kevinmaps.search.along import km_between
from kevinmaps.traffic.client import RoadNews
from kevinmaps.traffic.events import CLOSED, CRASH, LANE_CLOSED, NOT_ADVISED, ROADWORK, WINTER, RoadEvent, event_json
from kevinmaps.traffic.iowa import LINES_URL, WINTER_URL, FeedDown, fetch_events, kind_of
from kevinmaps.traffic.on_route import events_on, road_words, route_spots
from kevinmaps.traffic.open_routes import find_open_routes

HOME = (41.6, -93.6)
WORK = (41.62, -93.6)
HOUR = 60 * 60


def encode_number(number):
    """Packs one number of a line."""
    value = ~(number << 1) if number < 0 else number << 1
    letters = ""
    while value >= 0x20:
        letters += chr((0x20 | (value & 0x1F)) + 63)
        value >>= 5
    return letters + chr(value + 63)


def encode_line(points):
    """Packs a line as Valhalla does."""
    text = ""
    last_latitude = last_longitude = 0
    for latitude, longitude in points:
        whole_latitude, whole_longitude = round(latitude * 1e6), round(longitude * 1e6)
        text += encode_number(whole_latitude - last_latitude) + encode_number(whole_longitude - last_longitude)
        last_latitude, last_longitude = whole_latitude, whole_longitude
    return text


def make_step(points, name="", ref="", kmh=None):
    """Makes a step on one road, and with a speed also how long it takes."""
    step = {"name": name, "ref": ref, "geometry": encode_line(points)}
    if kmh:
        meters = sum(km_between(*start, *end) for start, end in zip(points, points[1:])) * 1000
        step |= {"distance": meters, "duration": meters / kmh * 3.6}
    return step


def make_route(*steps):
    """Makes a route with one leg."""
    duration = sum(step.get("duration", 0) for step in steps)
    return {"duration": duration, "legs": [{"steps": list(steps)}]}


def make_event(road, position, direction="", kind=CLOSED):
    """Makes an event at one point."""
    return RoadEvent(f"IA-{road}{direction}", kind, road, direction, "Closed", (position,))


def feed_feature(geometry, **fields):
    """Makes a feature as the feed writes it."""
    usual = {"ID": "IADOT-1NB", "Route": "I-35 NB", "phrase": "Closed", "cause": "due to flooding. ",
             "STYLE": "closure", "linktxt": None}
    return {"geometry": geometry, "properties": usual | fields}


class FakeFeed:
    """Answers with the features for each address."""

    def __init__(self, points, lines=(), winter=()):
        self.points = list(points)
        self.lines = list(lines)
        self.winter = list(winter)
        self.agents = set()

    def __call__(self, request, timeout):
        self.agents.add(request.get_header("User-agent"))
        features = self.points
        if request.full_url.startswith(LINES_URL):
            features = self.lines
        if request.full_url.startswith(WINTER_URL):
            features = self.winter
        return io.BytesIO(json.dumps({"features": features}).encode())


class IowaFeedTest(unittest.TestCase):
    def test_reads_an_event_with_its_line(self):
        point = feed_feature({"type": "Point", "coordinates": [-93.6, 41.6]})
        line = feed_feature({"type": "LineString", "coordinates": [[-93.6, 41.6], [-93.6, 41.603]]},
                            linktxt="https://new.511ia.org/event/IADOT-1NB")
        feed = FakeFeed([point, point], [line])
        with contextlib.redirect_stdout(io.StringIO()):
            events = fetch_events(feed)
        self.assertEqual(events, [RoadEvent(
            "IADOT-1NB", CLOSED, "I-35", "NB", "Closed due to flooding",
            ((41.6, -93.6), (41.6, -93.6), (41.6015, -93.6), (41.603, -93.6)))])
        self.assertEqual(feed.agents, {"kevin-maps"})

    def test_reads_snow_and_ice(self):
        road = {"type": "LineString", "coordinates": [[-93.6, 41.6], [-93.6, 41.601]]}
        features = []
        for number, condition in enumerate(["Partially Covered", "Travel Not Advised", "Impassable", "Wet"]):
            features.append({"geometry": road, "properties": {
                "SEGMENT_ID": number, "ROUTE_NAME": "I-35", "ROAD_CONDITION": condition,
                "HL_PAVEMENT_CONDITION": None}})
        with contextlib.redirect_stdout(io.StringIO()):
            events = fetch_events(FakeFeed([], winter=features))
        self.assertEqual([event.kind for event in events], [WINTER, NOT_ADVISED, CLOSED])
        self.assertEqual(events[0].summary, "Partially Covered")
        self.assertEqual(events[0].positions, ((41.6, -93.6), (41.601, -93.6)))

    def test_trouble_with_the_snow_leaves_the_closures(self):
        point = feed_feature({"type": "Point", "coordinates": [-93.6, 41.6]})
        renamed_fields = {"geometry": None, "properties": {}}
        with contextlib.redirect_stdout(io.StringIO()) as output:
            events = fetch_events(FakeFeed([point], winter=[renamed_fields]))
        self.assertEqual([event.kind for event in events], [CLOSED])
        self.assertIn("winter_failed", output.getvalue())

    def test_an_empty_line_does_not_stop_the_news(self):
        point = feed_feature({"type": "Point", "coordinates": [-93.6, 41.6]})
        lines = []
        for geometry in ({"type": "LineString", "coordinates": []}, {"type": "MultiLineString", "coordinates": [[]]}):
            lines.append(feed_feature(geometry, linktxt="https://new.511ia.org/event/IADOT-1NB"))
        with contextlib.redirect_stdout(io.StringIO()):
            events = fetch_events(FakeFeed([point], lines))
        self.assertEqual(events[0].positions, ((41.6, -93.6),))

    def test_leaves_out_what_no_trip_needs(self):
        place = {"type": "Point", "coordinates": [-93.6, 41.6]}
        feed = FakeFeed([
            feed_feature(place, STYLE="future_event"),
            feed_feature(place, phrase="Right Shoulder Closed"),
            feed_feature(place, Route=None),
            feed_feature(None)])
        with contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(fetch_events(feed), [])

    def test_only_a_whole_closure_is_one(self):
        self.assertEqual(kind_of("Blocked", "due to crash."), CLOSED)
        self.assertEqual(kind_of("Left Lane Closed", ""), LANE_CLOSED)
        self.assertEqual(kind_of("Road Construction", ""), ROADWORK)
        self.assertEqual(kind_of("Crash", ""), CRASH)
        self.assertIsNone(kind_of("Exit Ramp Closed", ""))

    def test_nonsense_is_no_news(self):
        with contextlib.redirect_stdout(io.StringIO()):
            with self.assertRaises(FeedDown):
                fetch_events(lambda _request, timeout: io.BytesIO(b'{"error": {"code": 400}}'))

    def test_a_download_that_breaks_off_is_no_news(self):
        def break_off(_request, timeout):
            raise http.client.IncompleteRead(b"")

        news = RoadNews("http://kevin-maps-traffic.kevin.svc.cluster.local:8090", break_off)
        with contextlib.redirect_stdout(io.StringIO()):
            with self.assertRaises(FeedDown):
                fetch_events(break_off)
            self.assertIsNone(news.events())


class EventsOnRouteTest(unittest.TestCase):
    def names_on(self, route, *events):
        """Lists the roads of the events that are on the route."""
        return [found.event.road for found in events_on(route_spots(route), events)]

    def test_reads_a_packed_line(self):
        points = [(41.6, -93.6), (41.62, -93.605), (41.6, -93.6)]
        self.assertEqual(decode_polyline(encode_line(points)), points)

    def test_the_same_road_has_many_names(self):
        self.assertEqual(road_words("I-80 EB"), road_words("I 80 East"))
        self.assertEqual(road_words("SW 2nd St"), road_words("Southwest 2nd Street"))
        self.assertNotEqual(road_words("US 63"), road_words("IA 63"))

    def test_a_closed_road_that_the_route_only_crosses(self):
        route = make_route(make_step([HOME, WORK], "West 1st Street", "IA 57"))
        crossing = (41.61, -93.6)
        self.assertEqual(self.names_on(route, make_event("Union Rd", crossing)), [])
        self.assertEqual(self.names_on(route, make_event("IA 57", crossing)), ["IA 57"])

    def test_only_the_side_that_the_trip_is_on(self):
        route = make_route(make_step([HOME, WORK], "", "I 35"))
        place = (41.61, -93.6001)
        self.assertEqual(self.names_on(route, make_event("I-35", place, "SB")), [])
        self.assertEqual(self.names_on(route, make_event("I-35", place, "NB")), ["I-35"])

    def test_the_order_is_the_trips(self):
        route = make_route(make_step([HOME, WORK], "Elm Street", "US 63"))
        later = make_event("Elm St", (41.615, -93.6))
        sooner = make_event("US 63", (41.605, -93.6))
        far_away = make_event("US 63", (41.605, -93.61))
        self.assertEqual(self.names_on(route, later, sooner, far_away), ["US 63", "Elm St"])


class FakeRoutes:
    """Gives these answers in turn, and keeps what it had to avoid."""

    def __init__(self, *answers):
        self.answers = list(answers)
        self.avoided = []

    def find(self, _stops, _mode, avoid=(), unwanted_roads=()):
        self.avoided.append(list(avoid))
        answer = self.answers.pop(0)
        if isinstance(answer, Exception):
            raise answer
        return answer


class OpenRoutesTest(unittest.TestCase):
    closed_way = make_route(make_step([HOME, WORK], "Elm Street"))
    open_way = make_route(make_step([HOME, (41.61, -93.62), WORK], "Oak Street"))
    other_open_way = make_route(make_step([HOME, (41.61, -93.58), WORK], "Pine Street"))
    closure = make_event("Elm St", (41.61, -93.6))

    def find(self, routes, *events):
        """Finds the routes from home to work."""
        return find_open_routes(routes, [HOME, WORK], "drive", list(events), [])

    def test_goes_around_a_closure(self):
        routes = FakeRoutes([self.closed_way], [self.open_way])
        found = self.find(routes, self.closure)
        self.assertEqual([checked.route for checked in found.routes], [self.open_way])
        self.assertEqual([closure.event for closure in found.avoided], [self.closure])
        self.assertAlmostEqual(found.avoided[0].first_spot.latitude, 41.61, places=3)
        self.assertEqual(routes.avoided[0], [])
        # A little before and after the point, and not at the crossing itself.
        for latitude, longitude in routes.avoided[1]:
            self.assertAlmostEqual(abs(latitude - 41.61), 0.0002, delta=0.0001)
            self.assertAlmostEqual(longitude, -93.6)

    def test_drops_another_way_that_is_closed(self):
        routes = FakeRoutes([self.open_way, self.closed_way])
        found = self.find(routes, self.closure)
        self.assertEqual([checked.route for checked in found.routes], [self.open_way])
        self.assertEqual(found.avoided, [])

    def test_keeps_an_open_way_when_later_answers_are_worse(self):
        routes = FakeRoutes([self.closed_way, self.open_way], *[[self.closed_way]] * 3)
        found = self.find(routes, self.closure)
        self.assertEqual([checked.route for checked in found.routes], [self.open_way])
        self.assertEqual([closure.event for closure in found.avoided], [self.closure])

    def test_says_so_when_there_is_no_way_around(self):
        found = self.find(FakeRoutes([self.closed_way], NoRoute()), self.closure)
        self.assertEqual(found.routes[0].closures()[0].event, self.closure)
        self.assertEqual(found.avoided, [])

    def test_stops_asking_after_a_few_times(self):
        found = self.find(FakeRoutes(*[[self.closed_way]] * 4), self.closure)
        self.assertEqual(len(found.routes[0].closures()), 1)

    def test_valhalla_takes_only_so_many_points(self):
        points = [(41 + number / 1000, -93.6) for number in range(120)]
        question = route_question([HOME, WORK], "drive", points)
        self.assertEqual(len(question["exclude_locations"]), 50)
        self.assertEqual(question["exclude_locations"][-1]["lat"], 41.119)

    def test_a_long_closure_leaves_room_for_the_next(self):
        positions = tuple((41.6 + number / 10000, -93.6) for number in range(150))
        long_closure = RoadEvent("IA-long", CLOSED, "Elm St", "", "Closed", positions)
        next_closure = make_event("Oak St", (41.605, -93.61))
        routes = FakeRoutes([self.closed_way], [self.open_way], [self.other_open_way])
        found = self.find(routes, long_closure, next_closure)
        self.assertEqual([checked.route for checked in found.routes], [self.other_open_way])
        self.assertLessEqual(len(routes.avoided[1]), 8)
        self.assertGreater(len(routes.avoided[2]), len(routes.avoided[1]))
        self.assertLessEqual(len(routes.avoided[2]), 50)


class RoadNewsTest(unittest.TestCase):
    def setUp(self):
        self.now = 1000
        self.event = make_event("US 63", HOME)
        self.answer = {"fetched_at": 1000, "events": [event_json(self.event)]}
        self.questions = 0
        self.news = RoadNews("http://kevin-maps-traffic.kevin.svc.cluster.local:8090", self.open_url, lambda: self.now)

    def open_url(self, _request, timeout):
        """Answers for the fetcher."""
        self.questions += 1
        if self.answer is None:
            raise TimeoutError()
        return io.BytesIO(json.dumps(self.answer).encode())

    def test_asks_once_a_minute(self):
        self.assertEqual(self.news.events(), [self.event])
        self.news.events()
        self.assertEqual(self.questions, 1)
        self.now += 61
        self.news.events()
        self.assertEqual(self.questions, 2)

    def test_old_news_is_no_news(self):
        self.news.events()
        self.answer = None
        with contextlib.redirect_stdout(io.StringIO()):
            self.now += HOUR - 1
            self.assertEqual(self.news.events(), [self.event])
            self.now += 62
            self.assertIsNone(self.news.events())

    def test_nothing_fetched_yet(self):
        self.answer = {"fetched_at": None, "events": []}
        self.assertIsNone(self.news.events())


if __name__ == "__main__":
    unittest.main()
