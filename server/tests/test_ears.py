"""Hearing a sentence through Kevin's server."""

import contextlib
import io
import unittest
import urllib.error

from kevinmaps.kevin import KevinBusy
from kevinmaps.kevin.ears import HomeEars

VOICE_URL = "http://kevin-errand-runner.kevin.svc.cluster.local:9501"


class HomeEarsTest(unittest.TestCase):
    def hear(self, answer):
        """Hears one recording. The server's answer is bytes or an error."""
        self.requests = []

        def open_url(request, timeout):
            self.requests.append(request)
            if isinstance(answer, Exception):
                raise answer
            return io.BytesIO(answer)

        with contextlib.redirect_stdout(io.StringIO()) as log:
            try:
                return HomeEars(VOICE_URL, open_url).hear(b"RIFF", "their-login")
            finally:
                self.log = log.getvalue()

    def test_sends_the_sound_with_the_persons_login(self):
        self.assertEqual(self.hear(b'{"text": " Take me home. ", "speaker": "x"}'), "Take me home.")
        request = self.requests[0]
        self.assertEqual(request.full_url, VOICE_URL + "/api/voice/stt")
        self.assertEqual(request.data, b"RIFF")
        self.assertEqual(request.get_header("Authorization"), "Bearer their-login")

    def test_any_trouble_means_that_kevin_is_busy(self):
        refusal = urllib.error.HTTPError(VOICE_URL, 502, "", {}, io.BytesIO())
        for answer in (refusal, TimeoutError(), b"<html>", b"[]", b'{"text": null}'):
            with self.subTest(answer=answer), self.assertRaises(KevinBusy):
                self.hear(answer)
            self.assertIn("hearing_failed", self.log)
            self.assertNotIn("their-login", self.log)

    def test_only_an_address_inside_the_home_will_do(self):
        with self.assertRaises(ValueError):
            HomeEars("http://speech.example.com", None)


if __name__ == "__main__":
    unittest.main()
