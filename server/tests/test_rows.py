import struct
import unittest

from kevinmaps.search.index import Town
from mapbuild.rows import address_from_row, place_from_row, town_from_row, usual_cities, with_cities, without_repeats

POINT = struct.pack("<BIdd", 1, 1, -93.63, 42.03)


def place_row(**changes):
    """Makes an open coffee shop as Overture writes it."""
    row = {
        "geometry": POINT,
        "confidence": 0.9,
        "websites": None,
        "phones": ["+15155550100"],
        "addresses": [{"freeform": "1 Main St", "locality": "Ames", "postcode": "50010", "region": "US-IA"}],
        "names": {"primary": "Morning Coffee"},
        "operating_status": "open",
        "basic_category": "coffee_shop",
        "taxonomy": {"primary": "coffee_shop"},
    }
    row.update(changes)
    return row


def address_row(**changes):
    """Makes an address as Overture writes it."""
    row = {
        "geometry": POINT,
        "street": "56TH STREET",
        "number": "12",
        "postcode": "50010",
        "postal_city": "AMES",
        "address_levels": [{"value": "IA"}],
    }
    row.update(changes)
    return row


class PlaceRowTest(unittest.TestCase):
    def test_open_place_is_kept(self):
        place = place_from_row(place_row(), {"IA"})
        self.assertEqual((place.name, place.category, place.city), ("Morning Coffee", "coffee shop", "Ames"))
        self.assertEqual((place.latitude, place.longitude), (42.03, -93.63))
        self.assertEqual(place.website, "")

    def test_category_is_named_once_for_people(self):
        row = place_row(basic_category="restaurant", taxonomy={"primary": "pizza_restaurant"})
        place = place_from_row(row, {"IA"})
        self.assertEqual(place.category, "restaurant pizza restaurant")
        self.assertEqual(place.category_name, "Pizza restaurant")

    def test_closed_unsure_and_far_places_are_left_out(self):
        self.assertIsNone(place_from_row(place_row(operating_status="permanently_closed"), {"IA"}))
        self.assertIsNone(place_from_row(place_row(confidence=0.2), {"IA"}))
        self.assertIsNone(place_from_row(place_row(), {"MN"}))


class AddressRowTest(unittest.TestCase):
    def test_capitals_become_normal_names(self):
        address = address_from_row(address_row(), {"IA"})
        self.assertEqual((address.street, address.city), ("56th Street", "Ames"))

    def test_missing_city_comes_from_the_postcode(self):
        known = address_from_row(address_row(), {"IA"})
        unknown = address_from_row(address_row(number="14", postal_city=None), {"IA"})
        filled = list(with_cities([known, unknown], usual_cities([known, unknown])))
        self.assertEqual([address.city for address in filled], ["Ames", "Ames"])

    def test_flats_of_one_building_are_one_address(self):
        flats = [address_from_row(address_row(), {"IA"}), address_from_row(address_row(), {"IA"})]
        self.assertEqual(len(list(without_repeats(flats))), 1)


class TownRowTest(unittest.TestCase):
    row = {"geometry": POINT, "names": {"primary": "Ames"}, "region": "US-IA",
           "subtype": "locality", "class": "city", "population": 66427}

    def test_a_town_is_kept_also_without_its_population(self):
        self.assertEqual(town_from_row(self.row, {"IA"}), Town("Ames", "city", "IA", 66427, 42.03, -93.63))
        self.assertEqual(town_from_row(self.row | {"population": None}, {"IA"}).population, 0)

    def test_districts_townships_and_other_states_are_left_out(self):
        for change in ({"subtype": "neighborhood"}, {"class": None}, {"region": "US-KS"}):
            with self.subTest(change=change):
                self.assertIsNone(town_from_row(self.row | change, {"IA"}))


if __name__ == "__main__":
    unittest.main()
