"""Reading the road news of the states around Iowa."""

import contextlib
import datetime
import io
import json
import unittest
import urllib.parse

from kevinmaps.traffic.events import CLOSED, NOT_ADVISED, ROADWORK, WINTER
from kevinmaps.traffic.neighbors import MINNESOTA_URL, NEBRASKA_URL, WINTER_URL, fetch_neighbor_events

TODAY = datetime.date(2026, 12, 30)
PLACE = {"type": "Point", "coordinates": [-95.0, 45.0]}


def state_event(**fields):
    """Makes an event as Minnesota and Nebraska write it."""
    usual = {"ID": "CARSx-1", "Route": "US 75", "phrase": "Closed", "cause": "due to closed. ",
             "STYLE": "closure", "UpdateDate": "12/29/2026"}
    return {"geometry": PLACE, "properties": usual | fields}


def winter_road(condition, headline="Slush On Roadway"):
    """Makes a part of a road as the winter map writes it."""
    line = {"type": "LineString", "coordinates": [[-95.0, 45.0], [-95.0, 45.001]]}
    return {"geometry": line, "properties": {
        "OBJECTID": condition, "SOURCE": "Wisconsin DOT", "ROUTE_NAME": "I 94 ",
        "ROAD_CONDITION": condition, "HEADLINE": headline}}


class FakeFeeds:
    """Answers with the features for each address."""

    def __init__(self, minnesota=(), nebraska=(), winter=()):
        self.features = {MINNESOTA_URL: minnesota, NEBRASKA_URL: nebraska, WINTER_URL: winter}
        self.questions = {}

    def __call__(self, request, timeout):
        url, _mark, question = request.full_url.partition("?")
        self.questions[url] = urllib.parse.parse_qs(question)
        return io.BytesIO(json.dumps({"features": list(self.features[url])}).encode())


class NeighborEventsTest(unittest.TestCase):
    def fetch(self, feeds):
        """Fetches the events on one day, and keeps the log."""
        self.output = io.StringIO()
        with contextlib.redirect_stdout(self.output):
            return fetch_neighbor_events(feeds, TODAY)

    def test_a_closed_road_in_minnesota(self):
        [event] = self.fetch(FakeFeeds(minnesota=[state_event()]))
        self.assertEqual((event.id, event.kind, event.road), ("MN-CARSx-1", CLOSED, "US 75"))
        self.assertEqual(event.summary, "Closed")

    def test_nebraska_may_mean_only_a_ramp(self):
        events = self.fetch(FakeFeeds([state_event()], [state_event()]))
        self.assertEqual([event.kind for event in events], [CLOSED, ROADWORK])
        self.assertEqual(events[1].summary, "Road or ramp closed")
        self.assertNotEqual(events[0].id, events[1].id)

    def test_limits_for_trucks_are_left_out(self):
        limits = [state_event(phrase=phrase) for phrase in
                  ("Gross Weight Limit", "Restrictions", "Permitted Oversize Loads Prohibited", None)]
        self.assertEqual(self.fetch(FakeFeeds(minnesota=limits)), [])

    def test_a_silent_state_has_no_news(self):
        old = state_event(UpdateDate="12/01/2026")
        self.assertEqual(self.fetch(FakeFeeds(minnesota=[old])), [])
        self.assertIn("SilentFeed", self.output.getvalue())
        events = self.fetch(FakeFeeds(minnesota=[old, state_event(ID="CARSx-2")]))
        self.assertEqual(len(events), 2)

    def test_reads_snow_and_ice(self):
        feeds = FakeFeeds(winter=[winter_road(2), winter_road(4), winter_road(5), winter_road(3, None)])
        events = self.fetch(feeds)
        self.assertEqual([event.kind for event in events], [WINTER, NOT_ADVISED, CLOSED, WINTER])
        self.assertEqual((events[0].road, events[0].summary), ("I 94", "Slush On Roadway"))
        self.assertEqual(events[3].summary, "Snow or ice")
        [where] = feeds.questions[WINTER_URL]["where"]
        self.assertIn("ACTIVE-CURRENT", where)
        self.assertNotIn("Missouri", where)

    def test_trouble_with_one_state_leaves_the_others(self):
        broken = {"geometry": PLACE, "properties": {}}
        events = self.fetch(FakeFeeds([broken], [state_event()], [winter_road(2)]))
        self.assertEqual([event.kind for event in events], [ROADWORK, WINTER])


if __name__ == "__main__":
    unittest.main()
