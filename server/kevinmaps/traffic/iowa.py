"""Iowa's 511 events, which the Iowa DOT publishes for everyone.

License: CC BY 4.0. The feed changes every 10 minutes and needs no login.
https://iowadot.gov/travel-tools/iowa-511/511-data-feeds
"""

import http.client
import json
import urllib.parse
import urllib.request

from kevinmaps.logjson import log
from kevinmaps.traffic.events import CLOSED, CRASH, LANE_CLOSED, ROADWORK, RoadEvent

FEEDS = "https://services.arcgis.com/8lRhdTsQyJpO52F1/arcgis/rest/services"
# Each event as one point.
POINTS_URL = f"{FEEDS}/CARS511_Iowa_View/FeatureServer/0/query"
# The part of the road, for events on state highways.
LINES_URL = f"{FEEDS}/511_IA_Event_Lines_View/FeatureServer/0/query"

USER_AGENT = "kevin-maps"
TIMEOUT_SECONDS = 60
MAX_ANSWER_BYTES = 64 * 1024 * 1024
MOST_PAGES = 20
DIRECTIONS = ("NB", "SB", "EB", "WB")
CRASH_WORDS = ("crash", "accident", "collision", "overturned", "fire")


class FeedDown(Exception):
    """The feed did not answer, or its answer makes no sense."""


def download_features(url, open_url):
    """Returns all features of a layer, page by page."""
    features = []
    for _page in range(MOST_PAGES):
        question = urllib.parse.urlencode({
            "where": "1=1", "outFields": "*", "outSR": 4326, "f": "geojson",
            "orderByFields": "OBJECTID", "resultOffset": len(features)})
        request = urllib.request.Request(f"{url}?{question}", headers={"User-Agent": USER_AGENT})
        with open_url(request, timeout=TIMEOUT_SECONDS) as response:
            page = json.loads(response.read(MAX_ANSWER_BYTES))
        features.extend(page["features"])
        has_more = (page.get("properties") or {}).get("exceededTransferLimit", False)
        if not has_more or not page["features"]:
            return features
    raise ValueError("too many pages")


def kind_of(phrase, cause):
    """Says what an event means for a trip, or None when it means nothing."""
    # Full stops only in part of the feed, so whole phrases are compared.
    if phrase in ("Closed", "Blocked"):
        return CLOSED
    # A trip goes on past a closed shoulder. A ramp or a weight limit matters to
    # few, and the feed doesn't say which ramp.
    for unimportant in ("Shoulder", "Ramp", "Limit"):
        if unimportant in phrase:
            return None
    if "Lane" in phrase:
        return LANE_CLOSED
    words = f"{phrase} {cause}".lower()
    for crash_word in CRASH_WORDS:
        if crash_word in words:
            return CRASH
    return ROADWORK


def split_direction(route):
    """Splits "I-80 EB" into "I-80" and "EB"."""
    road, _space, last_word = route.rpartition(" ")
    if last_word in DIRECTIONS:
        return road, last_word
    return route, ""


def flip(position):
    """Turns GeoJSON's longitude and latitude around."""
    longitude, latitude = position[:2]
    return round(latitude, 6), round(longitude, 6)


def line_positions(geometry):
    """Lists the positions of a line with one part or more."""
    parts = geometry["coordinates"]
    if geometry["type"] == "LineString":
        parts = [parts]
    return [flip(position) for part in parts for position in part]


def lines_by_event(features):
    """Returns the positions along the road for each event's id."""
    lines = {}
    for feature in features:
        if feature["geometry"] is None:
            continue
        # Only the link holds the same id as the points: ".../event/IADOT-123NB".
        event_id = (feature["properties"]["linktxt"] or "").rpartition("/")[2]
        lines.setdefault(event_id, []).extend(line_positions(feature["geometry"]))
    return lines


def make_event(feature, lines):
    """Makes the event of one point, or returns None when no trip needs it."""
    fields = feature["properties"]
    route = (fields["Route"] or "").strip()
    phrase = (fields["phrase"] or "").strip()
    cause = (fields["cause"] or "").strip()
    is_later = fields["STYLE"] == "future_event"
    if is_later or not route or not phrase or feature["geometry"] is None:
        return None
    kind = kind_of(phrase, cause)
    if kind is None:
        return None
    road, direction = split_direction(route)
    summary = f"{phrase} {cause}".strip().rstrip(".")
    positions = [flip(feature["geometry"]["coordinates"]), *lines.get(fields["ID"], [])]
    return RoadEvent(fields["ID"], kind, road, direction, summary, tuple(positions))


def make_events(points, lines):
    """Makes the events. The feed lists most points twice."""
    positions_of_lines = lines_by_event(lines)
    events = {}
    for feature in points:
        event = make_event(feature, positions_of_lines)
        if event is not None:
            events[event.id] = event
    return list(events.values())


def fetch_events(open_url):
    """Downloads what happens on Iowa's roads now."""
    try:
        points = download_features(POINTS_URL, open_url)
        lines = download_features(LINES_URL, open_url)
        events = make_events(points, lines)
    except (OSError, http.client.HTTPException, ValueError, KeyError, TypeError, AttributeError) as error:
        log("events_failed", state="IA", error=type(error).__name__)
        raise FeedDown() from None
    log("events_fetched", state="IA", count=len(events))
    return events
