"""The Smart Home mod: finding a Godot that can run the house, and opening it."""
import contextlib
import io
import json
import os
import runpy
import tempfile
import unittest
from pathlib import Path
from unittest import mock

V6 = Path(__file__).resolve().parent.parent
MOD = V6 / "Mods" / "Smart_Home.py"
HOUSE = V6 / "Resources" / "smart_home"


@unittest.skipIf(os.name == "nt", "the stand-in Godots are shell scripts")
class LauncherTest(unittest.TestCase):
    def setUp(self):
        folder = tempfile.TemporaryDirectory()
        self.addCleanup(folder.cleanup)
        self.home = Path(folder.name).resolve()
        self.ran = self.home / "ran.txt"

    def godot(self, path, version="4.8.stable.official.abc123", exit_code=0):
        """A stand-in for Godot that knows its version and writes down what it was started with."""
        path = self.home / path
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(f'#!/bin/sh\nif [ "$1" = "--version" ]; then echo "{version}"; exit; fi\n'
                        f'printf "%s\\n" "$0" "$@" > "{self.ran}"\nexit {exit_code}\n')
        path.chmod(0o755)
        return path

    def open_house(self, answers=(), **env):
        """Run the mod the way DLDSPT does. Returns what it printed."""
        output = io.StringIO()
        env = {"HOME": str(self.home), "PATH": "/usr/bin:/bin", **env}
        with mock.patch.dict(os.environ, env, clear=True), mock.patch("builtins.input", side_effect=list(answers)) as asked, \
                contextlib.redirect_stdout(output):
            runpy.run_path(str(MOD), run_name="__main__")
        self.asked = [call.args[0] for call in asked.call_args_list]
        return output.getvalue()

    def assertOpenedWith(self, godot):
        self.assertTrue(self.ran.exists(), "the house was never opened")
        program, *args = self.ran.read_text().splitlines()
        self.assertEqual(program, str(godot))
        self.assertEqual(args[args.index("--path") + 1], str(HOUSE))

    def test_opens_the_house_with_the_godot_on_the_path(self):
        godot = self.godot("bin/godot")
        self.open_house(PATH=f"{godot.parent}:/usr/bin:/bin")
        self.assertOpenedWith(godot)
        self.assertEqual(self.asked, [])

    def test_the_godot_setting_comes_first(self):
        self.godot("bin/godot")
        mine = self.godot("elsewhere/my godot")
        self.open_house(PATH=f"{self.home}/bin:/usr/bin:/bin", GODOT=str(mine))
        self.assertOpenedWith(mine)

    def test_finds_a_downloaded_godot_and_takes_the_newest(self):
        self.godot("Downloads/Godot_v4.5-stable_linux.x86_64", "4.5.stable.official")
        newest = self.godot("Downloads/Godot_v4.10-stable_linux.x86_64/Godot_v4.10-stable_linux.x86_64",
                            "4.10.stable.official")
        self.godot("Downloads/Godot_v4.8-stable_linux.x86_64", "4.8.stable.official")
        self.open_house()
        self.assertOpenedWith(newest)

    def test_a_godot_that_is_too_old_is_passed_over(self):
        self.godot("bin/godot", "3.6.stable.official")
        good = self.godot("Downloads/Godot_v4.6-stable_linux.x86_64", "4.6.stable.official")
        self.open_house(PATH=f"{self.home}/bin:/usr/bin:/bin")
        self.assertOpenedWith(good)

    def test_asks_when_it_finds_none_and_remembers_the_answer(self):
        godot = self.godot("some where/Godot")
        output = self.open_house(answers=[f'"{godot}"'])
        self.assertIn("godotengine.org", output)
        self.assertOpenedWith(godot)
        self.ran.unlink()
        self.open_house()
        self.assertOpenedWith(godot)
        self.assertEqual(self.asked, [], "it should have remembered")

    def test_takes_a_folder_for_an_answer(self):
        godot = self.godot("unzipped/Godot_v4.8-stable_linux.x86_64")
        self.open_house(answers=[str(godot.parent)])
        self.assertOpenedWith(godot)

    def test_says_what_is_wrong_with_an_answer_and_asks_again(self):
        old = self.godot("old/godot", "4.2.stable.official")
        good = self.godot("good/godot")
        output = self.open_house(answers=[str(self.home / "nothing here"), str(old), str(good)])
        self.assertIn("nothing here", output)
        self.assertIn("4.2", output)
        self.assertOpenedWith(good)

    def test_no_answer_means_never_mind(self):
        self.open_house(answers=[""])
        self.assertFalse(self.ran.exists())

    def test_a_remembered_godot_that_is_gone_is_forgotten(self):
        godot = self.godot("some where/Godot")
        self.open_house(answers=[str(godot)])
        godot.unlink()
        self.ran.unlink()
        other = self.godot("other/Godot")
        self.open_house(answers=[str(other)])
        self.assertOpenedWith(other)

    def test_a_crash_is_reported(self):
        godot = self.godot("bin/godot", exit_code=3)
        output = self.open_house(GODOT=str(godot))
        self.assertIn("3", output)
        self.assertIn("stopped", output)

    def test_nothing_it_writes_down_is_where_claude_keeps_its_own_files(self):
        godot = self.godot("some where/Godot")
        self.open_house(answers=[str(godot)])
        self.assertFalse((self.home / ".cns").exists())

    def test_menu_shows_what_it_is(self):
        first_line = MOD.read_text(encoding="utf-8").splitlines()[0]
        self.assertTrue(first_line.startswith("# "))
        self.assertIn("simulated", first_line.lower())


if __name__ == "__main__":
    unittest.main()
