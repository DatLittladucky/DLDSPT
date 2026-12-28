# Simulated woodland cameras for Claude to watch: trail, lookout tower, and something at night (horror)
import subprocess
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import Smart_Home as house  # noqa: E402  (same Godot project, same connection)


def command(godot):
    return [str(godot), "--quiet", "--path", str(house.HOUSE), "res://scenes/forest.tscn"]


def main():
    godot = house.find() or house.ask()
    if godot is None:
        return
    print("Opening the woods. Close the smart home first: they use the same connection.")
    try:
        subprocess.run(command(godot))
    except KeyboardInterrupt:
        pass


if __name__ == "__main__":
    main()
