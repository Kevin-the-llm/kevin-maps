"""The HTTP server of the API.

Searches, places and coordinates never reach a log line. Those hold the
call's template, like "/v1/map/tiles/{zoom}/{x}/{y}", and a hidden id only.
"""

import dataclasses
import json
import threading
import time
import traceback
import urllib.parse
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

from kevinmaps.api.auth import LibreChatAuth, LoginCheckDown
from kevinmaps.api.calls import ROUTES, FileAnswer
from kevinmaps.api.errors import ApiError, bad_request, login_check_down, not_found, sign_in_again
from kevinmaps.api.routing import find_route
from kevinmaps.appointments import HomeCalendar
from kevinmaps.kevin.ears import HomeEars
from kevinmaps.kevin.service import MapsKevin
from kevinmaps.logjson import hide_id, log
from kevinmaps.routes import ValhallaRoutes
from kevinmaps.sharing import SharedReports
from kevinmaps.store.places import PlaceStore
from kevinmaps.traffic.client import RoadNews
from kevinmaps.web import HomeWeb

MAX_JSON_BYTES = 64 * 1024
MAX_CONNECTIONS = 200
SLOW_CLIENT_SECONDS = 60
CLIENT_LEFT = 499


@dataclasses.dataclass
class Services:
    """Everything a call can use. main.py makes it."""

    auth: LibreChatAuth
    search_file: str
    map_file: str
    # None until the home has a Valhalla.
    routes: ValhallaRoutes | None = None
    # None until the home has a key for it.
    places: PlaceStore | None = None
    # None until the home has a login for Kevin.
    kevin: MapsKevin | None = None
    # None until the home fetches road news.
    road_news: RoadNews | None = None
    # None until the home has a speech program.
    ears: HomeEars | None = None
    # None until the home has Kevin Calendar.
    calendar: HomeCalendar | None = None
    # None until the home has a web search.
    web: HomeWeb | None = None
    # The file is there only when the home downloads photos from above.
    satellite_file: str = ""
    # Proves a call of Kevin's own server. Empty refuses them all.
    service_secret: str = ""
    # Kept in memory only.
    shared_trips: SharedReports = dataclasses.field(default_factory=SharedReports)
    shared_places: SharedReports = dataclasses.field(default_factory=SharedReports)


class LimitedServer(ThreadingHTTPServer):
    """A thread per connection, but only so many, so a flood can't use up the
    memory."""

    daemon_threads = True
    request_queue_size = 64

    def __init__(self, address, handler_class):
        self._free_connections = threading.BoundedSemaphore(MAX_CONNECTIONS)
        super().__init__(address, handler_class)

    def process_request(self, request, client_address):
        if not self._free_connections.acquire(blocking=False):
            self.shutdown_request(request)
            return
        try:
            super().process_request(request, client_address)
        except Exception:
            self._free_connections.release()
            raise

    def process_request_thread(self, request, client_address):
        try:
            super().process_request_thread(request, client_address)
        finally:
            self._free_connections.release()


