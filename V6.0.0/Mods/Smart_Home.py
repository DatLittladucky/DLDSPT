# Simulated 3D smart home that Claude can look after (needs Godot 4.5 or newer)
import glob
import json
import os
import re
import shutil
import subprocess
import sys
from pathlib import Path

HOUSE = Path(__file__).resolve().parent.parent / "Resources" / "smart_home"
SETTINGS = Path.home() / ".dldspt" / "smart_home.json"
OLDEST = (4, 5)

# Where people tend to keep Godot. It has no installer, so this is mostly where downloads end up.
PLACES = ["~/Downloads/Godot*", "~/Desktop/Godot*", "~/Documents/Godot*", "~/Applications/Godot*", "~/Godot*"]
if sys.platform == "win32":
    PLACES += ["%LOCALAPPDATA%/Microsoft/WinGet/Packages/GodotEngine.GodotEngine*", "%ProgramFiles%/Godot*",
               "%ProgramFiles(x86)%/Steam/steamapps/common/Godot Engine", "C:/Godot*"]
elif sys.platform == "darwin":
    PLACES += ["/Applications/Godot*.app", "~/Library/Application Support/Steam/steamapps/common/Godot Engine"]
else:
    PLACES += ["~/.local/bin/[Gg]odot*", "/opt/[Gg]odot*", "~/.steam/steam/steamapps/common/Godot Engine",
               "~/.local/share/flatpak/exports/bin/org.godotengine.Godot",
               "/var/lib/flatpak/exports/bin/org.godotengine.Godot"]


def version_of(godot):
    """(4, 8) for Godot 4.8, or None if this isn't a Godot that runs."""
    try:
        said = subprocess.run([str(godot), "--version"], capture_output=True, text=True, timeout=30).stdout
    except (OSError, ValueError, subprocess.SubprocessError):
        return None
    found = re.search(r"^(\d+)\.(\d+)\.(\d+\.)?[a-z]", said, re.M) or re.search(r"Godot_v(\d+)\.(\d+)", Path(godot).name)
    return (int(found[1]), int(found[2])) if found else None


def programs_at(path):
    """Every Godot at a path, which can be the program, a Mac app, or the folder a download was unzipped to."""
    if path.suffix == ".app":
        path = path / "Contents" / "MacOS" / "Godot"
    if path.is_dir():
        inside = [*path.glob("[Gg]odot*"), *path.glob("*/[Gg]odot*")]
        return [program for found in inside if found.suffix == ".app" or found.is_file() for program in programs_at(found)]
    if sys.platform == "win32":
        runs = path.suffix.lower() == ".exe" and not path.stem.endswith("_console")
    else:
        runs = os.access(path, os.X_OK)
    return [path] if path.is_file() and runs else []


def newest(programs):
    """The newest Godot that can run the house, or None."""
    versions = {program: version_of(program) for program in programs}
    good = [program for program, version in versions.items() if version and version >= OLDEST]
    return max(good, key=versions.get, default=None)


def remembered():
    try:
        return json.loads(SETTINGS.read_text(encoding="utf-8"))["godot"]
    except (OSError, ValueError, KeyError, TypeError):
        return None


def remember(godot):
    try:
        SETTINGS.parent.mkdir(parents=True, exist_ok=True)
        SETTINGS.write_text(json.dumps({"godot": str(godot)}), encoding="utf-8")
    except OSError as e:
        print(f"Couldn't remember that for next time: {e}")


def find():
    for known in (os.environ.get("GODOT"), remembered(), *map(shutil.which, ("godot", "godot4", "Godot"))):
        godot = known and newest(programs_at(Path(known)))
        if godot:
            return godot
    found = [Path(p) for place in PLACES for p in glob.glob(os.path.expandvars(os.path.expanduser(place)))]
    return newest([program for path in found for program in programs_at(path)])


def ask():
    needed = ".".join(map(str, OLDEST))
    print(f"The house runs in Godot {needed} or newer, and I can't find it on this computer.")
    print("It's a free download without an installer: https://godotengine.org/download")
    while True:
        answer = input("Drag Godot in here or type its path (just Enter to cancel): ").strip().strip("\"'")
        if not answer:
            return None
        if sys.platform != "win32":
            answer = answer.replace("\\ ", " ")  # how a Mac terminal writes a dragged file
        path = Path(answer).expanduser()
        godot = newest(programs_at(path))
        if godot:
            remember(godot)
            return godot
        versions = [v for v in map(version_of, programs_at(path)) if v]
        if not path.exists():
            print(f"There is no {path}.")
        elif versions:
            print(f"That's Godot {'.'.join(map(str, max(versions)))}. The house needs {needed} or newer.")
        else:
            print(f"That isn't Godot: {path}")


def main():
    godot = find() or ask()
    if godot is None:
        return
    print("Opening the smart home. Close its window to come back here.")
    try:
        code = subprocess.run([str(godot), "--quiet", "--path", str(HOUSE)]).returncode
    except KeyboardInterrupt:
        return
    if code:
        print(f"The smart home stopped with an error (code {code}).")


if __name__ == "__main__":
    main()
