import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import Shortcut as shortcut


class ShortcutTests(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.path = Path(directory.name) / "bindings.lua"
        self.original = b'-- preserve these personal bindings\r\no.bind("SUPER + E", "Editor", "edit")'
        self.path.write_bytes(self.original)
        self.hypr = self.enterContext(patch.object(shortcut, "hypr", return_value=""))
        self.binding = self.enterContext(patch.object(shortcut, "binding", return_value="Activity"))

    def test_round_trip_preserves_later_user_changes(self):
        self.binding.side_effect = ["Activity", "Taskline", "Activity"]
        self.assertEqual(shortcut.handle(self.path, "enable"), "on")
        self.assertEqual(next(self.path.parent.glob("*.bak.*")).read_bytes(), self.original)
        subprocess.run(["luac", "-p", self.path], check=True)
        with self.path.open("ab") as out:
            out.write(b"\n-- another change\n")
        self.assertEqual(shortcut.handle(self.path, "disable"), "off")
        self.assertEqual(self.path.read_bytes(), self.original + b"\n-- another change\n")

    def test_existing_custom_shortcut_and_modified_block_are_left_alone(self):
        self.binding.return_value = "Editor"
        self.assertEqual(shortcut.handle(self.path, "enable"), "shortcutConflict")
        self.assertEqual(self.path.read_bytes(), self.original)
        edited = self.original + shortcut.BLOCK.replace(b"btop", b"custom")
        self.path.write_bytes(edited)
        self.assertEqual(shortcut.handle(self.path, "disable"), "shortcutConflict")
        self.assertEqual(self.path.read_bytes(), edited)
        self.hypr.assert_not_called()

    def test_failed_reload_rolls_back(self):
        self.hypr.side_effect = ["", "ok", "config error", "ok", ""]
        self.assertEqual(shortcut.handle(self.path, "enable"), "shortcutRollback")
        self.assertEqual(self.path.read_bytes(), self.original)
