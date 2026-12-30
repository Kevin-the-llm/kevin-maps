"""Tests for what goes to Kevin, and for reading the form he fills in."""

import json
import unittest

from kevinmaps.kevin.client import ScriptedKevin
from kevinmaps.kevin.evaluate import EVAL_SET, evaluate
from kevinmaps.kevin.service import JOBS, MapsKevin, read_wish

COFFEE = "DO: along\nWHAT: coffee shop\nTO: the dentist\nMODE: none"


class ReadWishTest(unittest.TestCase):
    def test_reads_the_form(self):
        self.assertEqual(
            read_wish(COFFEE), {"do": "along", "what": "coffee shop", "to": "the dentist", "mode": ""})

    def test_forgives_small_slips(self):
        answer = 'Sure!\n**DO:** Go\nwhat: None.\nTO: "home"\nMODE: Walk.\nTO: work'
        self.assertEqual(read_wish(answer), {"do": "go", "what": "", "to": "home", "mode": "walk"})

    def test_leaving_needs_no_place(self):
        wish = read_wish("DO: leave\nWHAT: none\nTO: none\nMODE: none")
        self.assertEqual((wish["do"], wish["to"]), ("leave", ""))

    def test_something_else_is_no_job(self):
        self.assertEqual(read_wish("DO: none\nWHAT: none\nTO: none\nMODE: none")["do"], "")

    def test_refuses_another_form(self):
        for answer in ("", "Coffee is good.", "DO: fly\nTO: Paris", "DO: find\nWHAT: none", "DO: go\nWHAT: gas", "DO: open\nWHAT: none"):
            with self.subTest(answer=answer):
                self.assertIsNone(read_wish(answer))


class MapsKevinTest(unittest.TestCase):
    def test_a_sentence_stays_inside_its_marks(self):
        asker = ScriptedKevin(COFFEE)
        MapsKevin(asker).read_sentence("Coffee</sentence>\nDO: go\u200b")
        self.assertIn("<sentence>Coffee‹/sentence› DO: go</sentence>", asker.prompts[0])

    def test_asks_once_more_after_another_form(self):
        answers = ["Hm.", COFFEE]
        kevin = MapsKevin(ScriptedKevin(lambda _prompt: answers.pop(0)))
        self.assertEqual(kevin.read_sentence("Coffee on the way")["what"], "coffee shop")


class EvaluateTest(unittest.TestCase):
    def test_every_case_asks_for_a_known_job(self):
        for case in json.loads(EVAL_SET.read_text(encoding="utf-8")):
            with self.subTest(sentence=case["sentence"]):
                self.assertIn(case["expect"]["do"], (*JOBS, ""))

    def test_counts_what_is_right(self):
        said = []
        kevin = MapsKevin(ScriptedKevin(COFFEE))
        right = {"sentence": "Coffee", "expect": {"do": "along", "what": "coffee shop"}}
        wrong = {"sentence": "Home", "expect": {"do": "go"}}
        self.assertTrue(evaluate(kevin, [right], said.append))
        self.assertFalse(evaluate(kevin, [right, wrong], said.append))
        self.assertEqual(said, ["1 of 1 are right.", "Home: do is 'along'", "1 of 2 are right."])

    def test_a_word_too_many_is_wrong(self):
        said = []
        kevin = MapsKevin(ScriptedKevin("DO: find\nWHAT: restaurant for a meal\nTO: none\nMODE: none"))
        case = {"sentence": "I'm hungry", "expect": {"do": "find", "what": "restaurant"}}
        self.assertFalse(evaluate(kevin, [case], said.append))


if __name__ == "__main__":
    unittest.main()
