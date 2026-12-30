import os
import tempfile
import unittest

from kevinmaps.search.find import open_search_file, search
from kevinmaps.search.index import Address, Place, add_addresses, add_places, create_search_file, finish_search_file
from kevinmaps.search.spelling import edit_distance
from kevinmaps.search.words import joined_words, split_words

AMES = (42.0308, -93.6319)
DES_MOINES = (41.5868, -93.6250)


def make_place(name, category, address, city, location):
    """Makes a place in Iowa with the fields that search uses."""
    return Place(
        name=name,
        category=category,
        category_name=category.capitalize(),
        address=address,
        city=city,
        state="IA",
        postcode="",
        phone="",
        website="",
        confidence=0.9,
        latitude=location[0],
        longitude=location[1],
    )


def make_address(number, street, city, location):
    """Makes an address in Iowa."""
    return Address(number, street, city, "IA", "", location[0], location[1])


PLACES = [
    make_place("Hy-Vee", "grocery store", "640 Lincoln Way", "Ames", AMES),
    make_place("Hy-Vee", "grocery store", "3330 Martin Luther King Jr Pkwy", "Des Moines", DES_MOINES),
    make_place("Casey's", "gas station", "1 Main St", "Ames", (42.05, -93.60)),
    make_place("Gas Station", "gas station", "2 Main St", "Des Moines", DES_MOINES),
    # Spelling only trusts words with more than two uses.
    make_place("Starbucks", "coffee shop", "3 Main St", "Ames", AMES),
    make_place("Starbucks", "coffee shop", "4 Main St", "Des Moines", DES_MOINES),
    make_place("Starbucks", "coffee shop", "5 Main St", "Des Moines", DES_MOINES),
]
ADDRESSES = [
    make_address("1007", "East Grand Avenue", "Des Moines", DES_MOINES),
    make_address("1007", "Grand Avenue", "Ames", AMES),
]


class WordsTest(unittest.TestCase):
    def test_long_and_short_street_names_are_the_same(self):
        self.assertEqual(split_words("101 First Street SE"), split_words("101 1st St. Southeast"))

    def test_apostrophes_and_plurals_are_dropped(self):
        self.assertEqual(split_words("Casey\u2019s"), ["casey"])

    def test_accents_are_dropped(self):
        self.assertEqual(split_words("Café"), ["cafe"])

    def test_hyphenated_names_are_also_one_word(self):
        self.assertEqual(joined_words("Hy-Vee Gas"), ["hyvee"])


class SpellingTest(unittest.TestCase):
    def test_swapped_letters_are_one_typo(self):
        self.assertEqual(edit_distance("grocrey", "grocery"), 1)

    def test_missing_letter_is_one_typo(self):
        self.assertEqual(edit_distance("starbuks", "starbucks"), 1)


class SearchTest(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        path = os.path.join(folder.name, "search.sqlite")
        connection = create_search_file(path)
        add_places(connection, PLACES)
        add_addresses(connection, ADDRESSES)
        finish_search_file(connection)
        self.connection = open_search_file(path)
        self.addCleanup(self.connection.close)

    def first_address(self, text, location):
        """Returns the address and city of the best result."""
        best = search(self.connection, text, *location)[0]
        return best.address, best.city

    def test_nearest_of_a_chain_comes_first(self):
        self.assertEqual(self.first_address("hyvee", AMES), ("640 Lincoln Way", "Ames"))

    def test_named_city_beats_the_nearest(self):
        found = self.first_address("hy-vee des moines", AMES)
        self.assertEqual(found, ("3330 Martin Luther King Jr Pkwy", "Des Moines"))

    def test_kind_of_place_is_ranked_by_distance(self):
        self.assertEqual(self.first_address("gas station", AMES), ("1 Main St", "Ames"))

    def test_address_is_found_with_long_words(self):
        found = self.first_address("1007 e grand ave des moines iowa", AMES)
        self.assertEqual(found, ("1007 East Grand Avenue", "Des Moines"))

    def test_unfinished_word_is_enough(self):
        self.assertEqual(self.first_address("starb", AMES), ("3 Main St", "Ames"))

    def test_typo_is_corrected(self):
        self.assertEqual(self.first_address("starbuks ames", DES_MOINES), ("3 Main St", "Ames"))

    def test_small_words_do_not_matter(self):
        self.assertEqual(self.first_address("the starbucks in ames", DES_MOINES), ("3 Main St", "Ames"))
        self.assertEqual(self.first_address("Gas station near me", AMES), ("1 Main St", "Ames"))
        self.assertEqual(self.first_address("starbuks in ames", DES_MOINES), ("3 Main St", "Ames"))
        self.assertEqual(search(self.connection, "near me", *AMES), [])

    def test_nothing_found_is_an_empty_list(self):
        self.assertEqual(search(self.connection, "zzzzzz", *AMES), [])
        self.assertEqual(search(self.connection, " ,!", *AMES), [])

    def test_search_words_are_never_read_as_commands(self):
        self.assertEqual(search(self.connection, 'zzzz" OR words:*', *AMES), [])


if __name__ == "__main__":
    unittest.main()
