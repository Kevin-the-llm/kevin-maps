"""One thing that happens on a road."""

import dataclasses

CLOSED = "closed"
LANE_CLOSED = "lane"
ROADWORK = "roadwork"
CRASH = "crash"
WINTER = "winter"
NOT_ADVISED = "not_advised"
SLOW = "slow"


@dataclasses.dataclass(frozen=True)
class RoadEvent:
    """A closure, a crash or roadwork. The positions are (latitude, longitude)."""

    id: str
    kind: str
    # As the state writes it, like "US 63" or "Union Rd".
    road: str
    # The side of the road, like "NB". Empty for both.
    direction: str
    summary: str
    positions: tuple


def event_json(event):
    """Makes the JSON of an event."""
    return dataclasses.asdict(event)


def read_event(fields):
    """Makes an event from its JSON."""
    positions = tuple((latitude, longitude) for latitude, longitude in fields["positions"])
    return RoadEvent(
        id=fields["id"], kind=fields["kind"], road=fields["road"],
        direction=fields["direction"], summary=fields["summary"], positions=positions)
