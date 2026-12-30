"""How fast cars go now, from the sensors beside Iowa's highways.

The Iowa DOT publishes it for everyone, and it changes every few minutes. Most
sensors are on the freeways in and between the cities.
"""

import dataclasses

from kevinmaps.logjson import log
from kevinmaps.traffic.iowa import FEED_TROUBLE, FEEDS, download_features, flip

SENSORS_URL = f"{FEEDS}/Sensors_View/FeatureServer/0/query"
KMH_PER_MPH = 1.609344
# The feed can stop, and an old jam is over.
MOST_SECONDS_OLD = 15 * 60
# One slow tractor is no traffic jam.
FEWEST_CARS = 3
SIDES = {"n": "NB", "e": "EB", "s": "SB", "w": "WB"}


@dataclasses.dataclass(frozen=True)
class RoadSpeed:
    """How fast cars go at one place, on one side of a road."""

    id: str
    road: str
    direction: str
    kmh: float
    position: tuple


def speed_json(speed):
    """Makes the JSON of a speed."""
    return dataclasses.asdict(speed)


def read_speed(fields):
    """Makes a speed from its JSON."""
    latitude, longitude = fields["position"]
    return RoadSpeed(
        id=fields["id"], road=fields["road"], direction=fields["direction"],
        kmh=fields["kmh"], position=(latitude, longitude))


def make_speed(feature, now):
    """Makes the speed at one sensor, or returns None when it says too little."""
    fields = feature["properties"]
    # Any field can be empty, and one broken sensor must not hide the others.
    changed_at = (fields["EditDate"] or 0) / 1000
    if now - changed_at > MOST_SECONDS_OLD:
        return None
    direction = SIDES.get(fields["approach_direction"])
    sensor_id = fields["detector_id"] or ""
    # The two say which side of the road it is. When they differ, nobody knows.
    if direction is None or not sensor_id.endswith(f"-{direction}"):
        return None
    car_count = fields["total_count"] or 0
    mph = fields["avg_speed"] or 0
    if car_count < FEWEST_CARS or mph <= 0 or feature["geometry"] is None:
        return None
    # "I-80E" is I-80. The letter is not the side: it is often the wrong one.
    road = (fields["route_designator"] or "").rstrip("NESW")
    if not road:
        return None
    kmh = round(mph * KMH_PER_MPH, 1)
    return RoadSpeed(sensor_id, road, direction, kmh, flip(feature["geometry"]["coordinates"]))


def fetch_speeds(open_url, now):
    """Downloads the speeds. Trouble with them must not take the closures away."""
    try:
        speeds = []
        for feature in download_features(SENSORS_URL, open_url):
            speed = make_speed(feature, now)
            if speed is not None:
                speeds.append(speed)
    except FEED_TROUBLE as error:
        log("speeds_failed", error=type(error).__name__)
        return []
    log("speeds_fetched", count=len(speeds))
    return speeds
