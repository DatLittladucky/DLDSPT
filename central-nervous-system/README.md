# Central Nervous System

A Claude Code plugin: say what you want with `/cns` and Claude does it with the tools it has.
It comes with the controls for the **simulated** smart home in DLDSPT V6, a 3D house in
Manchester, England. **Nothing here is connected to real devices or emergency services.** The front door it locks is a model.

## Set up
On the same computer as Claude Code you need:
- [Godot](https://godotengine.org/download) 4.5 or newer (a free download, no installer)
- Python 3.11 or newer

1. Install what the server needs:
   ```
   python -m pip install "fastmcp>=4.2,<5" "websockets>=15"
   ```
2. In Claude Code:
   ```
   /plugin marketplace add thekoolestkidd/DLDSPT
   /plugin install central-nervous-system@dldspt
   ```
3. Restart Claude Code.
4. Run DLDSPT V6 and open **Smart Home** from the menu. It asks for Godot if it can't find it.
   Leave the window open.
5. Try `/cns status`, `/cns clean the living room` or `/cns who's at the door?`

If Claude Code says `/cns` isn't a command, use its full name, `/central-nervous-system:cns`. If that is
missing too, check `/plugin` to see that it installed, and restart Claude Code.

If Claude Code runs inside a copy of this repository, it can read the house's code. Start it
from another folder if it should only know what the tools show it.

If the `home` server doesn't start, `python` is probably missing from your PATH or too old. Set
`CNS_PYTHON` to the right command, such as `python3`.

## Settings
| Variable | What it does | Default |
|---|---|---|
| `CNS_PYTHON` | Python that runs the server | `python` |
| `CNS_HOME_PORT` | Port for the house; set it for DLDSPT and Claude Code alike | `8765` |
| `CNS_DB` | Where history and the house's state are kept | `~/.cns/home.db` |

## Update
Pull the latest code, run these in your terminal (not inside Claude Code), then restart Claude Code:
```
claude plugin marketplace update dldspt
claude plugin update central-nervous-system@dldspt
```

## What Claude can do
Read the whole home; take pictures with seven security cameras and turn or zoom them; switch and
tint lights; open, close and lock doors; set the thermostat; feed the pets; send two roombas out;
ask for police, fire or an ambulance inside the simulation, who come in and deal with it (it never contacts anyone);
wait for things to happen and look up what happened before.

To play with the house yourself (fly around, move furniture, let in visitors, start a fire alarm),
see [the house's README](../V6.0.0/Resources/smart_home/README.md).
