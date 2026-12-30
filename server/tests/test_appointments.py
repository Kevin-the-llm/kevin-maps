"""Events with a place, from Kevin Calendar."""

import contextlib
import io
import json
import unittest
import urllib.error

from kevinmaps.appointments import CalendarEvent, HomeCalendar

CALENDAR_URL = "http://kevin-calendar.kevin.svc.cluster.local:8080"


def make_event(title, location, status="confirmed"):
    """Makes an event as Kevin Calendar sends it."""
    return {"title": title, "location": location, "status": status, "start": "2026-12-31"}


class HomeCalendarTest(unittest.TestCase):
    def find(self, answer):
        """Looks for the dentist. The calendar's answer is bytes or an error."""
        self.requests = []

        def open_url(request, timeout):
            self.requests.append(request)
            if isinstance(answer, Exception):
                raise answer
            return io.BytesIO(answer)

        with contextlib.redirect_stdout(io.StringIO()) as log:
            events = HomeCalendar(CALENDAR_URL, open_url).find_coming("dentist & co", "their-login")
        self.log = log.getvalue()
        return events

    def test_finds_the_coming_events_with_a_place(self):
        answer = {"earlier": [make_event("Old", "Ames")], "upcoming": [
            make_event("Dentist", " 1 Main St "),
            make_event("No place", ""),
            make_event("Video call", "https://meet.example.com/1"),
            make_event("Not happening", "Ames", status="cancelled")]}
        events = self.find(json.dumps(answer).encode())
        self.assertEqual(events, [CalendarEvent("Dentist", "1 Main St", "2026-12-31")])
        [request] = self.requests
        self.assertEqual(request.full_url, CALENDAR_URL + "/v1/search?q=dentist+%26+co")
        self.assertEqual(request.get_header("Authorization"), "Bearer their-login")

    def test_any_trouble_means_no_events(self):
        refusal = urllib.error.HTTPError(CALENDAR_URL, 502, "", {}, io.BytesIO())
        for answer in (refusal, TimeoutError(), b"<html>", b"[]", b"{}", b'{"upcoming": [{"location": null}]}'):
            with self.subTest(answer=answer):
                self.assertEqual(self.find(answer), [])
                self.assertIn("calendar_failed", self.log)
                self.assertNotIn("dentist", self.log)
                self.assertNotIn("their-login", self.log)


if __name__ == "__main__":
    unittest.main()
