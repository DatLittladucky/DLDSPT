"""Run from the V6.0.0 folder: python -m unittest discover tests"""
import json
import os
import socket
import subprocess
import sys
import unittest

V6 = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
sys.path.insert(0, os.path.join(V6, "Resources"))
from smart_home.hub import Hub  # noqa: E402
from smart_home.sim import DOCK, ROOMS, Home, HomeError, cells  # noqa: E402

MCP = os.path.join(os.path.dirname(V6), "central-nervous-system", "server", "home_mcp.py")


def run(home, seconds, until=None):
    for _ in range(int(seconds * 10)):
        home.tick(0.1)
        if until and until():
            return


class SimTest(unittest.TestCase):
    def setUp(self):
        self.h = Home(seed=1)
        self.h.socks.clear()

    def test_cleans_a_room_then_docks(self):
        self.h.roomba_clean("bedroom")
        run(self.h, 120, lambda: self.h.state == "docked")
        self.assertEqual(self.h.state, "docked")
        self.assertFalse(self.h.dirt & cells(ROOMS["bedroom"]))
        self.assertEqual(self.h.roomba_status()["job_progress_percent"], 100)

    def test_whole_home_with_an_almost_flat_battery_recharges_and_finishes(self):
        self.h.dirt = set(sorted(self.h.floor)[:5])
        self.h.battery = 40
        self.h.roomba_clean("all")
        run(self.h, 60, lambda: self.h.paused)
        self.assertTrue(self.h.paused)
        run(self.h, 900, lambda: self.h.state == "docked" and not self.h.paused)
        self.assertFalse(self.h.todo)
        self.assertGreater(self.h.battery, 0)

    def test_sock_jams_until_a_person_frees_it(self):
        self.h.socks.add((5, 5))
        self.h.roomba_clean("bedroom")
        run(self.h, 120, lambda: self.h.state == "stuck")
        self.assertIn("bedroom", self.h.error)
        with self.assertRaises(HomeError):
            self.h.roomba_dock()
        self.h.service_roomba()
        run(self.h, 120, lambda: self.h.state == "docked")
        self.assertFalse(self.h.todo)

    def test_full_bin_stops_the_job(self):
        self.h.dirt = cells(ROOMS["bedroom"]) & self.h.floor
        self.h.roomba_clean("bedroom")
        run(self.h, 200, lambda: self.h.state == "docked")
        self.assertIn("Bin full", self.h.error)
        with self.assertRaises(HomeError):
            self.h.roomba_clean("bedroom")
        self.h.service_roomba()
        self.h.roomba_clean("bedroom")

    def test_go_to_and_stop(self):
        self.h.roomba_go_to("kitchen")
        run(self.h, 60, lambda: self.h.state == "idle")
        self.assertEqual(self.h.room_at(self.h.pos), "kitchen")
        self.h.roomba_clean("all")
        run(self.h, 1)
        self.h.roomba_stop()
        where = self.h.pos
        run(self.h, 2)
        self.assertEqual(self.h.pos, where)
        self.assertNotEqual(where, DOCK)

    def test_open_door_wont_lock_and_locked_door_wont_open(self):
        self.assertTrue(self.h.toggle_door("front"))
        with self.assertRaises(HomeError):
            self.h.set_lock("front", True)
        self.h.toggle_door("front")
        self.h.set_lock("front", True)
        self.assertFalse(self.h.toggle_door("front"))

    def test_temperature_drifts(self):
        self.h.set_thermostat(target_f=75)
        run(self.h, 1)
        self.assertLess(self.h.temp, 69)
        run(self.h, 200)
        self.assertAlmostEqual(self.h.temp, 75, delta=0.5)

    def test_motion_expires(self):
        self.h.walk_in((5, 5))
        self.assertTrue(self.h.get_sensors()["motion"]["bedroom"])
        run(self.h, 31)
        self.assertFalse(self.h.get_sensors()["motion"]["bedroom"])

    def test_bad_input_is_refused(self):
        for name, args in [("set_light", {"room": "attic", "on": True}), ("set_light", {"room": "hall", "on": 1}),
                           ("set_thermostat", {"target_f": 500}), ("service_roomba", {}),
                           ("roomba_clean", {"nope": 1})]:
            with self.subTest(name=name, args=args), self.assertRaises(HomeError):
                self.h.command(name, args)


class McpTest(unittest.TestCase):
    def setUp(self):
        self.home = Home(seed=1)
        self.hub = Hub(self.home, port=0)
        self.hub.start()
        self.port = self.hub.server_address[1]

    def tearDown(self):
        if self.hub:
            self.hub.stop()

    def mcp(self, *messages):
        out = subprocess.run([sys.executable, MCP], input="\n".join(map(json.dumps, messages)) + "\n",
                             capture_output=True, text=True, timeout=30,
                             env={**os.environ, "CNS_HOME_PORT": str(self.port)})
        self.assertEqual(out.stderr, "")
        return [json.loads(line) for line in out.stdout.splitlines()]

    def call(self, name, **args):
        return self.mcp({"jsonrpc": "2.0", "id": 1, "method": "tools/call",
                         "params": {"name": name, "arguments": args}})[0]["result"]

    def test_handshake_and_tools_match_the_house(self):
        replies = self.mcp({"jsonrpc": "2.0", "id": 1, "method": "initialize", "params": {}},
                           {"jsonrpc": "2.0", "method": "notifications/initialized"},
                           {"jsonrpc": "2.0", "id": 2, "method": "tools/list"})
        self.assertEqual(len(replies), 2)
        names = {t["name"] for t in replies[1]["result"]["tools"]}
        self.assertEqual(names - {"roomba_wait"}, set(Home.COMMANDS))

    def test_call_changes_the_house(self):
        self.assertFalse(self.call("set_lock", door="front", locked=True)["isError"])
        self.assertTrue(self.home.doors["front"]["locked"])

    def test_refusal_and_closed_house_are_errors(self):
        self.home.toggle_door("front")
        reply = self.call("set_lock", door="front", locked=True)
        self.assertTrue(reply["isError"])
        self.assertIn("open", reply["content"][0]["text"])
        self.hub.stop()
        self.hub = None
        reply = self.call("home_status")
        self.assertTrue(reply["isError"])
        self.assertIn("DLDSPT", reply["content"][0]["text"])

    def test_browser_request_is_dropped(self):
        with socket.create_connection(("127.0.0.1", self.port), timeout=5) as s:
            s.sendall(b'POST / HTTP/1.1\r\n\r\n{"command":"set_lock","args":{"door":"back","locked":false}}\n')
            try:
                self.assertEqual(s.recv(100), b"")
            except ConnectionResetError:
                pass
        self.assertTrue(self.home.doors["back"]["locked"])


if __name__ == "__main__":
    unittest.main()
