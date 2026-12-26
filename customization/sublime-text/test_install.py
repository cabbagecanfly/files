"""Runs the installer against throwaway Sublime folders. python test_install.py"""
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path
from unittest import mock

import install


class InstallTest(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name)

    def sublime(self, data):
        for name in ("Packages", "Installed Packages"):
            (self.root / data / name).mkdir(parents=True)
        return self.root / data / "Packages" / "User"

    def run_installer(self, platform, *answers):
        with mock.patch.multiple(install, PLATFORM=platform, DEFAULT=self.root / "default",
                                 BACKUPS=self.root / "backups"), \
                mock.patch("builtins.input", side_effect=answers), mock.patch("builtins.print"):
            install.main()

    def test_default_folder_on_each_platform(self):
        user = self.sublime("default")
        for platform in ("Windows", "OSX", "Linux"):
            self.run_installer(platform, "")
            self.assertTrue((user / f"Default ({platform}).sublime-keymap").is_file())
        self.assertFalse((user / "Default.sublime-keymap").exists())

    def test_portable_copy_backup_and_rerun(self):
        user = self.sublime("my portable/Data")
        user.mkdir()
        (user / "Preferences.sublime-settings").write_text("mine")
        (user / "Other.sublime-settings").write_text("untouched")
        portable = f'"{self.root / "my portable"}"'
        self.run_installer("Windows", "wrong folder", portable)
        self.run_installer("Windows", portable)
        saved = [p for p in (self.root / "backups").rglob("*") if p.is_file()]
        self.assertEqual([p.read_text() for p in saved], ["mine"])
        self.assertEqual((user / "Other.sublime-settings").read_text(), "untouched")
        self.assertEqual(len(list(user.iterdir())), len(list(install.SETTINGS.iterdir())) + 1)

    def test_no_input_exits_cleanly(self):
        result = subprocess.run([sys.executable, install.__file__], stdin=subprocess.DEVNULL, capture_output=True, text=True)
        self.assertIn("Stopped", result.stderr)


if __name__ == "__main__":
    unittest.main()
