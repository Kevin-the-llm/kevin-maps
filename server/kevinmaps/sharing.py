"""Who shows whom where they are, on a trip or for a while.

Only the newest report of each person is kept, and only in memory. A phone that
goes silent, for example out of coverage, is shown for a while with its age.
"""

import dataclasses
import threading
import time

SILENT_TRIP_SECONDS = 30 * 60
# A phone that lies still at home can sleep, and report nothing for hours.
SILENT_PLACE_SECONDS = 24 * 60 * 60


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
class PlaceReport:
    """Where a person is."""

    latitude: float
    longitude: float


@dataclasses.dataclass(frozen=True)
class SharedReport:
    """The newest report of somebody, for a person who may see it."""

    person_id: str
    report: TripReport | PlaceReport
    seconds_ago: float


@dataclasses.dataclass(frozen=True)
class _Share:
    viewer_ids: frozenset
    report: TripReport | PlaceReport
    reported_at: float
    ends_at: float


class SharedReports:
    """The newest reports of the people who share now, used by every request's thread."""

    def __init__(self, clock=time.monotonic):
        self._clock = clock
        self._lock = threading.Lock()
        self._shares = {}

    def share(self, person_id, viewer_ids, report, most_seconds):
        """Shows a person's report to the viewers, and to nobody else any more.

        Without a newer one, it is forgotten after most_seconds."""
        with self._lock:
            self._forget_ended()
            now = self._clock()
            self._shares[person_id] = _Share(frozenset(viewer_ids), report, now, now + most_seconds)

    def stop(self, person_id):
        """Forgets the person's report."""
        with self._lock:
            self._shares.pop(person_id, None)

    def seen_by(self, viewer_id):
        """Lists the reports that this person may see."""
        with self._lock:
            self._forget_ended()
            now = self._clock()
            reports = []
            for person_id, share in self._shares.items():
                if viewer_id in share.viewer_ids:
                    reports.append(SharedReport(person_id, share.report, now - share.reported_at))
            return reports

    def _forget_ended(self):
        """Drops what was shared long enough, and the reports of silent phones."""
        now = self._clock()
        for person_id, share in list(self._shares.items()):
            if share.ends_at <= now:
                del self._shares[person_id]
