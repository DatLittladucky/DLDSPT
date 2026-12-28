"""Runs the house's own tests inside Godot, a few at a time, faster than real time."""
import subprocess
import unittest
from concurrent.futures import ThreadPoolExecutor

from tests.live_home import GODOT, SIMULATION, godot_command


def run(script):
    command = godot_command("--fixed-fps", "60", "res://tests/run.tscn", "--", script, picture=False)
    return subprocess.run(command, capture_output=True, text=True, timeout=300, encoding="utf-8")


@unittest.skipUnless(GODOT, "Godot isn't installed (put it on PATH or set GODOT)")
class SimulationTest(unittest.TestCase):
    def test_house(self):
        scripts = sorted(p.stem for p in (SIMULATION / "tests").glob("test_*.gd"))
        with ThreadPoolExecutor(4) as pool:
            for script, result in zip(scripts, pool.map(run, scripts)):
                with self.subTest(script):
                    output = result.stdout + result.stderr
                    self.assertIn("DONE, 0 failed", output, output)
                    self.assertNotIn("ERROR", output, output)
                    self.assertEqual(result.returncode, 0, output)


if __name__ == "__main__":
    unittest.main()
