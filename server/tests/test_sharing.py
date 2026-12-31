"""Shared reports: who sees them, and how long."""

import unittest

from kevinmaps.sharing import SharedReports, TripReport

HOME = TripReport(41.59, -93.61, "Home", 41.6, -93.7, 720, 8.2)
LATER = TripReport(41.6, -93.65, "Home", 41.6, -93.7, 300, 3.1)


class SharedReportsTest(unittest.TestCase):
    def setUp(self):
        self.now = 1000
        self.reports = SharedReports(clock=lambda: self.now)

    def reports_seen_by(self, viewer_id):
        """Lists the reports that this person sees."""
        return [shared.report for shared in self.reports.seen_by(viewer_id)]

    def test_only_the_chosen_people_see_the_newest_report(self):
        self.reports.share("sam", ["alex"], HOME, 60)
        self.reports.share("sam", ["alex"], LATER, 60)
        self.assertEqual(self.reports_seen_by("alex"), [LATER])
        self.assertEqual(self.reports_seen_by("robin"), [])

    def test_a_new_choice_takes_the_trip_away_from_the_others(self):
        self.reports.share("sam", ["alex"], HOME, 60)
        self.reports.share("sam", ["robin"], HOME, 60)
        self.assertEqual(self.reports_seen_by("alex"), [])

    def test_a_silent_phone_is_shown_with_its_age_and_then_forgotten(self):
        self.reports.share("sam", ["alex"], HOME, 60)
        self.now += 59
        self.assertEqual(self.reports.seen_by("alex")[0].seconds_ago, 59)
        self.now += 1
        self.assertEqual(self.reports.seen_by("alex"), [])

    def test_a_stopped_trip_is_gone(self):
        self.reports.share("sam", ["alex"], HOME, 60)
        self.reports.stop("sam")
        self.reports.stop("sam")
        self.assertEqual(self.reports_seen_by("alex"), [])


if __name__ == "__main__":
    unittest.main()
