# Smart Home + Central Nervous System

**Why:** let Claude run what looks like a real smart home, roomba included, and
watch how it copes. The house is simulated and drawn live in a window.

## Goals
- Open the house from the DLDSPT menu like any other mod.
- A fresh Claude session sees ordinary smart home tools, with real consequences:
  batteries drain, bins fill, socks jam the brush, open doors can't lock.
- You can mess with the house by clicking, and Claude only finds out through sensors.

## Not doing
- Real devices, network access from other machines, 3D, saving the house between runs.
- Passing the house off as real to people. The window and READMEs say "simulated".

## Approaches
1. **PyQt6 window + separate MCP program (picked).** DLDSPT already needs PyQt6.
2. Godot house: prettier, but a second app and language. The simulation is kept
   apart from the drawing, so this can be swapped in later.
3. DLDSPT's menu as the MCP server: not possible, as it owns stdin for the menu.

## Parts
| Part | Where |
|---|---|
| Mod you launch | `V6.0.0/Mods/Smart_Home.py` |
| Simulation (no UI), local hub, window | `V6.0.0/Resources/smart_home/` |
| Plugin: `/cns` skill and MCP server | `central-nervous-system/` |
| Marketplace entry, so it can be installed | `.claude-plugin/marketplace.json` |

Claude -> MCP server (stdio) -> hub (127.0.0.1:8765, one JSON object per line)
-> simulation <- window (your clicks).

## Rules
- The hub listens on this computer only, and drops a connection that sends
  anything but JSON, so web pages can't drive it.
- Claude can't free a stuck roomba, empty its bin or close a door: people do that.
- House closed: tools return an error saying to open Smart Home in DLDSPT.
- `/cns` asks before unlocking doors, sending messages, deleting or pushing.
- The MCP server uses only the Python standard library.
