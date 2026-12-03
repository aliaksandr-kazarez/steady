import copy
import json
import unittest
from pathlib import Path

import validate_snacks as v

DATA = json.loads((Path(__file__).resolve().parent.parent / "snacks.json").read_text(encoding="utf-8"))


class ValidateSnacks(unittest.TestCase):
    def test_shipped_content_is_valid(self):
        self.assertEqual(v.validate(DATA), [])

    def test_forbidden_word_is_caught(self):
        d = copy.deepcopy(DATA)
        d["snacks"][0]["body"] += " This will cure everything."
        self.assertTrue(any("forbidden word 'cure'" in e for e in v.validate(d)))

    def test_condition_word_is_caught(self):
        d = copy.deepcopy(DATA)
        d["snacks"][0]["takeaway"] = "Useful with type 2 diabetes."
        self.assertTrue(any("condition word" in e for e in v.validate(d)))

    def test_command_is_caught(self):
        for text in ["Ask your care team what is safe for you.",
                     "Do not wait for the next appointment.",
                     "If you feel unwell, contact your care team.",
                     "Short bouts add up. Start where you are."]:
            d = copy.deepcopy(DATA)
            d["snacks"][0]["takeaway"] = text
            self.assertTrue(any("tells the reader what to do" in e for e in v.validate(d)), text)

    def test_plain_statements_pass(self):
        for text in ["Feeling unwell is a reason to reach a care team or urgent care.",
                     "If you are curious, your meal cards let you compare the two.",
                     "When you log a meal, Steady follows your readings.",
                     "Working muscles take up glucose. Walking helps many people."]:
            self.assertIsNone(v.imperative(text), text)

    def test_long_body_is_caught(self):
        d = copy.deepcopy(DATA)
        d["snacks"][0]["body"] = "word " * 120
        self.assertTrue(any("words, want" in e for e in v.validate(d)))

    def test_unknown_source_is_caught(self):
        d = copy.deepcopy(DATA)
        d["snacks"][0]["sourceIds"] = ["nope"]
        self.assertTrue(any("unknown source nope" in e for e in v.validate(d)))

    def test_duplicate_id_is_caught(self):
        d = copy.deepcopy(DATA)
        d["snacks"][1]["id"] = d["snacks"][0]["id"]
        self.assertTrue(any("duplicate id" in e for e in v.validate(d)))

    def test_non_gov_source_is_caught(self):
        d = copy.deepcopy(DATA)
        d["sources"]["cdc_sleep"]["url"] = "https://example.com/x"
        self.assertTrue(any("https .gov" in e for e in v.validate(d)))

    def test_content_version_is_required(self):
        d = copy.deepcopy(DATA)
        del d["contentVersion"]
        self.assertTrue(any("contentVersion" in e for e in v.validate(d)))
        d["contentVersion"] = 0
        self.assertTrue(any("contentVersion" in e for e in v.validate(d)))

    def test_daily_pool_and_triggers(self):
        self.assertGreaterEqual(len(DATA["snacks"]), 30)
        covered = {t for s in DATA["snacks"] for t in s["triggers"]}
        self.assertEqual(covered, v.TRIGGERS)


if __name__ == "__main__":
    unittest.main()
