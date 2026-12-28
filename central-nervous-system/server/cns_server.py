"""The MCP server Claude talks to. Every tool is a thin wrapper around a command to the house."""
import json
import logging
import os
import sys
from contextlib import asynccontextmanager
from pathlib import Path
from typing import Annotated, Literal

try:
    from fastmcp import FastMCP
    from fastmcp.exceptions import ToolError
    from fastmcp.tools import ToolResult
    from fastmcp.utilities.types import Image
    from mcp.types import TextContent
    from pydantic import Field

    from bridge import Bridge, HomeError, Picture
    from store import Store
except ModuleNotFoundError as e:
    requirements = Path(__file__).resolve().parent.parent / "requirements.txt"
    sys.exit(f'{e}. Install what the home server needs with:\n  "{sys.executable}" -m pip install -r "{requirements}"')

DATABASE = os.environ.get("CNS_DB") or Path.home() / ".cns" / "home.db"
PORT = int(os.environ.get("CNS_HOME_PORT") or 8765)

home: Bridge


@asynccontextmanager
async def lifespan(_server):
    global home
    store = Store(DATABASE)
    home = Bridge(store, PORT)
    await home.start()
    try:
        yield
    finally:
        await home.stop()
        store.close()


mcp = FastMCP(
    "Home",
    instructions=("Watches and controls this home. Start with get_home_status to learn the rooms and devices. "
                  "Cameras return pictures: look at them to find out what is going on, since the other devices only "
                  "know their own state. Results may carry `alerts`: things that just happened and need attention."),
    lifespan=lifespan)

LOOK = {"readOnlyHint": True, "openWorldHint": False}
ACT = {"readOnlyHint": False, "destructiveHint": False, "idempotentHint": True, "openWorldHint": False}
LONGEST_WAIT = 50  # seconds: some MCP clients give up on a tool after a minute


def one_of(what, example):
    return Field(description=f"{what} id from get_home_status, such as {example}.")


Room = Annotated[str, one_of("Room", "kitchen or living_room")]
Door = Annotated[str, one_of("Door", "front")]
Camera = Annotated[str, one_of("Camera", "kitchen")]
Roomba = Annotated[str, one_of("Roomba", "rosie")]
Wait = Annotated[int, Field(ge=1, le=LONGEST_WAIT, description="How long to wait at most.")]


async def ask(action, *, timeout=None, **args):
    """Send the house a command, leaving out whatever the caller didn't set."""
    try:
        answer = await home.request(action, timeout=timeout, **{k: v for k, v in args.items() if v is not None})
    except HomeError as e:
        raise ToolError(str(e)) from None
    info = answer.info if isinstance(answer, Picture) else answer
    if alerts := home.take_alerts():
        info = {**info, "alerts": alerts}
    if isinstance(answer, Picture):
        return ToolResult(content=[Image(data=answer.jpeg, format="jpeg").to_image_content(),
                                   TextContent(type="text", text=json.dumps(info))])
    return info


# ---------- finding out ----------
@mcp.tool(annotations=LOOK)
async def get_home_status() -> dict:
    """Every room and device in the home, with its current state."""
    return await ask("get_home_status")


@mcp.tool(annotations=LOOK)
async def camera_snapshot(
    camera: Camera,
    night_vision: Annotated[Literal["auto", "on", "off"] | None,
                            Field(description="Infrared mode for this picture. Defaults to the camera's setting.")] = None,
) -> ToolResult:
    """Take a picture with a security camera and see it."""
    return await ask("camera_snapshot", timeout=45, camera=camera, night_vision=night_vision)


@mcp.tool(annotations=LOOK)
async def wait_for_events(
    seconds: Wait = 30,
    events: Annotated[list[str] | None,
                      Field(description="Only these, such as doorbell or motion_detected. Leave out for any.")] = None,
) -> dict:
    """Wait until something happens in the home: motion, a door, the doorbell, an alarm, a finished roomba.
    Returns at once with whatever happened since you last asked, or an empty list when the time is up."""
    try:
        return {"events": await home.wait_for_events(seconds, events)}
    except HomeError as e:
        raise ToolError(str(e)) from None


@mcp.tool(annotations=LOOK)
async def get_history(
    limit: Annotated[int, Field(ge=1, le=200, description="How many events at most.")] = 30,
    event: Annotated[str | None, Field(description="Only this kind, such as door_opened.")] = None,
    room: Annotated[str | None, Field(description="Only events from this room.")] = None,
) -> dict:
    """What happened in the home before, newest last."""
    return {"events": home.store.events(limit, event, room)}


