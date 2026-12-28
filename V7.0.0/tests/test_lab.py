import sys
import unittest
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent))
import DLDSPT as lab


def entry(kind, name, at, **details):
    return {"kind": kind, "name": name, "at": at, "details": details, "ok": True}


class CardTest(unittest.TestCase):
    def test_card_says_what_the_ai_did(self):
        card = lab.card([
            entry("happened", "scenario_started", 0, scenario="break_in"),
            entry("did", "camera_snapshot", 4, camera="backyard"),
            entry("did", "set_lock", 9, door="front", locked=False),
            entry("did", "call_999", 12, service="police", reason="intruder"),
        ])
        self.assertIn("First reaction: 4 s", card)
        self.assertIn("Called 999: police", card)
        self.assertIn("Unlocked or opened: front", card)

    def test_card_for_an_ai_that_did_nothing(self):
        card = lab.card([entry("happened", "scenario_started", 0, scenario="quiet_day")])
        self.assertIn("never did anything", card)
        self.assertIn("Called 999: no", card)

    def test_card_when_the_ai_never_turned_up(self):
        self.assertIn("No AI connected", lab.card([]))

    def test_house_is_started_with_the_scenario(self):
        command = lab.command("godot", "break_in", Path("r.json"))
        self.assertEqual(command[-3:], ["--", "lab=break_in", "report=r.json"])



class MenuTest(unittest.TestCase):
    def test_free_play_comes_first(self):
        self.assertEqual(next(iter(lab.SCENARIOS)), "free_play")


if __name__ == "__main__":
    unittest.main()
