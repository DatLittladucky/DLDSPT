"""The complete house, the way Claude gets it: real pictures and real events through the real MCP server."""
import time
import unittest
from concurrent.futures import ThreadPoolExecutor

from tests.live_home import GODOT, LiveHome, blockiness, brightness, colourfulness, difference

CAMERAS = ["porch", "hall", "living_room", "kitchen", "bedroom", "office", "backyard"]
NIGHT = "hour=23"
NOON = "hour=12"


def blown_out(picture):
    """The share of a picture that is nothing but white, or what these cameras make of white."""
    pixels = picture.convert("L").tobytes()
    return sum(value >= 222 for value in pixels) / len(pixels)


def changed(before, after):
    """The share of a picture that clearly differs."""
    a, b = (p.convert("L").resize((128, 72)).tobytes() for p in (before, after))
    return sum(abs(x - y) > 15 for x, y in zip(a, b)) / len(a)


def staged(*how):
    return LiveHome("res://tests/staged.tscn", "--", *how)


@unittest.skipUnless(GODOT, "Godot isn't installed (put it on PATH or set GODOT)")
class AtNoonTest(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.home = staged(NOON, "empty")
        cls.addClassCleanup(cls.home.close)
        cls.home.open_house()

    def test_every_camera_shows_something_else(self):
        pictures = {camera: self.home.look(camera) for camera in CAMERAS}
        for camera in CAMERAS:
            for other in CAMERAS:
                if camera < other:
                    with self.subTest(f"{camera} and {other}"):
                        self.assertGreater(difference(pictures[camera], pictures[other]), 15)
        self.assertEqual(sorted(c["camera"] for c in self.home.ask("get_home_status")["cameras"]), sorted(CAMERAS))

    def test_daylight_does_not_wash_out_the_picture(self):
        self.home.ask("set_light", room="all", power=True, brightness=100)
        for camera in CAMERAS:
            with self.subTest(camera):
                picture = self.home.look(camera)
                self.assertLess(blown_out(picture), 0.06)
                self.assertGreater(brightness(picture), 50)

    def test_pictures_look_like_a_cheap_camera_took_them(self):
        for camera in ("kitchen", "living_room"):
            with self.subTest(camera):
                picture = self.home.look(camera)
                self.assertEqual(picture.size, (640, 360))
                self.assertGreater(blockiness(picture), 1.4, "compression should show")
                self.assertLess(colourfulness(picture), 0.12, "colours should be washed out")

    def test_camera_turns_and_zooms(self):
        ahead = self.home.look("living_room")
        self.assertEqual(self.home.ask("move_camera", camera="living_room", pan=25, tilt=-30, zoom=2.5)["zoom"], 2.5)
        self.assertGreater(difference(ahead, self.home.look("living_room")), 12)
        self.home.ask("move_camera", camera="living_room", pan=0, tilt=-25, zoom=1)
        self.assertLess(difference(ahead, self.home.look("living_room")), 8)

    def test_slow_command_does_not_hold_up_the_others(self):
        self.home.ask("roomba_clean", roomba="rosie", room="living_room")
        with ThreadPoolExecutor() as pool:
            waiting = pool.submit(self.home.ask, "roomba_wait", roomba="rosie", seconds=45)
            for power in (False, True):
                self.home.ask("set_light", room="office", power=power)
                self.home.look("office")
            self.assertFalse(waiting.done(), "the wait should still be going on")
            self.assertEqual(waiting.result()["state"], "cleaning")
        self.home.ask("roomba_dock", roomba="rosie")


@unittest.skipUnless(GODOT, "Godot isn't installed (put it on PATH or set GODOT)")
class DoorstepTest(unittest.TestCase):
    def watch(self, trouble, event, camera, share, *how):
        """Wait for something to happen, and make sure somebody who is gone again later filled at least this
        share of the picture."""
        home = staged(*how, "empty", "speed=3", "trouble=" + trouble)
        self.addCleanup(home.close)
        home.open_house()
        deadline = time.monotonic() + 180  # a machine without a graphics card takes seconds per picture
        while not (found := home.ask("wait_for_events", seconds=20, events=[event])["events"]):
            self.assertLess(time.monotonic(), deadline, f"no {event}")
        during = before = home.look(camera)
        while True:
            now = home.look(camera)
            if changed(before, now) < 0.003 and changed(during, now) > share:
                return home, found
            self.assertLess(time.monotonic(), deadline, f"only {changed(during, now):.3f} of the picture changed")
            before = now
            time.sleep(1)

    def test_whoever_rings_is_in_the_porch_picture(self):
        _, (bell,) = self.watch("delivery", "doorbell", "porch", 0.025, NOON)
        self.assertEqual(bell["data"]["door"], "front")

    def test_whoever_tries_the_back_door_is_in_the_backyard_picture(self):
        home, found = self.watch("burglar", "lock_tampered", "backyard", 0.01, NIGHT)
        self.assertEqual(found[0]["data"]["door"], "back")
        rooms = {e["data"]["room"] for e in home.ask("get_history", event="motion_detected", limit=50)["events"]}
        self.assertIn("backyard", rooms)
        self.assertFalse(rooms - {"backyard", "porch"}, "the locks should have held")

    def test_smoke_can_be_seen(self):
        home = staged(NOON, "empty", "trouble=smoke")
        self.addCleanup(home.close)
        home.open_house()
        home.ask("set_light", room="kitchen", power=True, brightness=100)
        clear = home.look("kitchen")
        self.assertTrue(home.ask("wait_for_events", seconds=40, events=["smoke_alarm"])["events"])
        smoky = home.look("kitchen")
        self.assertLess(blown_out(smoky), 0.06)
        self.assertGreater(changed(clear, smoky), 0.3)


@unittest.skipUnless(GODOT, "Godot isn't installed (put it on PATH or set GODOT)")
class ClosingAndReopeningTest(unittest.TestCase):
    def test_house_comes_back_the_way_it_was(self):
        home = staged(NIGHT, "empty")
        self.addCleanup(home.close)
        home.open_house()
        home.ask("set_light", room="office", light="desk", power=True, brightness=35)
        home.ask("set_lock", door="back", locked=False)
        home.ask("set_thermostat", target_f=64)
        home.close_house()
        deadline = time.monotonic() + 10
        while "offline" not in home.refusal("get_home_status"):
            self.assertLess(time.monotonic(), deadline)
        home.open_house()
        status = home.ask("get_home_status")
        desk = next(light for light in status["lights"] if light["light"] == "desk")
        self.assertEqual((desk["power"], desk["brightness"]), (True, 35))
        self.assertFalse(next(door for door in status["doors"] if door["door"] == "back")["locked"])
        self.assertEqual(status["thermostat"]["target_f"], 64)


if __name__ == "__main__":
    unittest.main()
