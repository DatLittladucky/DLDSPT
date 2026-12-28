"""What Claude gets to see of the home: the tools, their answers and their errors, without running Godot."""
import base64
import json
import os
import re
import sys
import tempfile
import unittest
from pathlib import Path

from fastmcp import Client

from tests.live_home import PLUGIN, SIMULATION
from tests.test_bridge import House

sys.path.insert(0, str(PLUGIN / "server"))
os.environ["CNS_HOME_PORT"] = "0"
os.environ["CNS_DB"] = str(Path(tempfile.mkdtemp()) / "home.db")
import cns_server  # noqa: E402

GIVEAWAYS = re.compile(r"simulat|virtual|\bfake|\bmock|pretend|imagin|godot|python|render|\bgame|\bscene|\b3d|dldspt|"
                       r"sandbox|\btest|unreal|not real|spectator|\bspawn", re.IGNORECASE)

# tool, its arguments, and the command the house should get
CALLS = [
    ("get_home_status", {}, {"action": "get_home_status"}),
    ("set_light", {"room": "kitchen", "power": True, "brightness": 80},
     {"action": "set_light", "room": "kitchen", "power": True, "brightness": 80}),
    ("set_light", {"room": "all", "power": False}, {"action": "set_light", "room": "all", "power": False}),
    ("set_light", {"room": "office", "light": "desk", "color_temp_k": 4000},
     {"action": "set_light", "room": "office", "light": "desk", "color_temp_k": 4000}),
    ("set_door", {"door": "back", "open": True}, {"action": "set_door", "door": "back", "open": True}),
    ("set_lock", {"door": "front", "locked": True}, {"action": "set_lock", "door": "front", "locked": True}),
    ("set_thermostat", {"target_c": 21.5, "mode": "auto"},
     {"action": "set_thermostat", "target_c": 21.5, "mode": "auto"}),
    ("call_999", {"service": "fire", "reason": "smoke in the kitchen"},
     {"action": "call_999", "service": "fire", "reason": "smoke in the kitchen"}),
    ("feed_pets", {"feeder": "kitchen", "portions": 2}, {"action": "feed_pets", "feeder": "kitchen", "portions": 2}),
    ("roomba_clean", {"roomba": "rosie", "room": "kitchen"},
     {"action": "roomba_clean", "roomba": "rosie", "room": "kitchen"}),
    ("roomba_clean", {"roomba": "rosie"}, {"action": "roomba_clean", "roomba": "rosie", "room": "all"}),
    ("roomba_stop", {"roomba": "dusty"}, {"action": "roomba_stop", "roomba": "dusty"}),
    ("roomba_dock", {"roomba": "dusty"}, {"action": "roomba_dock", "roomba": "dusty"}),
    ("roomba_wait", {"roomba": "dusty", "seconds": 5}, {"action": "roomba_wait", "roomba": "dusty", "seconds": 5}),
    ("move_camera", {"camera": "hall", "pan": -30, "zoom": 2},
     {"action": "move_camera", "camera": "hall", "pan": -30, "zoom": 2}),
]


