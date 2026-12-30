"""Starts the service. The README lists its settings."""

import os
import signal
import threading

from kevinmaps.api.auth import LibreChatAuth, open_without_redirects, parse_owners
from kevinmaps.api.server import Services, make_api_server
from kevinmaps.logjson import log

DEFAULT_SEARCH_FILE = "/data/search.sqlite"
DEFAULT_MAP_FILE = "/data/map.sqlite"


def make_auth(environment):
    """Makes the login check against LibreChat."""
    chat_url = environment.get("KEVINMAPS_CHAT_URL")
    if not chat_url:
        raise SystemExit("KEVINMAPS_CHAT_URL is required.")
    owners = parse_owners(environment.get("KEVINMAPS_OWNERS", ""))
    ca_file = environment.get("KEVINMAPS_CA_FILE") or None
    return LibreChatAuth(chat_url, owners, open_without_redirects(ca_file))


def make_services(environment):
    """Makes everything the calls use, from the environment's settings."""
    return Services(
        auth=make_auth(environment),
        search_file=environment.get("KEVINMAPS_SEARCH_FILE") or DEFAULT_SEARCH_FILE,
        map_file=environment.get("KEVINMAPS_MAP_FILE") or DEFAULT_MAP_FILE)


def main():
    """Serves until the process is told to stop."""
    services = make_services(os.environ)
    host = os.environ.get("KEVINMAPS_HOST", "0.0.0.0")
    server = make_api_server(services, host, int(os.environ.get("KEVINMAPS_PORT", "8080")))

    def stop(_signal_number, _frame):
        # shutdown() waits for serve_forever(), which runs on this thread.
        threading.Thread(target=server.shutdown, daemon=True).start()

    signal.signal(signal.SIGTERM, stop)
    signal.signal(signal.SIGINT, stop)
    log("started", port=server.server_port)
    server.serve_forever()
    log("stopped")


if __name__ == "__main__":
    main()
