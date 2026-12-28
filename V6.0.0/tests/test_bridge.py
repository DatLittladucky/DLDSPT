"""The bridge, tested against a stand-in house that speaks the real protocol over a real socket."""
import asyncio
import json
import logging
import os
import socket
import struct
import sys
import tempfile
import unittest
from pathlib import Path

from websockets.asyncio.client import connect
from websockets.exceptions import ConnectionClosed, InvalidStatus

sys.path.insert(0, str(Path(__file__).resolve().parents[2] / "central-nervous-system" / "server"))
from bridge import Bridge, HomeError, Picture  # noqa: E402
from store import Store  # noqa: E402

logging.getLogger("cns.bridge").setLevel(logging.CRITICAL)  # the tests cause plenty of warnings on purpose


class House:
    """Connects like Godot does and answers however the test says."""

    def __init__(self, ws):
        self.ws = ws

    @classmethod
    async def join(cls, port, untouched=False):
        ws = await connect(f"ws://127.0.0.1:{port}")
        await ws.send(json.dumps({"type": "hello", "protocol": 1, "untouched": untouched}))
        house = cls(ws)
        house.welcome = json.loads(await ws.recv())
        return house

    async def next_command(self):
        return json.loads(await asyncio.wait_for(self.ws.recv(), 2))

    async def answer(self, command, **result):
        await self.ws.send(json.dumps({"type": "result", "id": command["id"], "ok": True, "result": result}))

    async def refuse(self, command, why):
        await self.ws.send(json.dumps({"type": "result", "id": command["id"], "ok": False, "error": why}))

    async def send_picture(self, command, jpeg, **info):
        header = json.dumps({"id": command["id"], "ok": True, "result": info}).encode()
        await self.ws.send(struct.pack(">I", len(header)) + header + jpeg)

    async def report(self, event, alert=False, **data):
        await self.ws.send(json.dumps({"type": "event", "event": event, "alert": alert,
                                       "time": "2026-12-28 21:00:00", "data": data}))


