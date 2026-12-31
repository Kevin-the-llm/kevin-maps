"""Who shows whom where they are, on a trip.

Only the newest report of each person is kept, and only in memory. A phone that
goes silent, for example out of coverage, is shown for a while with its age.
"""

import dataclasses
import threading
import time

FORGOTTEN_AFTER_SECONDS = 30 * 60


@dataclasses.dataclass(frozen=True)
class TripReport:
    """Where a person is, and what is left of their trip."""

    latitude: float
    longitude: float
    destination: str
    destination_latitude: float
    destination_longitude: float
    seconds_left: float
    km_left: float


@dataclasses.dataclass(frozen=True)
class SharedTrip:
    """A trip that somebody may see."""

    person_id: str
    report: TripReport
    seconds_ago: float


@dataclasses.dataclass(frozen=True)
class _Share:
    viewer_ids: frozenset
    report: TripReport
    reported_at: float


class SharedTrips:
    """The trips that are shared now, used by every request's thread."""

    def __init__(self, clock=time.monotonic):
        self._clock = clock
        self._lock = threading.Lock()
        self._shares = {}

    def share(self, person_id, viewer_ids, report):
        """Shows a person's trip to the viewers, and to nobody else any more."""
        with self._lock:
            self._forget_old()
            self._shares[person_id] = _Share(frozenset(viewer_ids), report, self._clock())

    def stop(self, person_id):
        """Forgets the person's trip."""
        with self._lock:
            self._shares.pop(person_id, None)

    def seen_by(self, viewer_id):
        """Lists the trips that this person may see."""
        with self._lock:
            self._forget_old()
            now = self._clock()
            trips = []
            for person_id, share in self._shares.items():
                if viewer_id in share.viewer_ids:
                    trips.append(SharedTrip(person_id, share.report, now - share.reported_at))
            return trips

    def _forget_old(self):
        """Drops the trips of phones that went silent."""
        oldest = self._clock() - FORGOTTEN_AFTER_SECONDS
        for person_id, share in list(self._shares.items()):
            if share.reported_at < oldest:
                del self._shares[person_id]
