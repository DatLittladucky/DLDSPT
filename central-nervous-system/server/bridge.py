"""Carries commands to the house running in Godot, and brings answers, pictures and events back.

Godot owns the state of the house. Nothing here guesses at it or caches it.
"""
import asyncio
import itertools
import json
import logging
import struct
import time
from collections import deque
from dataclasses import dataclass

from websockets.asyncio.server import serve
from websockets.exceptions import ConnectionClosed

log = logging.getLogger("cns.bridge")
PROTOCOL = 1
MAX_MESSAGE = 16 * 1024 * 1024

OFFLINE = "The home hub is offline. Ask the user to start it, then try again."


class HomeError(Exception):
    """Something went wrong that the caller should be told about, in words they can use."""


@dataclass
class Picture:
    info: dict
    jpeg: bytes


class Bridge:
    def __init__(self, store, port=8765, *, timeout=10.0, grace=4.0, retry=1.0):
        """timeout: seconds to wait for an answer. grace: seconds to wait for a house that isn't
        connected yet. retry: seconds between attempts to open the port when it is taken."""
        self.store, self.port = store, port
        self.timeout, self.grace, self.retry = timeout, grace, retry
        self._ids = itertools.count(1)
        self._pending = {}
        self._house = None
        self._house_joined = asyncio.Event()
        self._news = asyncio.Condition()
        self._unseen = deque(maxlen=500)
        self._problem = None
        self._task = None

    # ---------- running ----------
    async def start(self):
        """Open the port. If it is taken, keep trying in the background."""
        opened = asyncio.Event()
        self._task = asyncio.create_task(self._run(opened))
        await opened.wait()

    async def stop(self):
        self._task.cancel()
        await asyncio.gather(self._task, return_exceptions=True)

    async def _run(self, first_try_done):
        while True:
            try:
                # Browsers always send an Origin, so only accepting "none" keeps web pages out.
                async with serve(self._talk, "127.0.0.1", self.port, origins=[None], max_size=MAX_MESSAGE,
                                 compression=None, logger=log) as server:
                    self.port = server.sockets[0].getsockname()[1]
                    self._problem = None
                    first_try_done.set()
                    await asyncio.Future()
            except OSError as e:
                self._problem = (f"The home hub can't use port {self.port}. Another Claude session is probably "
                                 "using this home already: close it, or set CNS_HOME_PORT to another port. "
                                 f"({type(e).__name__}, code {e.errno})")
                log.warning(self._problem)
            first_try_done.set()
            await asyncio.sleep(self.retry)

    # ---------- the house's side ----------
    async def _talk(self, ws):
        try:
            hello = json.loads(await asyncio.wait_for(ws.recv(), 5))
            if hello.get("type") != "hello" or hello.get("protocol") != PROTOCOL:
                raise ValueError
        except (ValueError, AttributeError, asyncio.TimeoutError):
            await ws.close(4001, f"Expected a protocol {PROTOCOL} hello")
            return
        except ConnectionClosed:
            return
        if self._house is not None:
            await ws.close(4000, "Another house is already connected")
            return
        self._house = ws
        try:
            saved = self.store.load("house") if hello.get("untouched") is True else None
            await ws.send(json.dumps({"type": "welcome", "protocol": PROTOCOL, "restore": saved}))
            self._house_joined.set()
            async for message in ws:
                try:
                    await self._receive(message)
                except (ValueError, KeyError, TypeError, AttributeError, struct.error) as e:
                    log.warning("Ignored a message the house shouldn't have sent: %r", e)
        except ConnectionClosed:
            pass
        finally:
            self._house = None
            self._house_joined.clear()
            for future in self._pending.values():
                if not future.done():
                    future.set_exception(HomeError("The connection to the home hub was lost before it answered."))

    async def _receive(self, message):
        jpeg = None
        if isinstance(message, bytes):
            # Picture: 4-byte big-endian header length, JSON header, then the JPEG itself.
            (length,) = struct.unpack_from(">I", message)
            message, jpeg = message[4:4 + length], message[4 + length:]
        message = json.loads(message)
        kind = "result" if jpeg is not None else message["type"]
        if kind == "result":
            future = self._pending.get(message["id"])
            if future is None or future.done():
                return  # answered too late: the caller has already been told
            if not message["ok"]:
                future.set_exception(HomeError(str(message["error"])))
            else:
                future.set_result(message["result"] if jpeg is None else Picture(message["result"], jpeg))
        elif kind == "event":
            event = {"time": str(message["time"]), "event": str(message["event"]), "data": dict(message["data"])}
            self.store.add_event(event["event"], event["data"], event["time"])
            if event["data"].get("by") != "app":
                self._unseen.append((bool(message.get("alert")), event))
                async with self._news:
                    self._news.notify_all()
        elif kind == "state":
            self.store.save("house", dict(message["state"]))

    # ---------- Claude's side ----------
    async def request(self, action, *, timeout=None, **args):
        """Run one command in the house and return what it answered: a dict, or a Picture."""
        started, error = time.monotonic(), None
        try:
            return await self._request(action, timeout or self.timeout, args)
        except HomeError as e:
            error = str(e)
            raise
        finally:
            self.store.add_command(action, args, error, round((time.monotonic() - started) * 1000))

    async def _wait_for_house(self):
        if self._house is None:
            try:
                await asyncio.wait_for(self._house_joined.wait(), self.grace)
            except asyncio.TimeoutError:
                raise HomeError(self._problem or OFFLINE) from None

    async def _request(self, action, timeout, args):
        await self._wait_for_house()
        request_id = f"req_{next(self._ids):03d}"
        future = self._pending[request_id] = asyncio.get_running_loop().create_future()
        try:
            await self._house.send(json.dumps({**args, "id": request_id, "action": action}))
            return await asyncio.wait_for(future, timeout)
        except asyncio.TimeoutError:
            raise HomeError(f"{action} timed out: the home hub didn't respond within {timeout:g} seconds.") from None
        except (ConnectionClosed, AttributeError):
            raise HomeError("The connection to the home hub was lost before it answered.") from None
        finally:
            del self._pending[request_id]
            if future.done() and not future.cancelled():
                future.exception()  # mark it as seen, or asyncio complains about it later

    def _take(self, wanted):
        taken = [event for alert, event in self._unseen if wanted(alert, event)]
        kept = [item for item in self._unseen if not wanted(*item)]
        self._unseen.clear()
        self._unseen.extend(kept)
        return taken

    def take_alerts(self):
        """Alarms and the like that nobody has been told about yet."""
        return self._take(lambda alert, _event: alert)

    async def wait_for_events(self, seconds, kinds=None):
        """Events nobody has been told about yet, waiting for one if there are none."""
        found = []

        def arrived():
            found.extend(self._take(lambda _alert, event: not kinds or event["event"] in kinds))
            return bool(found)

        await self._wait_for_house()
        async with self._news:
            try:
                await asyncio.wait_for(self._news.wait_for(arrived), seconds)
            except asyncio.TimeoutError:
                pass
        return found
