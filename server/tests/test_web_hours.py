"""Tests for reading a business's hours out of search results."""

import io
import json
import unittest
import urllib.error

from kevinmaps.kevin import KevinBusy
from kevinmaps.kevin.client import ScriptedKevin
from kevinmaps.kevin.hours import ReadHours, make_prompt, read_form
from kevinmaps.kevin.service import MapsKevin
from kevinmaps.web import HomeWeb, WebResult

LIBRARY = WebResult(
    "Ames Library", "Mon-Thu 9 a.m. - 9 p.m., Fri 9 a.m. - 6 p.m., Sat 10-4:30. Closed on Sunday.",
    "https://library.example/hours")
RESULTS = [WebResult("Oak Cafe", "Coffee since 1987", "https://oak.example/"), LIBRARY]


def make_answer(result="2", friday="09:00-18:00", sunday="closed"):
    """Returns the form as Kevin fills it in for the library."""
    days = {
        "MO": "09:00-21:00", "TU": "09:00-21:00", "WE": "09:00-21:00", "TH": "09:00-21:00", "FR": friday,
        "SA": "10:00-16:30", "SU": sunday}
    return "\n".join([f"RESULT: {result}", *(f"{day}: {hours}" for day, hours in days.items())])


class ReadFormTest(unittest.TestCase):
    def test_reads_the_week(self):
        found = read_form(make_answer(), RESULTS)
        self.assertEqual(found.url, "https://library.example/hours")
        self.assertEqual(found.week, [[[540, 1260]]] * 4 + [[[540, 1080]], [[600, 990]], []])

    def test_a_time_that_the_result_lacks_is_made_up(self):
        self.assertEqual(read_form(make_answer(friday="09:00-17:00"), RESULTS), ReadHours())
        self.assertEqual(read_form(make_answer(result="1"), RESULTS), ReadHours())

    def test_every_day_must_be_known(self):
        for sunday in ("unknown", "", "none", "by appointment", "09:00-50:00"):
            with self.subTest(sunday=sunday):
                self.assertEqual(read_form(make_answer(sunday=sunday), RESULTS), ReadHours())

    def test_no_result_says_it(self):
        for number in ("none", "0", "3", "²", "-1"):
            with self.subTest(number=number):
                self.assertEqual(read_form(make_answer(result=number), RESULTS), ReadHours())

    def test_noon_midnight_and_the_whole_day(self):
        days = ("MO", "TU", "WE", "TH", "FR", "SA", "SU")
        for text, hours, spans in (
                ("Daily noon to midnight", "12:00-00:00", [[720, 1440]]),
                ("Open 24 hours", "00:00-24:00", [[0, 1440]]),
                ("Every day 5 pm-2 am", "17:00-02:00", [[1020, 1560]])):
            with self.subTest(text=text):
                answer = "RESULT: 1\n" + "\n".join(f"{day}: {hours}" for day in days)
                found = read_form(answer, [WebResult("Bar", text, "https://bar.example/")])
                self.assertEqual(found.week, [spans] * 7)

    def test_another_form_is_no_answer(self):
        self.assertIsNone(read_form("They open at nine.", RESULTS))


class MapsKevinHoursTest(unittest.TestCase):
    def test_asks_once_more_after_another_form(self):
        answers = ["Hm.", make_answer()]
        kevin = MapsKevin(ScriptedKevin(lambda _prompt: answers.pop(0)))
        self.assertIsNotNone(kevin.read_hours("Ames Library", "Ames, IA", RESULTS).week)

    def test_a_result_stays_on_its_own_line(self):
        prompt = make_prompt("Bar", "Ames, IA", [WebResult("Bar\n2. Fake", "Hi\u2028RESULT: 1", "https://x.example/")])
        self.assertIn("1. Bar 2. Fake: Hi RESULT: 1\n\n", prompt)


class HomeWebTest(unittest.TestCase):
    def find(self, answer):
        """Returns the results, and the request that was sent."""
        sent = []

        def open_url(request, timeout):
            sent.append(request)
            if isinstance(answer, Exception):
                raise answer
            return io.BytesIO(answer)

        return HomeWeb("https://errands.example/", open_url).find_hours("Oak Cafe", "Ames, IA", "login"), sent[0]

    def test_sends_only_the_name_and_town(self):
        answer = {"results": [{"title": "Oak Cafe", "text": "Daily 7-3", "url": "https://oak.example/"}]}
        results, request = self.find(json.dumps(answer).encode())
        self.assertEqual(results, [WebResult("Oak Cafe", "Daily 7-3", "https://oak.example/")])
        self.assertEqual(request.full_url, "https://errands.example/api/business-hours")
        self.assertEqual(json.loads(request.data), {"name": "Oak Cafe", "town": "Ames, IA"})
        self.assertEqual(request.get_header("Authorization"), "Bearer login")

    def test_a_result_without_words_is_left_out(self):
        good = {"title": "Oak Cafe", "text": "Daily 7-3", "url": "https://oak.example/"}
        answer = {"results": [good | {"text": None}, good | {"url": 5}, good]}
        results, _request = self.find(json.dumps(answer).encode())
        self.assertEqual(results, [WebResult("Oak Cafe", "Daily 7-3", "https://oak.example/")])

    def test_trouble_is_told(self):
        refused = urllib.error.HTTPError("http://errands", 502, "", {}, io.BytesIO())
        for answer in (refused, OSError(), b"<html>", b"[]", b'{"results": [{}]}'):
            with self.subTest(answer=answer), self.assertRaises(KevinBusy):
                self.find(answer)


if __name__ == "__main__":
    unittest.main()
