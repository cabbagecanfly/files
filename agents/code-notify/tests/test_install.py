"""Runs the installer against a throwaway home folder. python tests/test_install.py"""
import json
import os
import re
import subprocess
import sys
import tempfile
import unittest
from pathlib import Path

INSTALLER = Path(__file__).resolve().parent.parent / "install.py"


class InstallTest(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.home = Path(temp.name)
        self.settings = self.home / ".claude" / "settings.json"
        (self.home / ".codex").mkdir()
        self.settings.parent.mkdir()
        self.original = {"model": "opus", "hooks": {"Stop": [{"hooks": [
            {"type": "command", "command": "python", "args": ["old/save-final.py"], "timeout": 10},
            {"type": "command", "command": "someone-elses-hook"}]}]}}
        self.settings.write_text(json.dumps(self.original), encoding="utf-8")

    def install(self, *args):
        env = {**os.environ, "USERPROFILE": str(self.home), "HOME": str(self.home)}
        env.pop("CODEX_HOME", None)
        return subprocess.run([sys.executable, str(INSTALLER), *args], env=env,
                              capture_output=True, text=True, check=True).stdout

    def snapshot(self):
        return {p.relative_to(self.home): p.read_bytes() for p in self.home.rglob("*")
                if p.is_file() and "backups" not in p.parts}

    def test_preview_apply_rerun_rollback(self):
        before = self.snapshot()
        self.assertIn("Preview only", self.install())
        self.assertEqual(self.snapshot(), before)

        output = self.install("--apply")
        settings = json.loads(self.settings.read_text(encoding="utf-8"))
        hooks = [h for group in settings["hooks"]["Stop"] for h in group["hooks"]]
        self.assertEqual(settings["model"], "opus")
        self.assertIn({"type": "command", "command": "someone-elses-hook"}, hooks)
        saves = [h for h in hooks if "save-final.py" in str(h.get("args"))]
        self.assertEqual(len(saves), 1)
        self.assertEqual(saves[0]["args"][1], "claude")

        self.assertIn("already up to date", self.install("--apply"))
        self.install("--rollback", re.search(r'--rollback "(.+)"', output)[1])
        self.assertEqual(self.snapshot(), before)


if __name__ == "__main__":
    unittest.main()
