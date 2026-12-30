"""Road news of the states around Iowa, which the Iowa DOT collects for everyone.

Closures and roadwork come for Minnesota and Nebraska, snow and ice for five
states. Missouri is left out: its events have not changed since October 2025,
though the feed gives them a new date every few minutes.
"""

import dataclasses
import datetime

from kevinmaps.logjson import log
from kevinmaps.traffic.events import CLOSED, NOT_ADVISED, ROADWORK, WINTER, RoadEvent
from kevinmaps.traffic.iowa import FEED_TROUBLE, FEEDS, download_features, line_positions, make_events

MINNESOTA_URL = f"{FEEDS}/CARS511_MN_Events_View/FeatureServer/0/query"
NEBRASKA_URL = f"{FEEDS}/CARS511_NE_Events_View/FeatureServer/0/query"
WINTER_URL = f"{FEEDS}/Midwest_Winter_Road_Conditions_View/FeatureServer/0/query"

# Where nothing changed for a week, nobody writes the events any more.
MOST_DAYS_SILENT = 7
# "Stale" roads keep the snow of the last report. 1 is a good road, 0 is unknown.
SNOWY_ROADS = (
    "ROAD_CONDITION >= 2 AND STATUS = 'ACTIVE-CURRENT' AND SOURCE IN "
    "('Illinois DOT', 'Minnesota DOT', 'Nebraska DOT', 'South Dakota DOT', 'Wisconsin DOT')")
WINTER_KINDS = {2: WINTER, 3: WINTER, 4: NOT_ADVISED, 5: CLOSED}


class SilentFeed(ValueError):
    """The feed answers, but its events are old."""


def check_is_fresh(features, today):
    """Raises SilentFeed when the newest change of an event is long ago."""
    changes = []
    for feature in features:
        change = datetime.datetime.strptime(feature["properties"]["UpdateDate"], "%m/%d/%Y")
        changes.append(change.date())
    # No events at all is good news, and not old news.
    if changes and (today - max(changes)).days > MOST_DAYS_SILENT:
        raise SilentFeed()


def fetch_state(state, url, open_url, today):
    """Downloads one state's events. Two states can use the same ids."""
    points = download_features(url, open_url)
    check_is_fresh(points, today)
    events = []
    for event in make_events(points, []):
        events.append(dataclasses.replace(event, id=f"{state}-{event.id}"))
    return events


def fetch_minnesota(open_url, today):
    """Downloads Minnesota's events."""
    return fetch_state("MN", MINNESOTA_URL, open_url, today)


def fetch_nebraska(open_url, today):
    """Downloads Nebraska's events.

    Nebraska writes "I-80 EB: Closed" when only a ramp is closed. A trip must not
    go around the whole road for that, so it only hears about it."""
    events = []
    for event in fetch_state("NE", NEBRASKA_URL, open_url, today):
        if event.kind == CLOSED:
            event = dataclasses.replace(event, kind=ROADWORK, summary="Road or ramp closed")
        events.append(event)
    return events


def fetch_winter(open_url, _today):
    """Downloads where snow and ice are."""
    events = []
    for feature in download_features(WINTER_URL, open_url, SNOWY_ROADS):
        fields = feature["properties"]
        kind = WINTER_KINDS.get(fields["ROAD_CONDITION"])
        road = (fields["ROUTE_NAME"] or "").strip()
        if kind is None or not road or feature["geometry"] is None:
            continue
        positions = tuple(line_positions(feature["geometry"]))
        summary = fields["HEADLINE"] or "Snow or ice"
        event_id = f"winter-{fields['SOURCE']}-{fields['OBJECTID']}"
        events.append(RoadEvent(event_id, kind, road, "", summary, positions))
    return events


def fetch_neighbor_events(open_url, today=None):
    """Downloads what is known around Iowa. Each part that fails is left out, so
    trouble with one state takes no other state's news away."""
    today = today or datetime.datetime.now(datetime.timezone.utc).date()
    events = []
    parts = {"minnesota": fetch_minnesota, "nebraska": fetch_nebraska, "winter": fetch_winter}
    for name, fetch_part in parts.items():
        try:
            found = fetch_part(open_url, today)
        except FEED_TROUBLE as error:
            log("neighbor_failed", part=name, error=type(error).__name__)
            continue
        log("neighbor_fetched", part=name, count=len(found))
        events.extend(found)
    return events