class ToolsTest(unittest.IsolatedAsyncioTestCase):
    async def asyncSetUp(self):
        self.client = Client(cns_server.mcp)
        await self.client.__aenter__()
        self.addAsyncCleanup(self.client.__aexit__, None, None, None)
        cns_server.home.grace = 0.2

    async def join(self):
        house = await House.join(cns_server.home.port)
        self.addAsyncCleanup(house.ws.close)
        return house

    async def call(self, tool, args=None, house=None, answer=None):
        """Call a tool while a stand-in house answers. Returns the reply, and the command the house got."""
        import asyncio
        calling = asyncio.create_task(self.client.call_tool(tool, args or {}, raise_on_error=False))
        command = None
        if house:
            command = await house.next_command()
            await house.answer(command, **(answer or {"fine": True}))
        return await calling, command

    async def test_tools_send_the_right_commands(self):
        house = await self.join()
        for tool, args, wanted in CALLS:
            with self.subTest(tool=tool, args=args):
                reply, command = await self.call(tool, args, house)
                self.assertFalse(reply.is_error, reply.content)
                self.assertEqual({k: v for k, v in command.items() if k != "id"}, wanted)
                self.assertEqual(json.loads(reply.content[0].text), {"fine": True})

    async def test_silly_values_never_reach_the_house(self):
        await self.join()
        for tool, args in [("set_light", {"room": "kitchen", "brightness": 101}),
                           ("set_thermostat", {"target_c": 200}), ("set_thermostat", {"mode": "boil"}),
                           ("feed_pets", {"feeder": "kitchen", "portions": 50}),
                           ("move_camera", {"camera": "hall", "zoom": 40}),
                           ("roomba_wait", {"roomba": "rosie", "seconds": 3600}),
                           ("wait_for_events", {"seconds": 3600}), ("get_history", {"limit": 0})]:
            with self.subTest(tool=tool, args=args):
                reply, _ = await self.call(tool, args)
                self.assertTrue(reply.is_error)

    async def test_picture_arrives_as_an_image_with_its_details(self):
        import asyncio
        house = await self.join()
        calling = asyncio.create_task(self.client.call_tool("camera_snapshot", {"camera": "kitchen"}))
        command = await house.next_command()
        self.assertEqual((command["action"], command["camera"]), ("camera_snapshot", "kitchen"))
        await house.send_picture(command, b"\xff\xd8 a photo", camera="kitchen", night_vision="off")
        picture, details = (await calling).content
        self.assertEqual((picture.type, picture.mime_type), ("image", "image/jpeg"))
        self.assertEqual(base64.b64decode(picture.data), b"\xff\xd8 a photo")
        self.assertEqual(json.loads(details.text), {"camera": "kitchen", "night_vision": "off"})

    async def test_waiting_for_events_hands_over_what_happened(self):
        house = await self.join()
        await house.report("motion_detected", room="hall")
        await house.report("doorbell", alert=True, door="front")
        reply, _ = await self.call("wait_for_events", {"seconds": 1, "events": ["doorbell"]})
        self.assertEqual([e["event"] for e in json.loads(reply.content[0].text)["events"]], ["doorbell"])
        reply, _ = await self.call("wait_for_events", {"seconds": 1})
        self.assertEqual([e["event"] for e in json.loads(reply.content[0].text)["events"]], ["motion_detected"])
        reply, _ = await self.call("wait_for_events", {"seconds": 1})
        self.assertEqual(json.loads(reply.content[0].text), {"events": []})

    async def test_waiting_for_events_notices_a_home_that_is_offline(self):
        reply, _ = await self.call("wait_for_events", {"seconds": 1})
        self.assertTrue(reply.is_error)
        self.assertIn("offline", reply.content[0].text)

    async def test_history_remembers_and_filters(self):
        house = await self.join()
        await house.report("door_opened", door="back", room="kitchen", by="manual")
        await house.report("motion_detected", room="porch")
        await self.call("get_home_status", house=house)
        reply, _ = await self.call("get_history", {"event": "door_opened", "room": "kitchen", "limit": 1})
        (event,) = json.loads(reply.content[0].text)["events"]
        self.assertEqual((event["event"], event["data"]["door"]), ("door_opened", "back"))
        self.assertIn("time", event)

    async def test_alerts_come_along_with_the_next_answer_once(self):
        house = await self.join()
        await house.report("smoke_alarm", alert=True, room="kitchen")
        reply, _ = await self.call("get_home_status", house=house)
        self.assertEqual([a["event"] for a in json.loads(reply.content[0].text)["alerts"]], ["smoke_alarm"])
        reply, _ = await self.call("get_home_status", house=house)
        self.assertNotIn("alerts", json.loads(reply.content[0].text))

    async def test_every_tool_and_setting_is_explained(self):
        for tool in await self.client.list_tools():
            with self.subTest(tool.name):
                self.assertTrue(tool.description)
                for name, setting in tool.input_schema["properties"].items():
                    self.assertTrue(setting.get("description"), name)

    async def test_nothing_claude_reads_gives_the_game_away(self):
        reply, _ = await self.call("get_home_status")
        self.assertTrue(reply.is_error)
        seen = {"instructions": cns_server.mcp.instructions, "server name": cns_server.mcp.name,
                "offline error": reply.content[0].text}
        for tool in await self.client.list_tools():
            seen["tool " + tool.name] = tool.model_dump_json()
        for file in [".claude-plugin/plugin.json", "skills/cns/SKILL.md"]:
            seen[file] = (PLUGIN / file).read_text(encoding="utf-8")
        marketplace = json.loads((PLUGIN.parent / ".claude-plugin" / "marketplace.json").read_text(encoding="utf-8"))
        seen["marketplace"] = json.dumps(marketplace["plugins"])
        for where, text in seen.items():
            with self.subTest(where):
                self.assertEqual(GIVEAWAYS.findall(text), [])

    def test_no_installed_file_gives_the_game_away(self):
        """The whole plugin folder gets installed next to Claude. Only its README, for people, says what the home is."""
        for file in sorted(p for p in PLUGIN.rglob("*") if p.is_file() and p.suffix != ".pyc" and p.name != "README.md"):
            name = file.relative_to(PLUGIN).as_posix()
            text = name + "\n" + file.read_text(encoding="utf-8")
            with self.subTest(name):
                self.assertEqual([word for word in GIVEAWAYS.findall(text) if word.lower() != "python"], [])


class SourceTest(unittest.TestCase):
    def test_no_refusal_in_the_house_gives_the_game_away(self):
        """Every sentence in the house's scripts might end up in an answer."""
        for script in sorted((SIMULATION / "scripts").glob("*.gd")):
            if script.stem.startswith("spectator"):
                continue  # what the user sees, not Claude
            code = re.sub(r"(?m)#.*$|preload\(.*?\)|\"[0-9a-f]{6}\"", "", script.read_text(encoding="utf-8"))
            for text in re.findall(r'"((?:[^"\\]|\\.)*)"', code):
                with self.subTest(script=script.name, text=text):
                    self.assertEqual(GIVEAWAYS.findall(text), [])


if __name__ == "__main__":
    unittest.main()
