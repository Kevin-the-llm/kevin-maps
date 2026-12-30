"""Downloads the road events and speeds on a schedule, and hands them to the API.

python -m kevinmaps.traffic.fetcher

It has no trip, search or position of anybody, and asks for whole states at
fixed times. So the Iowa DOT's server can't learn when or where somebody drives.
"""

import json
import os
import signal
import threading
import time
import urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

from kevinmaps.logjson import log
from kevinmaps.traffic.events import event_json
from kevinmaps.traffic.iowa import FeedDown, fetch_events
from kevinmaps.traffic.neighbors import fetch_neighbor_events
from kevinmaps.traffic.sensors import fetch_speeds, speed_json

SECONDS_BETWEEN_FETCHES = 5 * 60


class NewestEvents:
    """The last events that were downloaded, ready to send."""

    def __init__(self):
        self.answer = json.dumps({"fetched_at": None, "events": [], "speeds": []}).encode()

    def fetch(self, open_url):
        """Downloads the events. Keeps the old ones when that fails."""
        try:
            events = fetch_events(open_url)
        except FeedDown:
            return
        events.extend(fetch_neighbor_events(open_url))
        now = time.time()
        speeds = fetch_speeds(open_url, now)
        body = {
            "fetched_at": now,
            "events": [event_json(event) for event in events],
            "speeds": [speed_json(speed) for speed in speeds]}
        self.answer = json.dumps(body).encode()


class EventsRequest(BaseHTTPRequestHandler):
    """Answers every GET with the newest events."""

    timeout = 10

    def log_message(self, *_args):
        """Kubernetes asks every few seconds. That is not worth a log line."""

    def do_GET(self):
        content = self.server.newest.answer
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(content)))
        self.end_headers()
        self.wfile.write(content)


def main():
    """Fetches and serves until the process is told to stop."""
    newest = NewestEvents()
    port = int(os.environ.get("KEVINMAPS_TRAFFIC_PORT", "8090"))
    server = ThreadingHTTPServer(("0.0.0.0", port), EventsRequest)
    server.daemon_threads = True
    server.newest = newest
    threading.Thread(target=server.serve_forever, daemon=True).start()
    log("started", port=port)

    stopped = threading.Event()
    signal.signal(signal.SIGTERM, lambda *_args: stopped.set())
    signal.signal(signal.SIGINT, lambda *_args: stopped.set())
    while not stopped.is_set():
        newest.fetch(urllib.request.urlopen)
        stopped.wait(SECONDS_BETWEEN_FETCHES)
    server.shutdown()
    log("stopped")


if __name__ == "__main__":
    main()
