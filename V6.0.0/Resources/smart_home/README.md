# The simulated smart home

A 3D house in Godot with people, pets, roombas and security cameras. Claude controls it through the
[Central Nervous System plugin](../../../central-nervous-system/README.md). It is a simulation:
no part of it talks to real hardware.

Open it from the DLDSPT V6 menu, or open this folder in Godot 4.5 or newer and press F5.

## Your window
| To | Do |
|---|---|
| Fly | WASD, Q and E for down and up, hold the right mouse button to look |
| Walk around | F |
| Use something | Click it |
| Move furniture and things | Drag; the wheel turns what you hold |
| Remove a person, pet or thing | Point at it and press Delete (a 999 crew stays until its job is done) |
| Hide the panels | Tab |

The panels set the time and speed, pick the weather (**Local weather** goes back to what Manchester
would do), add people, pets and things, make something happen (a delivery, a burglar, smoke, a
power cut, mess) and show each command Claude sends and what came back. The trees go by the date:
bare in winter, green from May, brown by November.

**Window graphics** (Low or High) is mostly about your window. Low also takes camera pictures more cheaply: same size, rougher
edges and shadows, and your view holds still for a moment.
Low is picked for you when there is no graphics driver at all. If yours is choppy, click it.

## How it works
The house is the only source of truth. `central-nervous-system/server` is a bridge: it hosts a
WebSocket server on `127.0.0.1:8765`, and the house connects to it and reconnects when needed.

| From | Message |
|---|---|
| House | `{"type": "hello", "protocol": 1, "untouched": true}` |
| Server | `{"type": "welcome", "protocol": 1, "restore": <saved state or null>}` |
| Server | `{"id": 1, "action": "set_light", "room": "kitchen", "power": true}` |
| House | `{"type": "result", "id": 1, "ok": true, "result": {...}}` or `"ok": false, "error": "..."` |
| House | a binary picture: 4-byte big-endian header length, the JSON answer, then the JPEG |
| House | `{"type": "event", "event": "doorbell", "data": {...}, "alert": false, "time": "..."}` |
| House | `{"type": "state", "state": {...}}`, kept in SQLite for next time |

| Where | What |
|---|---|
| `scenes/main.tscn` | The house: rooms, walls, furniture, yard, devices, residents |
| `scripts/home.gd` | Carries out commands |
| `scripts/` | One script per kind of thing. Furniture and houses are built in code |
| `assets/` | The people and the woods, and [where they come from](assets/CREDITS.md) |
| `shaders/` | Materials, sky and the look of the cameras |
| `tests/` | Tests that run inside Godot |

## Tests
From `V6.0.0`, with `godot` on PATH (or `GODOT` set to it):

```
python -m unittest discover tests
```

One suite inside Godot, such as the doors:

```
godot --headless --fixed-fps 60 --path Resources/smart_home res://tests/run.tscn -- test_devices
```

The live tests draw real pictures. They need `pip install fastmcp websockets pillow`, and on a
machine without a screen, `xvfb`.

## The woods (horror)
Run **Forest Watch** from the DLDSPT menu (close the smart home first; they share a connection). The AI
gets seven named cameras around a trail, a creek with a footbridge, a campsite and a lookout tower.
Hikers walk the trail, with a head torch after dark, and a ranger climbs down from the tower for a round. No two days go quite alike: some walkers come in pairs, turn
back or sit about for a while, and some never turn up. Somebody has a tent pitched by the fire.

**Make something happen → The Skinwalker** brings on night, and something tall, thin and black starts
stalking from tree to tree. It can attack whoever is on the ground, but not the ranger up in the tower. It
keeps away from the car park and the emergency services, and takes longer over it each time. All a camera
shows afterwards is the body, the claw marks and the torch they dropped. Nothing the AI reads ever names it.
It keeps a tree between itself and the nearest camera, and one picture of it is all you get before it has gone.

**Make something happen → The Birch Man** puts something far too tall and thin among the trees, made of birch
bark, looking into one of the cameras. It is easy to take for a sapling until you see the arms. He is never seen
moving, and hurts nobody. Notes turn up on the trunks, which a camera can read when it zooms in. Pressing the
button again leaves another.

People deal with it even if the AI does nothing:

| Who | What they do |
|---|---|
| Hikers, ranger | Go to see who screamed (some hikers get out of there instead). Kneel down beside a body, ring 999, wait there, and tell an officer what they saw. Run if they see what did it. If the ranger is taken away, another one comes in the morning |
| Paramedics | One treats whoever is down while the other looks around. They come back with the stretcher for everybody they know of |
| Police | One stays where it happened. The other searches the trail, the camp, the tower and wherever somebody screams, and radios the paramedics if somebody else is down |
| Firefighters | Put out the campfire |

The AI hears about it as events: `scream`, `emergency_call`, `emergency_vehicle_arrived` and `emergency_help`,
with the closest area. Help takes 10 to 17 minutes to get out there and a minute or two more to set off.
A van with blue lights drives up to the trailhead first, the crew gets out of it with torches, and it backs out
again once they have all got back in. If it calls 999 itself and names an area, help goes there. As in the house, that call
rings nobody, and the answer says so.
