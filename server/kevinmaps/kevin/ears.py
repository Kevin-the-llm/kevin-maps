"""Turns a spoken sentence into words, with the speech program at home.

Kevin's server already hears for the Kevin app, at /api/voice/stt. It keeps no
sound and no words, and neither does this service.
"""

import http.client
import json
import urllib.error
import urllib.request

from kevinmaps.api.auth import check_service_url
from kevinmaps.kevin import KevinBusy
from kevinmaps.logjson import log

REQUEST_TIMEOUT_SECONDS = 25
MAX_ANSWER_BYTES = 64 * 1024


class HomeEars:
    """Asks Kevin's server at one address."""

    def __init__(self, voice_url, open_url):
        check_service_url(voice_url, "KEVINMAPS_VOICE_URL")
        self._hear_url = voice_url.rstrip("/") + "/api/voice/stt"
        self._open_url = open_url

    def hear(self, sound, token):
        """Returns the words in a .wav file, or "" when there are none.

        Kevin's server wants the login of the person who speaks. Raises
        KevinBusy."""
        request = urllib.request.Request(self._hear_url, data=sound, headers={
            "Authorization": "Bearer " + token, "Content-Type": "audio/wav"})
        try:
            with self._open_url(request, timeout=REQUEST_TIMEOUT_SECONDS) as response:
                answer = json.loads(response.read(MAX_ANSWER_BYTES))
        except urllib.error.HTTPError as error:
            error.close()
            log("hearing_failed", status=error.code)
            raise KevinBusy("the speech program refused") from None
        except (OSError, http.client.HTTPException, ValueError) as error:
            log("hearing_failed", error=type(error).__name__)
            raise KevinBusy("the speech program can't be reached") from None
        words = answer.get("text") if isinstance(answer, dict) else None
        if not isinstance(words, str):
            log("hearing_failed", error="no text in the answer")
            raise KevinBusy("the speech program sent no text")
        return words.strip()
