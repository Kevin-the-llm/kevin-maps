"""The monthly build's order, and which map is in use after it."""

import contextlib
import datetime
import hashlib
import io
import os
import tempfile
import unittest
from unittest import mock

from mapbuild import folders

try:
    from mapbuild import download, monthly
except ImportError:
    # The server's own image has none of the build's libraries.
    monthly = None

NOVEMBER = datetime.date(2026, 11, 1)
DECEMBER = datetime.date(2026, 12, 1)
JANUARY = datetime.date(2027, 1, 1)


class FoldersTest(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.data = folder.name

    def test_the_link_moves_to_the_new_map(self):
        self.assertIsNone(folders.map_in_use(self.data))
        for name in ("2026-11-01", "2026-12-01"):
            folders.make_empty_folder(os.path.join(self.data, "maps", name))
            folders.use_map(self.data, name)
            self.assertEqual(folders.map_in_use(self.data), name)
            self.assertTrue(os.path.isdir(os.path.join(self.data, "current")))

    def test_a_link_that_a_crash_left_is_no_problem(self):
        os.symlink("maps/half", os.path.join(self.data, "current.new"))
        folders.use_map(self.data, "2026-12-01")
        self.assertEqual(folders.map_in_use(self.data), "2026-12-01")


@unittest.skipIf(monthly is None, "needs the build's libraries")
class MonthlyTest(FoldersTest):
    def make(self, date, trouble=None):
        """Runs the build with steps that do nothing, or with one that fails."""
        steps = mock.patch.multiple(
            monthly,
            make_map=mock.Mock(),
            download_states=mock.Mock(),
            make_search=mock.Mock(side_effect=trouble),
            make_roads=mock.Mock(),
        )
        with steps, contextlib.redirect_stdout(io.StringIO()):
            monthly.make_all(self.data, date, 1)

    def test_only_the_map_before_stays(self):
        for date in (NOVEMBER, DECEMBER, JANUARY):
            self.make(date)
        self.assertEqual(folders.map_in_use(self.data), "2027-01-01")
        self.assertEqual(sorted(os.listdir(os.path.join(self.data, "maps"))), ["2026-12-01", "2027-01-01"])
        self.assertFalse(os.path.exists(os.path.join(self.data, "work")))

    def test_a_failed_build_leaves_the_old_map_in_use(self):
        self.make(NOVEMBER)
        with self.assertRaises(SystemExit):
            self.make(DECEMBER, SystemExit("Too many searches missed"))
        self.assertEqual(folders.map_in_use(self.data), "2026-11-01")
        # The next try starts clean.
        self.make(DECEMBER)
        self.assertEqual(folders.map_in_use(self.data), "2026-12-01")

    def test_the_map_download_tries_again_after_a_break(self):
        broken = mock.Mock(returncode=1)
        whole = mock.Mock(returncode=0)
        with (mock.patch.object(monthly.subprocess, "run", side_effect=[broken, broken, whole]) as run,
              mock.patch.object(monthly.time, "sleep") as sleep,
              contextlib.redirect_stdout(io.StringIO())):
            monthly.cut_region("https://example.com/planet.pmtiles", "cutout.pmtiles")
        self.assertEqual(run.call_count, 3)
        self.assertEqual([call.args[0] for call in sleep.call_args_list], [60, 300])

    def test_roads_that_arrive_broken_are_refused(self):
        path = os.path.join(self.data, "iowa.osm.pbf")
        good_checksum = hashlib.md5(b"roads").hexdigest()
        for content, is_whole in ((b"roads", True), (b"roa", False)):
            answers = [io.BytesIO(f"{good_checksum}  iowa.osm.pbf".encode()), io.BytesIO(content)]
            with mock.patch.object(download, "open_url", side_effect=answers):
                if is_whole:
                    download.fetch_roads("iowa", path)
                else:
                    with self.assertRaises(OSError):
                        download.fetch_roads("iowa", path)


if __name__ == "__main__":
    unittest.main()
