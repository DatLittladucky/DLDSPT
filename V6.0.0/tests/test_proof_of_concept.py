"""One furnished room, one light, one door and one camera, driven the way Claude drives them."""
import unittest

from tests.live_home import GODOT, LiveHome, brightness, changed, grain


@unittest.skipUnless(GODOT, "Godot isn't installed (put it on PATH or set GODOT)")
class ProofOfConceptTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.home = LiveHome("res://scenes/proof_of_concept.tscn")
        cls.addClassCleanup(cls.home.close)
        cls.home.open_house()

    def test_status_describes_what_is_in_the_scene(self):
        status = self.home.ask("get_home_status")
        self.assertEqual([light["room"] for light in status["lights"]], ["kitchen"])
        self.assertEqual([door["door"] for door in status["doors"]], ["back"])
        self.assertEqual([camera["camera"] for camera in status["cameras"]], ["kitchen"])

    def test_light_changes_what_the_camera_sees(self):
        self.home.ask("set_light", room="kitchen", power=False)
        dark = self.home.look("kitchen", night_vision="off")
        answer = self.home.ask("set_light", room="kitchen", power=True, brightness=100)
        self.assertEqual((answer["lights"][0]["power"], answer["lights"][0]["brightness"]), (True, 100))
        bright = self.home.look("kitchen", night_vision="off")
        self.home.ask("set_light", room="kitchen", brightness=20)
        dim = self.home.look("kitchen", night_vision="off")
        self.assertGreater(brightness(bright), brightness(dim) + 10)
        self.assertGreater(brightness(dim), brightness(dark) + 3)

    def test_door_really_swings_open(self):
        self.home.ask("set_light", room="kitchen", power=True, brightness=100)
        self.assertFalse(self.home.ask("set_door", door="back", open=False)["open"])
        shut = self.home.look("kitchen", night_vision="off")
        again = self.home.look("kitchen", night_vision="off")
        self.assertTrue(self.home.ask("set_door", door="back", open=True)["open"])
        opened = self.home.look("kitchen", night_vision="off")
        self.assertLess(changed(shut, again), 0.002)
        self.assertGreater(changed(shut, opened), 0.02)
        self.assertTrue(self.home.ask("get_home_status")["doors"][0]["open"])

    def test_camera_switches_to_infrared_by_itself_in_the_dark(self):
        self.home.ask("set_light", room="kitchen", power=True, brightness=100)
        self.assertEqual(self.home.ask("camera_snapshot", camera="kitchen")["night_vision"], "off")
        self.home.ask("set_light", room="kitchen", power=False)
        self.assertEqual(self.home.ask("camera_snapshot", camera="kitchen")["night_vision"], "on")
        plain = self.home.look("kitchen", night_vision="off")
        infrared = self.home.look("kitchen")
        # Without it the shutter stays open for as long as it can, so some of the room shows, but not much.
        self.assertGreater(brightness(infrared), brightness(plain) + 30)

    def test_dark_pictures_are_grainier(self):
        def grain_now():
            return grain(*(self.home.look("kitchen", night_vision="off") for _ in range(2)))
        self.home.ask("set_light", room="kitchen", power=True, brightness=100)
        lit = grain_now()
        self.home.ask("set_light", room="kitchen", power=False)
        self.assertGreater(grain_now(), 1.5 * lit)

    def test_picture_is_a_jpeg(self):
        picture = self.home.look("kitchen")
        self.assertEqual((picture.format, picture.size), ("JPEG", (960, 540)))

    def test_unknown_names_are_refused_with_the_real_ones(self):
        self.assertIn("kitchen", self.home.refusal("set_light", room="attic", power=True))
        self.assertIn("back", self.home.refusal("set_door", door="garage", open=True))
        self.assertIn("kitchen", self.home.refusal("camera_snapshot", camera="moon"))


if __name__ == "__main__":
    unittest.main()
