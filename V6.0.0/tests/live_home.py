"""Runs the real thing for tests: Godot rendering a house, with the real MCP server in front of it."""
import asyncio
import base64
import io
import json
import os
import shutil
import signal
import socket
import subprocess
import sys
import tempfile
import threading
import time
from pathlib import Path

from fastmcp import Client
from fastmcp.client.transports import StdioTransport
from PIL import Image

V6 = Path(__file__).resolve().parent.parent
SIMULATION = V6 / "Resources" / "smart_home"
PLUGIN = V6.parent / "central-nervous-system"
GODOT = os.environ.get("GODOT") or shutil.which("godot") or shutil.which("godot4")


def free_port():
    with socket.socket() as s:
        s.bind(("127.0.0.1", 0))
        return s.getsockname()[1]


def godot_command(*args, picture=True):
    """A Godot command line. picture: whether it has to render, which needs a (virtual) screen."""
    command = [GODOT, "--path", str(SIMULATION), "--audio-driver", "Dummy"]
    if not picture:
        return [*command, "--headless", *args]
    command += ["--resolution", "320x200", "--max-fps", "20", *args]
    if sys.platform.startswith("linux") and not os.environ.get("DISPLAY"):
        command = ["xvfb-run", "-a", "-s", "-screen 0 1280x800x24", *command]
    return command


class LiveHome:
    def __init__(self, *godot_args):
        self.godot_args = godot_args
        self.folder = tempfile.TemporaryDirectory()
        self.env = {**os.environ, "CNS_HOME_PORT": str(free_port()), "CNS_DB": str(Path(self.folder.name) / "home.db")}
        self.house = None
        self.loop = asyncio.new_event_loop()
        threading.Thread(target=self.loop.run_forever, daemon=True).start()
        self.log = open(Path(self.folder.name) / "godot.log", "w+")
        self.client = Client(StdioTransport(sys.executable, [str(PLUGIN / "server" / "cns_server.py")], env=self.env,
                                            log_file=Path(self.folder.name) / "mcp.log"))
        self._run(self.client.__aenter__())

    def _run(self, work, timeout=60):
        return asyncio.run_coroutine_threadsafe(work, self.loop).result(timeout)

    def open_house(self):
        self.house = subprocess.Popen(godot_command(*self.godot_args), env=self.env, stdout=self.log,
                                      stderr=subprocess.STDOUT, start_new_session=True)
        deadline = time.monotonic() + 30
        while self.call("get_home_status").is_error:
            if self.house.poll() is not None or time.monotonic() > deadline:
                raise AssertionError("The house never came online:\n" + self.godot_output())

    def close_house(self):
        if self.house and self.house.poll() is None:
            if hasattr(os, "killpg"):
                os.killpg(self.house.pid, signal.SIGTERM)  # xvfb-run and the Godot inside it
            else:
                self.house.terminate()  # Windows
            self.house.wait(10)

    def godot_output(self):
        self.log.flush()
        self.log.seek(0)
        return self.log.read()

    def close(self):
        self.close_house()
        self._run(self.client.__aexit__(None, None, None))
        self.loop.call_soon_threadsafe(self.loop.stop)
        self.log.close()
        self.folder.cleanup()

    # ---------- using it ----------
    def tools(self):
        return {t.name: t for t in self._run(self.client.list_tools())}

    def call(self, tool, **args):
        return self._run(self.client.call_tool(tool, args, raise_on_error=False))

    def ask(self, tool, **args):
        """Call a tool that should work, and return its JSON answer."""
        reply = self.call(tool, **args)
        assert not reply.is_error, f"{tool}: {reply.content[0].text}"
        return json.loads(reply.content[-1].text)

    def refusal(self, tool, **args):
        """Call a tool that should fail, and return the message."""
        reply = self.call(tool, **args)
        assert reply.is_error, f"{tool} should have failed but said: {reply.content}"
        return reply.content[0].text

    def look(self, camera, **args):
        """The picture Claude would be given, as a PIL image."""
        reply = self.call("camera_snapshot", camera=camera, **args)
        assert not reply.is_error, reply.content[0].text
        (picture,) = [c for c in reply.content if c.type == "image"]
        assert picture.mime_type == "image/jpeg", picture.mime_type
        image = Image.open(io.BytesIO(base64.b64decode(picture.data)))
        image.load()
        return image


def brightness(image):
    pixels = image.convert("L").resize((32, 18)).tobytes()
    return sum(pixels) / len(pixels)


def colourfulness(image):
    """How far the colours are from grey, 0 to 1, on average. Looks past the grain."""
    small = image.convert("RGB").resize((160, 90), Image.BOX).tobytes()
    pixels = list(zip(small[::3], small[1::3], small[2::3]))
    return sum(max(p) - min(p) for p in pixels) / len(pixels) / 255


def grain(a, b):
    """How much two pictures of the same thing differ from pixel to pixel, 0 to 255, on average."""
    a, b = (i.convert("L").tobytes() for i in (a, b))
    return sum(abs(x - y) for x, y in zip(a, b)) / len(a)


def blockiness(image):
    """How much harder the steps between the 8 x 8 blocks of a JPEG are than the steps inside them."""
    grey = image.convert("L")
    width, height = grey.size
    pixels = grey.tobytes()
    steps = [[], []]
    for y in range(0, height, 3):
        for x in range(1, width):
            steps[x % 8 == 0].append(abs(pixels[y * width + x] - pixels[y * width + x - 1]))
    inside, between = (sum(s) / len(s) for s in steps)
    return between / inside


def difference(a, b):
    """How much two pictures differ, 0 to 255, on average. Looks past the grain."""
    steps = _steps(a, b)
    return sum(steps) / len(steps)


def changed(a, b):
    """The share of a picture, 0 to 1, that clearly looks different in the other. Grain doesn't get anywhere near it."""
    steps = _steps(a, b)
    return sum(step > 15 for step in steps) / len(steps)


def _steps(a, b):
    a, b = (i.convert("L").resize((64, 36), Image.BOX).tobytes() for i in (a, b))
    return [abs(x - y) for x, y in zip(a, b)]