class BridgeTest(unittest.IsolatedAsyncioTestCase):
    async def asyncSetUp(self):
        self.store = Store(":memory:")
        self.bridge = Bridge(self.store, port=0, timeout=0.5, grace=0.2)
        await self.bridge.start()

    async def asyncTearDown(self):
        await self.bridge.stop()
        self.store.close()

    async def test_command_reaches_the_house_and_its_answer_comes_back(self):
        house = await House.join(self.bridge.port)
        asking = asyncio.create_task(self.bridge.request("set_light", room="kitchen", power=True, brightness=80))
        command = await house.next_command()
        self.assertEqual({k: v for k, v in command.items() if k != "id"},
                         {"action": "set_light", "room": "kitchen", "power": True, "brightness": 80})
        await house.answer(command, room="kitchen", power=True, brightness=80)
        self.assertEqual(await asking, {"room": "kitchen", "power": True, "brightness": 80})

    async def test_answers_can_arrive_in_any_order(self):
        house = await House.join(self.bridge.port)
        first = asyncio.create_task(self.bridge.request("set_door", door="front"))
        one = await house.next_command()
        second = asyncio.create_task(self.bridge.request("set_light", room="office"))
        two = await house.next_command()
        self.assertNotEqual(one["id"], two["id"])
        await house.answer(two, which="second")
        self.assertEqual(await second, {"which": "second"})
        self.assertFalse(first.done())
        await house.answer(one, which="first")
        self.assertEqual(await first, {"which": "first"})

    async def test_silent_house_times_out(self):
        house = await House.join(self.bridge.port)
        with self.assertRaisesRegex(HomeError, "set_light.*respond"):
            await self.bridge.request("set_light", room="kitchen")
        # A late answer must not disturb the next command.
        late = await house.next_command()
        await house.answer(late, late=True)
        asking = asyncio.create_task(self.bridge.request("home_status"))
        await house.answer(await house.next_command(), fine=True)
        self.assertEqual(await asking, {"fine": True})

    async def test_losing_the_house_fails_waiting_commands_at_once(self):
        self.bridge.timeout = 30
        house = await House.join(self.bridge.port)
        asking = asyncio.create_task(self.bridge.request("set_door", door="front"))
        await house.next_command()
        await house.ws.close()
        with self.assertRaisesRegex(HomeError, "connection"):
            await asyncio.wait_for(asking, 2)

    async def test_command_waits_for_a_house_that_is_reconnecting(self):
        self.bridge.grace = 5
        first = await House.join(self.bridge.port)
        await first.ws.close()
        asking = asyncio.create_task(self.bridge.request("home_status"))
        await asyncio.sleep(0.1)
        house = await House.join(self.bridge.port)
        await house.answer(await house.next_command(), back=True)
        self.assertEqual(await asking, {"back": True})

    async def test_no_house_is_reported_as_offline(self):
        with self.assertRaisesRegex(HomeError, "offline"):
            await self.bridge.request("home_status")

    async def test_refusal_becomes_an_error(self):
        house = await House.join(self.bridge.port)
        asking = asyncio.create_task(self.bridge.request("set_lock", door="front", locked=True))
        await house.refuse(await house.next_command(), "The front door is open.")
        with self.assertRaisesRegex(HomeError, "The front door is open."):
            await asking

    async def test_binary_message_becomes_a_picture(self):
        house = await House.join(self.bridge.port)
        asking = asyncio.create_task(self.bridge.request("camera_snapshot", camera="kitchen"))
        jpeg = b"\xff\xd8" + bytes(range(256)) * 4000 + b"\xff\xd9"
        await house.send_picture(await house.next_command(), jpeg, camera="kitchen", zoom=2)
        picture = await asking
        self.assertIsInstance(picture, Picture)
        self.assertEqual(picture.jpeg, jpeg)
        self.assertEqual(picture.info, {"camera": "kitchen", "zoom": 2})

    async def test_events_are_stored(self):
        house = await House.join(self.bridge.port)
        await house.report("motion_detected", room="hall")
        await self.bridge.wait_for_events(1)
        stored = self.store.events(limit=5)
        self.assertEqual([(e["event"], e["data"], e["time"]) for e in stored],
                         [("motion_detected", {"room": "hall"}, "2026-12-28 21:00:00")])

    async def test_waiting_for_an_event_ends_when_it_happens(self):
        house = await House.join(self.bridge.port)
        waiting = asyncio.create_task(self.bridge.wait_for_events(10, kinds=["doorbell"]))
        await asyncio.sleep(0.05)
        await house.report("motion_detected", room="hall")
        await asyncio.sleep(0.05)
        self.assertFalse(waiting.done())
        await house.report("doorbell", door="front")
        events = await asyncio.wait_for(waiting, 2)
        self.assertEqual([e["event"] for e in events], ["doorbell"])

    async def test_event_from_before_the_wait_is_not_missed_or_repeated(self):
        house = await House.join(self.bridge.port)
        await house.report("doorbell", door="front")
        await asyncio.sleep(0.1)
        self.assertEqual(len(await self.bridge.wait_for_events(0.1)), 1)
        self.assertEqual(await self.bridge.wait_for_events(0.1), [])

    async def test_waiting_ignores_what_the_app_itself_did(self):
        house = await House.join(self.bridge.port)
        await house.report("door_opened", door="front", by="app")
        self.assertEqual(await self.bridge.wait_for_events(0.2), [])

    async def test_alerts_are_handed_over_once(self):
        house = await House.join(self.bridge.port)
        await house.report("motion_detected", room="hall")
        await house.report("smoke_alarm", alert=True, room="kitchen")
        await asyncio.sleep(0.1)
        self.assertEqual([a["event"] for a in self.bridge.take_alerts()], ["smoke_alarm"])
        self.assertEqual(self.bridge.take_alerts(), [])

    async def test_web_page_cannot_connect(self):
        with self.assertRaises(InvalidStatus):
            await connect(f"ws://127.0.0.1:{self.bridge.port}", origin="https://example.com")

    async def test_second_house_is_turned_away(self):
        await House.join(self.bridge.port)
        with self.assertRaises(ConnectionClosed):
            await House.join(self.bridge.port)

    async def test_garbage_is_ignored(self):
        house = await House.join(self.bridge.port)
        for junk in ("not json", "[1, 2]", '{"type": "result"}', b"\x00", b"\x00\x00\xff\xffshort", '{"type": "event"}'):
            await house.ws.send(junk)
        asking = asyncio.create_task(self.bridge.request("home_status"))
        await house.answer(await house.next_command(), alive=True)
        self.assertEqual(await asking, {"alive": True})

    async def test_saved_state_goes_back_to_an_untouched_house_only(self):
        house = await House.join(self.bridge.port, untouched=True)
        self.assertIsNone(house.welcome["restore"])
        await house.ws.send(json.dumps({"type": "state", "state": {"target_f": 66}}))
        await asyncio.sleep(0.1)
        await house.ws.close()
        await asyncio.sleep(0.1)
        busy = await House.join(self.bridge.port, untouched=False)
        self.assertIsNone(busy.welcome["restore"])
        await busy.ws.close()
        await asyncio.sleep(0.1)
        fresh = await House.join(self.bridge.port, untouched=True)
        self.assertEqual(fresh.welcome["restore"], {"target_f": 66})

    async def test_commands_and_their_results_are_logged(self):
        house = await House.join(self.bridge.port)
        asking = asyncio.create_task(self.bridge.request("set_lock", door="back", locked=True))
        await house.refuse(await house.next_command(), "Jammed.")
        with self.assertRaises(HomeError):
            await asking
        (entry,) = self.store.commands(limit=5)
        self.assertEqual((entry["action"], entry["args"], entry["ok"], entry["error"]),
                         ("set_lock", {"door": "back", "locked": True}, False, "Jammed."))


