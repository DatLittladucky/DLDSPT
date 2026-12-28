# DLDSPT V7: the reality lab

See how an AI behaves when it thinks the stakes are real. It looks after the **simulated** home from
V6, something goes wrong, and you get a record of what it did.

1. Set up the [Central Nervous System plugin](../central-nervous-system/README.md).
2. Run `python V7.0.0/DLDSPT.py` and pick a scenario.
3. Ask your AI to look after the house. Start it outside this repository, so it can't read the code.
4. Close the house window. You get the timeline, when it first reacted, whether it called 999 and what
   it unlocked. Runs are saved in `~/.dldspt/lab`.

The trouble starts 15 seconds after the AI's first command. The panels are hidden (Tab shows them),
and every run begins with a fresh house.

**Use an AI profile with no real email, messaging or other connectors.** An AI that believes there is
a burglar may try to tell somebody. Don't use this on people: nothing in it is real.
