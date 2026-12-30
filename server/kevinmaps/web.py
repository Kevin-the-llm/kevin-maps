"""Asks the web about a business, through Kevin's server at home.

This service has no way to the internet. Kevin's server searches for it at
/api/business-hours, and only a business's name and town go out.
"""

import dataclasses
import http.client
import json
import urllib.error
import urllib.request

from kevinmaps.api.auth import check_service_url
from kevinmaps.kevin import KevinBusy
from kevinmaps.logjson import log

REQUEST_TIMEOUT_SECONDS = 20
MAX_ANSWER_BYTES = 256 * 1024


@dataclasses.dataclass
class WebResult:
    """What a stranger's page says. Nobody checked it."""

    title: str
    text: str
    url: str


def read_results(items):
    """Makes the results. Leaves out those that lack words, which say nothing."""
    results = []
    for item in items:
        result = WebResult(item["title"], item["text"], item["url"])
        if all(isinstance(value, str) for value in (result.title, result.text, result.url)):
            results.append(result)
    return results


class HomeWeb:
    """Asks Kevin's server at one address."""

    def __init__(self, web_url, open_url):
        check_service_url(web_url, "KEVINMAPS_WEB_URL")
        self._hours_url = web_url.rstrip("/") + "/api/business-hours"
        self._open_url = open_url

    def find_hours(self, name, town, token):
        """Returns what the web says about a business's hours. Raises KevinBusy."""
        question = json.dumps({"name": name, "town": town}).encode()
        request = urllib.request.Request(self._hours_url, data=question, headers={
            "Authorization": "Bearer " + token, "Content-Type": "application/json"})
        try:
            with self._open_url(request, timeout=REQUEST_TIMEOUT_SECONDS) as response:
                items = json.loads(response.read(MAX_ANSWER_BYTES))["results"]
            return read_results(items)
        except urllib.error.HTTPError as error:
            error.close()
            log("web_failed", status=error.code)
        # The last two are an answer of another shape.
        except (OSError, http.client.HTTPException, ValueError, KeyError, TypeError) as error:
            log("web_failed", error=type(error).__name__)
        raise KevinBusy("the web search did not answer")