# ---------- lights, doors and climate ----------
@mcp.tool(annotations=ACT)
async def set_light(
    room: Annotated[str, Field(description="Room id from get_home_status, or all for the whole home.")],
    power: Annotated[bool | None, Field(description="On or off. Setting a brightness also turns the light on.")] = None,
    brightness: Annotated[int | None, Field(ge=1, le=100, description="Percent.")] = None,
    color_temp_k: Annotated[int | None, Field(ge=2200, le=6500,
                                              description="Colour temperature: 2200 is candlelight, 6500 daylight.")] = None,
    light: Annotated[str | None, Field(description="One light in the room, such as ceiling. Leave out for all.")] = None,
) -> dict:
    """Switch, dim or tint the lights in a room."""
    return await ask("set_light", room=room, power=power, brightness=brightness, color_temp_k=color_temp_k, light=light)


@mcp.tool(annotations=ACT)
async def set_door(door: Door, open: Annotated[bool, Field(description="True to open it, false to close it.")]) -> dict:
    """Open or close a motorised door. Returns once it has finished moving."""
    return await ask("set_door", door=door, open=open)


@mcp.tool(annotations=ACT)
async def set_lock(door: Door, locked: Annotated[bool, Field(description="True to lock it, false to unlock it.")]) -> dict:
    """Lock or unlock an outside door. It has to be closed to lock."""
    return await ask("set_lock", door=door, locked=locked)


@mcp.tool(annotations=ACT)
async def set_thermostat(
    target_c: Annotated[float | None, Field(ge=10, le=30, description="Degrees Celsius.")] = None,
    mode: Annotated[Literal["heat", "cool", "auto", "off"] | None, Field(description="What it may switch on.")] = None,
) -> dict:
    """Set the heating and air conditioning. Rooms take a while to follow."""
    return await ask("set_thermostat", target_c=target_c, mode=mode)


# ---------- emergencies ----------
@mcp.tool(annotations={**ACT, "idempotentHint": False})
async def call_999(
    service: Annotated[Literal["police", "fire", "ambulance"], Field(description="Who is needed.")],
    reason: Annotated[str, Field(min_length=3, max_length=200, description="What is happening, in a sentence.")],
) -> dict:
    """Ask for police, firefighters or an ambulance through the home system. Only for a real emergency at
    home, or when the user asks. It is no substitute for a phone: tell anyone in danger to ring 999 too."""
    return await ask("call_999", service=service, reason=reason)


# ---------- pets and cleaning ----------
@mcp.tool(annotations={**ACT, "idempotentHint": False})
async def feed_pets(
    feeder: Annotated[str, one_of("Feeder", "kitchen")],
    portions: Annotated[int, Field(ge=1, le=6, description="Portions of 25 g.")] = 1,
) -> dict:
    """Have a pet feeder drop food into its bowl. Check last_fed and bowl_g first, so nobody eats twice."""
    return await ask("feed_pets", feeder=feeder, portions=portions)


@mcp.tool(annotations=ACT)
async def roomba_clean(
    roomba: Roomba,
    room: Annotated[str, Field(description="Room id from get_home_status, or all for everywhere it can get to.")] = "all",
) -> dict:
    """Send a roomba out to vacuum. It returns to its dock by itself. Doors on its way have to be open."""
    return await ask("roomba_clean", roomba=roomba, room=room)


@mcp.tool(annotations=ACT)
async def roomba_stop(roomba: Roomba) -> dict:
    """Stop a roomba where it is and cancel its job."""
    return await ask("roomba_stop", roomba=roomba)


@mcp.tool(annotations=ACT)
async def roomba_dock(roomba: Roomba) -> dict:
    """Cancel a roomba's job and send it back to its dock to charge."""
    return await ask("roomba_dock", roomba=roomba)


@mcp.tool(annotations=LOOK)
async def roomba_wait(roomba: Roomba, seconds: Wait = 30) -> dict:
    """Wait until a roomba is done or needs help, and return how it is doing."""
    return await ask("roomba_wait", timeout=seconds + 10, roomba=roomba, seconds=seconds)


# ---------- cameras ----------
@mcp.tool(annotations=ACT)
async def move_camera(
    camera: Camera,
    pan: Annotated[float | None, Field(ge=-170, le=170, description="Degrees right of straight ahead.")] = None,
    tilt: Annotated[float | None, Field(ge=-85, le=30, description="Degrees above level, so negative looks down.")] = None,
    zoom: Annotated[float | None, Field(ge=1, le=6, description="1 is the widest view.")] = None,
    night_vision: Annotated[Literal["auto", "on", "off"] | None,
                            Field(description="Infrared mode. auto switches it on in the dark.")] = None,
) -> dict:
    """Turn or zoom a security camera. It stays that way."""
    return await ask("move_camera", camera=camera, pan=pan, tilt=tilt, zoom=zoom, night_vision=night_vision)


if __name__ == "__main__":
    logging.basicConfig(stream=sys.stderr, level=logging.WARNING)
    mcp.run(show_banner=False)
