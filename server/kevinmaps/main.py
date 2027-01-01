"""Starts the service. The README lists its settings."""

import os
import signal
import threading

from kevinmaps.appointments import HomeCalendar
from kevinmaps.api.auth import (
    LibreChatAuth,
    open_without_redirects,
    parse_every_login,
    parse_owners,
)
from kevinmaps.api.server import Services, make_api_server
from kevinmaps.kevin.client import LibreChatKevin
from kevinmaps.kevin.ears import HomeEars
from kevinmaps.kevin.service import MapsKevin
from kevinmaps.logjson import log
from kevinmaps.routes import ValhallaRoutes
from kevinmaps.store.crypto import KEY_SETTING, Keyring
from kevinmaps.store.places import PlaceStore
from kevinmaps.traffic.client import RoadNews
from kevinmaps.web import HomeWeb

DEFAULT_SEARCH_FILE = "/data/search.sqlite"
DEFAULT_MAP_FILE = "/data/map.sqlite"
DEFAULT_SATELLITE_FILE = "/data/satellite/satellite.sqlite"
DEFAULT_STORE_FILE = "/store/places.sqlite"


def make_auth(environment):
    """Makes the login check against LibreChat."""
    chat_url = environment.get("KEVINMAPS_CHAT_URL")
    if not chat_url:
        raise SystemExit("KEVINMAPS_CHAT_URL is required.")
    owners = parse_owners(environment.get("KEVINMAPS_OWNERS", ""))
    ca_file = environment.get("KEVINMAPS_CA_FILE") or None
    every_login = parse_every_login(environment.get("KEVINMAPS_EVERY_LOGIN", ""))
    return LibreChatAuth(
        chat_url, owners, open_without_redirects(ca_file), every_login=every_login)


def make_routes(environment):
    """Makes the directions, or None when no Valhalla is set up."""
    routes_url = environment.get("KEVINMAPS_ROUTES_URL")
    if not routes_url:
        return None
    return ValhallaRoutes(routes_url, open_without_redirects())


def make_road_news(environment):
    """Makes the road news, or returns None when nothing fetches them."""
    traffic_url = environment.get("KEVINMAPS_TRAFFIC_URL")
    if not traffic_url:
        return None
    return RoadNews(traffic_url, open_without_redirects())


def make_place_store(environment):
    """Opens the saved places, or returns None when they have no key."""
    if not environment.get(KEY_SETTING):
        return None
    path = environment.get("KEVINMAPS_STORE_FILE") or DEFAULT_STORE_FILE
    return PlaceStore(path, Keyring.from_environment(environment))


def make_kevin(environment):
    """Makes what asks Kevin, or returns None without a login for him."""
    email = environment.get("KEVINMAPS_LIBRECHAT_EMAIL")
    password = environment.get("KEVINMAPS_LIBRECHAT_PASSWORD")
    if not email or not password:
        return None
    ca_file = environment.get("KEVINMAPS_CA_FILE") or None
    open_url = open_without_redirects(ca_file)
    return MapsKevin(LibreChatKevin(environment["KEVINMAPS_CHAT_URL"], email, password, open_url))


def make_ears(environment):
    """Makes what hears for Kevin, or returns None without a speech program."""
    voice_url = environment.get("KEVINMAPS_VOICE_URL")
    if not voice_url:
        return None
    return HomeEars(voice_url, open_without_redirects())


def make_calendar(environment):
    """Makes what finds events, or returns None without Kevin Calendar."""
    calendar_url = environment.get("KEVINMAPS_CALENDAR_URL")
    if not calendar_url:
        return None
    return HomeCalendar(calendar_url, open_without_redirects())


def make_web(environment):
    """Makes what asks the web, or returns None without a web search."""
    web_url = environment.get("KEVINMAPS_WEB_URL")
    if not web_url:
        return None
    return HomeWeb(web_url, open_without_redirects())


def make_services(environment):
    """Makes everything the calls use, from the environment's settings."""
    return Services(
        auth=make_auth(environment),
        search_file=environment.get("KEVINMAPS_SEARCH_FILE") or DEFAULT_SEARCH_FILE,
        map_file=environment.get("KEVINMAPS_MAP_FILE") or DEFAULT_MAP_FILE,
        routes=make_routes(environment),
        places=make_place_store(environment),
        kevin=make_kevin(environment),
        road_news=make_road_news(environment),
        ears=make_ears(environment),
        calendar=make_calendar(environment),
        web=make_web(environment),
        satellite_file=environment.get("KEVINMAPS_SATELLITE_FILE") or DEFAULT_SATELLITE_FILE,
        service_secret=environment.get("KEVINMAPS_SERVICE_SECRET", ""))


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
