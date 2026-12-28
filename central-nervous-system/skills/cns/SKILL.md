---
name: cns
description: Run the user's home (roomba, lights, thermostat, door locks, sensors) and everyday tasks from a plain-language request. Use for "clean my room", "I'm going to bed", "is the door locked", "/cns status", or any /cns request.
---

# Central Nervous System

Work out what the user wants, do it with the tools you have, and report back in a line or two.

## Home
- Start with `home_status` unless you already know the current state.
- "My room" means the bedroom.
- `roomba_clean` only starts the job. Call `roomba_wait` until it finishes or needs help.
- If the roomba is stuck or its bin is full, you can't fix it remotely. Tell the user what's
  wrong and which room it's in, then wait for them.
- A door that is open can't be locked. Say which one needs closing.
- After changing locks, check the result and report what the lock says, not what you asked for.
- "Going to bed": lights off, doors locked, thermostat to 66, unless they've said otherwise.
- "Leaving": lights off, doors locked, thermostat to 62.

## `/cns status`
Give a short rundown: the home, today's calendar, email that needs a reply, and the current
git repository. Skip whatever you have no tools for, and don't guess at it.

## Ask first
Get a yes before unlocking a door, sending a message, deleting anything, or pushing code.
A request that names the action is a yes for that action. Do everything else without asking.

## Errors
If the home hub can't be reached, tell the user to open Smart Home from the DLDSPT menu.
Never report something as done when the tool returned an error.
