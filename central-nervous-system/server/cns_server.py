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

Room = Annotated[str, Field(description="Room id from get_home_status, such as kitchen or living_room.")]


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


@mcp.tool(annotations=LOOK)
async def get_home_status() -> dict:
    """Every room and device in the home, with its current state."""
    return await ask("get_home_status")


@mcp.tool(annotations=ACT)
async def set_light(
    room: Room,
    power: Annotated[bool | None, Field(description="On or off. Setting a brightness also turns the light on.")] = None,
    brightness: Annotated[int | None, Field(ge=1, le=100, description="Percent.")] = None,
    light: Annotated[str | None, Field(description="One light in the room, such as ceiling. Leave out for all.")] = None,
) -> dict:
    """Switch or dim the lights in a room."""
    return await ask("set_light", room=room, power=power, brightness=brightness, light=light)


@mcp.tool(annotations=ACT)
async def set_door(door: Annotated[str, Field(description="Door id from get_home_status, such as front.")],
                   open: bool) -> dict:
    """Open or close a motorised door. Returns once it has finished moving."""
    return await ask("set_door", door=door, open=open)


@mcp.tool(annotations=LOOK)
async def camera_snapshot(
    camera: Annotated[str, Field(description="Camera id from get_home_status, such as kitchen.")],
    night_vision: Annotated[Literal["auto", "on", "off"] | None,
                            Field(description="Infrared mode for this picture. Defaults to the camera's setting.")] = None,
) -> ToolResult:
    """Take a picture with a security camera and see it."""
    return await ask("camera_snapshot", timeout=20, camera=camera, night_vision=night_vision)


if __name__ == "__main__":
    logging.basicConfig(stream=sys.stderr, level=logging.WARNING)
    mcp.run(show_banner=False)
