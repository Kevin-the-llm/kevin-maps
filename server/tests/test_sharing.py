"""Shared trips: who sees them, and how long."""

import unittest

from kevinmaps.sharing import FORGOTTEN_AFTER_SECONDS, SharedTrips, TripReport

HOME = TripReport(41.59, -93.61, "Home", 41.6, -93.7, 720, 8.2)
LATER = TripReport(41.6, -93.65, "Home", 41.6, -93.7, 300, 3.1)


class SharedTripsTest(unittest.TestCase):
    def setUp(self):
        self.now = 1000
        self.trips = SharedTrips(clock=lambda: self.now)

    def reports_seen_by(self, viewer_id):
        """Lists the reports that this person sees."""
        return [trip.report for trip in self.trips.seen_by(viewer_id)]

    def test_only_the_chosen_people_see_the_newest_report(self):
        self.trips.share("sam", ["alex"], HOME)
        self.trips.share("sam", ["alex"], LATER)
        self.assertEqual(self.reports_seen_by("alex"), [LATER])
        self.assertEqual(self.reports_seen_by("robin"), [])

    def test_a_new_choice_takes_the_trip_away_from_the_others(self):
        self.trips.share("sam", ["alex"], HOME)
        self.trips.share("sam", ["robin"], HOME)
        self.assertEqual(self.reports_seen_by("alex"), [])

    def test_a_silent_phone_is_shown_with_its_age_and_then_forgotten(self):
        self.trips.share("sam", ["alex"], HOME)
        self.now += FORGOTTEN_AFTER_SECONDS
        self.assertEqual(self.trips.seen_by("alex")[0].seconds_ago, FORGOTTEN_AFTER_SECONDS)
        self.now += 1
        self.assertEqual(self.trips.seen_by("alex"), [])

    def test_a_stopped_trip_is_gone(self):
        self.trips.share("sam", ["alex"], HOME)
        self.trips.stop("sam")
        self.trips.stop("sam")
        self.assertEqual(self.reports_seen_by("alex"), [])


if __name__ == "__main__":
    unittest.main()
