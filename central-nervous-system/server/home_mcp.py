"""MCP server for the home hub. Speaks JSON-RPC over stdin/stdout. Standard library only."""
import json
import os
import socket
import sys
import time

PORT = int(os.environ.get("CNS_HOME_PORT", "8765"))
PROTOCOLS = ("2025-06-18", "2025-03-26", "2024-11-05")
ROOMS = ["bedroom", "bathroom", "office", "hall", "living room", "kitchen"]
BUSY = ("cleaning", "returning", "traveling")


def tool(name, description, props=None, required=(), read_only=False):
    return {
        "name": name,
        "description": description,
        "inputSchema": {"type": "object", "properties": props or {}, "required": list(required),
                        "additionalProperties": False},
        "annotations": {"readOnlyHint": read_only},
    }


ROOM = {"type": "string", "enum": ROOMS}
ROOM_OR_ALL = {"type": "string", "enum": ROOMS + ["all"]}

TOOLS = [
    tool("home_status", "Current state of the roomba, lights, thermostat and doors.", read_only=True),
    tool("get_sensors", "Temperature, door contact and motion sensor readings.", read_only=True),
    tool("get_events", "Recent home activity, oldest first.",
         {"limit": {"type": "integer", "minimum": 1, "maximum": 200}}, read_only=True),
    tool("roomba_status", "Roomba state, location, battery, bin, job progress and any error.", read_only=True),
    tool("roomba_map", "Floor map showing where the roomba is and what it has cleaned.", read_only=True),
    tool("roomba_clean", "Start cleaning one room, or the whole home. Returns right away; use roomba_wait to follow it.",
         {"room": ROOM_OR_ALL}, ["room"]),
    tool("roomba_wait", "Wait until the roomba finishes, needs help, or the time runs out, then return its status.",
         {"seconds": {"type": "integer", "minimum": 1, "maximum": 50, "description": "Default 30."}}, read_only=True),
    tool("roomba_go_to", "Send the roomba to a room without cleaning. Cancels the current job.", {"room": ROOM}, ["room"]),
    tool("roomba_stop", "Stop the roomba where it is and cancel its job."),
    tool("roomba_dock", "Cancel the job and send the roomba back to its dock to charge."),
    tool("set_light", "Turn lights on or off in one room, or all of them.",
         {"room": ROOM_OR_ALL, "on": {"type": "boolean"},
          "brightness": {"type": "integer", "minimum": 1, "maximum": 100}}, ["room", "on"]),
    tool("set_thermostat", "Set the target temperature (Fahrenheit), the mode, or both.",
         {"target_f": {"type": "number", "minimum": 50, "maximum": 85},
          "mode": {"type": "string", "enum": ["heat", "cool", "auto", "off"]}}),
    tool("set_lock", "Lock or unlock an outside door. A door that is open can't be locked.",
         {"door": {"type": "string", "enum": ["front", "back"]}, "locked": {"type": "boolean"}}, ["door", "locked"]),
]
NAMES = {t["name"] for t in TOOLS}


class ToolError(Exception):
    pass


def hub(command, args=None):
    try:
        with socket.create_connection(("127.0.0.1", PORT), timeout=5) as s:
            s.sendall(json.dumps({"command": command, "args": args or {}}).encode() + b"\n")
            with s.makefile("rb") as f:
                reply = json.loads(f.readline())
    except (OSError, ValueError):
        raise ToolError("Can't reach the home hub. Open Smart Home from the DLDSPT menu, then try again.") from None
    if not reply["ok"]:
        raise ToolError(reply["error"])
    return reply["result"]


def roomba_wait(seconds=30):
    if isinstance(seconds, bool) or not isinstance(seconds, (int, float)):
        raise ToolError("seconds must be a number.")
    end = time.monotonic() + min(max(seconds, 1), 50)
    while True:
        status = hub("roomba_status")
        busy = status["state"] in BUSY or status["will_resume_after_charging"]
        left = end - time.monotonic()
        if not busy or left <= 0:
            return status
        time.sleep(min(0.5, left))


def call(name, args):
    if name not in NAMES:
        raise ToolError(f"Unknown tool '{name}'.")
    if not isinstance(args, dict):
        raise ToolError("Arguments must be an object.")
    if name == "roomba_wait":
        return roomba_wait(args.get("seconds", 30))
    return hub(name, args)


def handle(msg):
    """Return the reply for one JSON-RPC message, or None for a notification."""
    if not isinstance(msg, dict) or "id" not in msg or "method" not in msg:
        return None
    method, params, result = msg["method"], msg.get("params") or {}, None
    if method == "initialize":
        asked = params.get("protocolVersion")
        result = {"protocolVersion": asked if asked in PROTOCOLS else PROTOCOLS[0],
                  "capabilities": {"tools": {}},
                  "serverInfo": {"name": "home", "version": "0.1.0"}}
    elif method == "ping":
        result = {}
    elif method == "tools/list":
        result = {"tools": TOOLS}
    elif method == "tools/call":
        try:
            text, failed = json.dumps(call(params.get("name"), params.get("arguments") or {}), indent=1), False
        except ToolError as e:
            text, failed = str(e), True
        result = {"content": [{"type": "text", "text": text}], "isError": failed}
    else:
        return {"jsonrpc": "2.0", "id": msg["id"], "error": {"code": -32601, "message": f"Unknown method {method}"}}
    return {"jsonrpc": "2.0", "id": msg["id"], "result": result}


def main():
    for line in sys.stdin:
        if not line.strip():
            continue
        try:
            reply = handle(json.loads(line))
        except ValueError:
            reply = {"jsonrpc": "2.0", "id": None, "error": {"code": -32700, "message": "Parse error"}}
        if reply is not None:
            print(json.dumps(reply), flush=True)


if __name__ == "__main__":
    main()
