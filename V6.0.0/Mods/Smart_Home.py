# Simulated smart home with a roomba that Claude can control
import os
import sys

if __name__ == "__main__":
    resources = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "Resources")
    if resources not in sys.path:
        sys.path.insert(0, resources)
    try:
        from smart_home.window import main
    except ModuleNotFoundError as e:
        if (e.name or "").split(".")[0] != "PyQt6":
            raise
        print("Smart Home needs PyQt6. Install it with: pip install PyQt6")
    else:
        main()
