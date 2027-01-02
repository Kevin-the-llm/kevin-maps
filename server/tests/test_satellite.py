"""The photos from above: which ones, and how they become tiles."""

import contextlib
import io
import json
import os
import tempfile
import unittest
from unittest import mock

from kevinmaps.mapfile import open_map_file, read_photo_year, read_tile

try:
    from PIL import Image

    from mapbuild import satellite
except ImportError:
    # The server's own image has none of the build's libraries.
    satellite = None

DES_MOINES = (-93.609, 41.591)
OMAHA = (-96.1, 41.25)


@unittest.skipIf(satellite is None, "needs the build's libraries")
class SatelliteTest(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.data = folder.name
        self.file = os.path.join(self.data, "satellite", "satellite.sqlite")

    def make(self, photos, year=2023, trouble=None):
        """Makes the file from gray photos at these positions. Returns the positions
        that it downloaded."""
        asked = []

        def answer(path, question, read):
            if path == "query":
                return read(json.dumps({"features": [{"attributes": {"Year": year}}]}))
            if trouble and len(asked) == trouble:
                raise SystemExit("Somebody stopped the job")
            asked.append(question["bbox"])
            photo = io.BytesIO()
            Image.new("RGB", (satellite.PHOTO_PIXELS, satellite.PHOTO_PIXELS), "gray").save(photo, "JPEG")
            return read(photo.getvalue())

        steps = mock.patch.multiple(
            satellite, ask=answer, list_photos=lambda: photos, PHOTOS_BETWEEN_SAVES=1, DOWNLOADS_AT_ONCE=1)
        # A lock ends with its program, and the runs of this test share one.
        alone = mock.patch.object(satellite, "is_only_run", return_value=True)
        with steps, alone, contextlib.redirect_stdout(io.StringIO()):
            satellite.make_satellite(self.data)
        return asked

    def test_only_iowa(self):
        self.assertTrue(satellite.is_in_iowa(*DES_MOINES))
        self.assertFalse(satellite.is_in_iowa(*OMAHA))
        photos = satellite.list_photos()
        self.assertIn(satellite.tile_at(*DES_MOINES, satellite.PHOTO_ZOOM), photos)
        self.assertEqual(len(photos), len(set(photos)))

    def test_a_tile_and_its_corner_belong_together(self):
        x, y = satellite.tile_at(*DES_MOINES, 14)
        west, north = satellite.corner_of(x, y, 14)
        east, south = satellite.corner_of(x + 1, y + 1, 14)
        self.assertTrue(west <= DES_MOINES[0] < east)
        self.assertTrue(south < DES_MOINES[1] <= north)

    def test_a_photo_becomes_tiles_of_every_zoom(self):
        self.make([(3932, 6100)])
        with contextlib.closing(open_map_file(self.file)) as connection:
            counts = dict(connection.execute("SELECT zoom, count(*) FROM tiles GROUP BY zoom"))
            best_tile = read_tile(connection, 16, 3932 * 4 + 3, 6100 * 4 + 3)
            self.assertIsNotNone(read_tile(connection, 5, 3932 // 512, 6100 // 512))
        self.assertEqual(counts, {zoom: 1 for zoom in range(5, 15)} | {15: 4, 16: 16})
        self.assertEqual(Image.open(io.BytesIO(best_tile)).size, (512, 512))

    def test_the_edge_of_iowa_is_clear_from_far_away(self):
        self.make([(3932, 6100)])
        with contextlib.closing(open_map_file(self.file)) as connection:
            content = read_tile(connection, 13, 3932 // 2, 6100 // 2)
        tile = Image.open(io.BytesIO(content)).convert("RGBA")
        # The only photo is the top left quarter of this tile.
        self.assertEqual(tile.getpixel((100, 100))[3], 255)
        self.assertEqual(tile.getpixel((400, 400))[3], 0)

    def test_a_new_year_removes_what_was_unfinished(self):
        photos = [(3932, 6100), (3933, 6100)]
        with self.assertRaises(SystemExit):
            self.make(photos, trouble=1)
        folder = os.path.dirname(self.file)
        self.assertIn("2023.unfinished", os.listdir(folder))
        self.assertEqual(len(self.make(photos, year=2025)), 2)
        self.assertEqual(os.listdir(folder), ["satellite.sqlite"])

    def test_the_next_run_goes_on_where_the_last_one_stopped(self):
        photos = [(3932, 6100), (3933, 6100), (3934, 6100)]
        with self.assertRaises(SystemExit):
            self.make(photos, trouble=2)
        self.assertFalse(os.path.exists(self.file))
        self.assertEqual(len(self.make(photos)), 1)
        self.assertEqual(os.listdir(os.path.dirname(self.file)), ["satellite.sqlite"])

    def test_one_photo_that_does_not_arrive_is_no_problem(self):
        connection = satellite.open_unfinished(os.path.join(self.data, "photos"))
        self.addCleanup(connection.close)
        photos = [(3932, 6100), (3933, 6100), (3934, 6100)]
        photo = Image.new("RGB", (satellite.PHOTO_PIXELS, satellite.PHOTO_PIXELS))
        answers = [photo, OSError("Too slow"), photo, OSError("Too slow"), photo]
        steps = mock.patch.multiple(
            satellite, list_photos=lambda: photos, DOWNLOADS_AT_ONCE=1,
            download_photo=mock.Mock(side_effect=answers))
        with (steps, mock.patch.object(satellite.time, "sleep"),
              contextlib.redirect_stdout(io.StringIO())):
            satellite.add_photos(connection)
            self.assertEqual(satellite.list_missing(connection), [])

    def test_waits_while_the_survey_is_down(self):
        down = OSError("504")
        with (mock.patch.object(satellite, "ask", side_effect=[down, down, 2023]),
              mock.patch.object(satellite.time, "sleep") as sleep,
              contextlib.redirect_stdout(io.StringIO())):
            self.assertEqual(satellite.newest_year(), 2023)
        self.assertEqual(sleep.call_count, 2)

    def test_rests_as_long_as_no_photo_arrives(self):
        photo = Image.new("RGB", (satellite.PHOTO_PIXELS, satellite.PHOTO_PIXELS))
        # The photo fills its group, or is the last one of a bigger group.
        for group_size in (1, 40):
            connection = satellite.open_unfinished(os.path.join(self.data, f"photos-{group_size}"))
            self.addCleanup(connection.close)
            steps = mock.patch.multiple(
                satellite, list_photos=lambda: [(3932, 6100)], PHOTOS_BETWEEN_SAVES=group_size,
                download_photo=mock.Mock(side_effect=[OSError("504")] * 5 + [photo]))
            with (steps, mock.patch.object(satellite.time, "sleep") as sleep,
                  contextlib.redirect_stdout(io.StringIO())):
                satellite.add_photos(connection)
            self.assertEqual(sleep.call_count, 5)

    def test_two_runs_never_work_at_once(self):
        self.assertTrue(satellite.is_only_run(self.data))
        self.assertFalse(satellite.is_only_run(self.data))

    def test_tries_again_when_the_survey_answers_with_an_error(self):
        photo = io.BytesIO()
        Image.new("RGB", (8, 8)).save(photo, "JPEG")
        answers = [io.BytesIO(b'{"error": {"code": 500}}'), io.BytesIO(photo.getvalue())]
        with (mock.patch.object(satellite.download, "open_url", side_effect=answers),
              mock.patch.object(satellite.time, "sleep") as sleep):
            self.assertEqual(satellite.download_photo(3932, 6100).size, (8, 8))
        sleep.assert_called_once()

    def test_downloads_again_only_for_a_new_year(self):
        self.assertEqual(len(self.make([(3932, 6100)])), 1)
        self.assertEqual(self.make([(3932, 6100)]), [])
        self.assertEqual(len(self.make([(3932, 6100)], year=2025)), 1)
        self.assertEqual(read_photo_year(self.file), 2025)