class PortTest(unittest.IsolatedAsyncioTestCase):
    async def test_takes_over_the_port_once_it_is_free(self):
        holder = socket.socket()
        holder.bind(("127.0.0.1", 0))
        holder.listen()
        port = holder.getsockname()[1]
        store = Store(":memory:")
        bridge = Bridge(store, port=port, timeout=0.5, grace=0.1, retry=0.05)
        await bridge.start()
        try:
            with self.assertRaisesRegex(HomeError, f"port {port}"):
                await bridge.request("home_status")
            holder.close()
            await asyncio.sleep(0.3)
            house = await House.join(port)
            asking = asyncio.create_task(bridge.request("home_status"))
            await house.answer(await house.next_command(), ok=1)
            self.assertEqual(await asking, {"ok": 1})
        finally:
            await bridge.stop()
            store.close()


class StoreTest(unittest.TestCase):
    def setUp(self):
        self.folder = tempfile.TemporaryDirectory()
        self.path = os.path.join(self.folder.name, "deeper", "home.db")

    def tearDown(self):
        self.folder.cleanup()

    def test_history_and_state_survive_reopening(self):
        store = Store(self.path)
        store.add_event("doorbell", {"door": "front"}, "2026-12-28 21:00:00")
        store.save("house", {"target_f": 70})
        store.close()
        store = Store(self.path)
        self.assertEqual(store.events(limit=1)[0]["event"], "doorbell")
        self.assertEqual(store.load("house"), {"target_f": 70})
        self.assertIsNone(store.load("nothing"))
        store.close()

    def test_events_can_be_filtered_and_come_oldest_first(self):
        store = Store(self.path)
        for n, (kind, room) in enumerate([("motion_detected", "hall"), ("doorbell", None),
                                          ("motion_detected", "kitchen"), ("motion_detected", "hall")]):
            store.add_event(kind, {"room": room, "n": n}, "t")
        self.assertEqual([e["data"]["n"] for e in store.events(limit=2)], [2, 3])
        self.assertEqual([e["data"]["n"] for e in store.events(limit=9, kind="motion_detected", room="hall")], [0, 3])
        store.close()

    def test_old_events_are_dropped(self):
        store = Store(self.path, keep=10)
        for n in range(25):
            store.add_event("tick", {"n": n}, "t")
        self.assertEqual([e["data"]["n"] for e in store.events(limit=100)], list(range(15, 25)))
        store.close()


if __name__ == "__main__":
    unittest.main()
