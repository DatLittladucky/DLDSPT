# Central Nervous System

A Claude Code plugin: say what you want with `/cns` and Claude does it with the tools it has.
It comes with controls for the **simulated** smart home in DLDSPT V6. No real devices are
involved: the "front door" it locks is a drawing.

## Set up
You need Python 3.9+ and PyQt6 (`pip install PyQt6`), on the same computer as Claude Code.

1. In Claude Code:
   ```
   /plugin marketplace add thekoolestkidd/DLDSPT
   /plugin install central-nervous-system@dldspt
   ```
2. Restart Claude Code.
3. Run DLDSPT V6 and open **Smart Home** from the menu. Leave the window open.
4. Try `/cns clean my room`, `/cns i'm going to bed` or `/cns status`.

If the `home` server doesn't start, `python` probably isn't on your PATH. Set `CNS_PYTHON`
to the right command, such as `python3`. To use another port than 8765, set `CNS_HOME_PORT`
for both DLDSPT and Claude Code.

## Messing with the house
Place dirt, socks or a person by clicking. Click a coloured door to open or close it. Click the
roomba to free it and empty its bin. Claude isn't told directly: it has to check.
