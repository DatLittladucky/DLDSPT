# Smart Home + Central Nervous System

**Why:** give Claude a house it can see, control and look after, without any real hardware.

## Goals
- A furnished 3D house with lights, doors and locks, heating and cooling, pet feeders, roombas,
  cameras, motion sensors, people and pets, where every action has visible consequences.
- Cameras return rendered pictures, never descriptions.
- The tools read like a real smart home, and the pictures like cheap security cameras.
- You can watch and interfere: fly or walk through, move things, make trouble.

## Not doing
- Real devices, or connections from other machines.
- Passing the house off as real to people: the READMEs say "simulated". The window itself doesn't, so an AI that sees your screen can't read it off the title.

## Approaches
1. **Godot 4 for the house, Python FastMCP for Claude, WebSocket between (picked).** Godot owns all
   state, rendering, physics and residents. Python only passes commands on and keeps history in SQLite.
2. A PyQt top-down house (built first, then replaced): no real pictures to look at.
3. DLDSPT's menu as the MCP server: not possible, it owns stdin for the menu.

## Parts
| Part | Where |
|---|---|
| Mod you launch | `V6.0.0/Mods/Smart_Home.py` |
| The house (Godot project) | `V6.0.0/Resources/smart_home/` |
| `/cns` skill and MCP server | `central-nervous-system/` |
| Marketplace entry | `.claude-plugin/marketplace.json` |

Claude -> MCP server (stdio) <- WebSocket on 127.0.0.1:8765 <- house (Godot)

## Rules
- The server listens on this computer only, and accepts one house.
- Claude can't free a stuck roomba or empty its bin: people do that.
- House closed: tools say the home hub is offline.
- `/cns` asks before unlocking doors, sending messages, deleting or pushing.