class ApiRequest(BaseHTTPRequestHandler):
    """One request to the API. The call functions get this object."""

    server_version = "kevinmaps"
    sys_version = ""
    timeout = SLOW_CLIENT_SECONDS

    def log_message(self, *_args):
        """Replaced by one JSON line per request, in _record()."""

    def do_GET(self):
        self._answer()

    def do_POST(self):
        self._answer()

    def _answer(self):
        """Answers the request, whatever goes wrong, and records it."""
        started_at = time.monotonic()
        self.person = None
        self.token = None
        self.status = 500
        path = urllib.parse.urlsplit(self.path).path
        route, self.path_values = find_route(ROUTES, self.command, path)
        try:
            self._call(route)
        except (BrokenPipeError, ConnectionResetError):
            self.status = CLIENT_LEFT
        self._record(route.template if route else "unmatched", time.monotonic() - started_at)

    def _call(self, route):
        """Runs the call and sends its answer or its error."""
        try:
            if route is None:
                raise not_found()
            if route.needs_login:
                self._sign_in()
            answer = route.answer(self)
        except ApiError as error:
            self.send_error_json(error)
        except (BrokenPipeError, ConnectionResetError):
            raise
        except Exception as error:  # Any bug must still get an answer.
            _log_crash(route.template, error)
            self.send_error_json(ApiError(500, "Something went wrong on the home server."))
        else:
            self._send_answer(answer)

    def _sign_in(self):
        """Finds out who is calling. Stops the call if it is nobody we know."""
        scheme, _space, token = self.headers.get("Authorization", "").partition(" ")
        if scheme != "Bearer":
            raise sign_in_again()
        try:
            self.token = token.strip()
            self.person = self.server.services.auth.person_for(self.token)
        except LoginCheckDown:
            raise login_check_down() from None
        if self.person is None:
            raise sign_in_again()

    def _send_answer(self, answer):
        """Sends what a call returned."""
        if isinstance(answer, FileAnswer):
            self.send_file(answer)
        else:
            status, body = answer
            self.send_json(status, body)

    def _record(self, template, seconds):
        """Writes the request's log line."""
        hidden_user_id = hide_id(self.person.id) if self.person else None
        log("http", method=self.command, route=template, code=self.status,
            ms=int(seconds * 1000), user=hidden_user_id)

    def read_json(self, most_bytes=MAX_JSON_BYTES):
        """Returns the request's JSON object."""
        if self.headers.get_content_type() != "application/json":
            raise bad_request("send Content-Type: application/json")
        try:
            body = json.loads(self._read_body(most_bytes))
        except (ValueError, RecursionError):
            raise bad_request("the body is not valid JSON") from None
        if not isinstance(body, dict):
            raise bad_request("the body must be a JSON object")
        return body

    def _read_body(self, most_bytes):
        """Returns the request's body, unless it is too large."""
        length_header = self.headers.get("Content-Length", "")
        if not length_header.isdecimal():
            raise ApiError(411, "send Content-Length")
        length = int(length_header)
        if length > most_bytes:
            raise ApiError(413, "too large")
        return self.rfile.read(length)

    def send_json(self, status, body, headers=None):
        """Sends a JSON answer."""
        all_headers = {"Content-Type": "application/json", "Cache-Control": "no-store", **(headers or {})}
        self._send(status, json.dumps(body).encode(), all_headers)

    def send_file(self, answer):
        """Sends a FileAnswer."""
        headers = {"Content-Type": answer.content_type, "Cache-Control": f"max-age={answer.keep_seconds}"}
        if answer.is_gzipped:
            headers["Content-Encoding"] = "gzip"
        self._send(answer.status, answer.content, headers)

    def _send(self, status, content, headers):
        """Sends an answer with the headers that every answer has."""
        self.status = status
        self.send_response(status)
        # A 204 has no content, and must not give a length.
        if status != 204:
            self.send_header("Content-Length", str(len(content)))
        self.send_header("X-Content-Type-Options", "nosniff")
        self.send_header("Referrer-Policy", "no-referrer")
        for name, value in headers.items():
            self.send_header(name, value)
        self.end_headers()
        self.wfile.write(content)

    def send_error_json(self, error):
        """Sends an ApiError as JSON."""
        body = {"error": error.message}
        if error.code:
            body["code"] = error.code
        self.send_json(error.status, body, error.headers)


def _log_crash(template, error):
    """Logs where an unexpected error came from. Its message may hold a
    person's words, so only its type is logged."""
    last_frame = traceback.extract_tb(error.__traceback__)[-1]
    file_name = last_frame.filename.rsplit("/", 1)[-1]
    log("call_crashed", route=template, error=type(error).__name__, at=f"{file_name}:{last_frame.lineno}")


def make_api_server(services, host, port):
    """Makes the API's server. Port 0 picks a free one."""
    server = LimitedServer((host, port), ApiRequest)
    server.services = services
    return server
