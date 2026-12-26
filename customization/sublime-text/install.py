"""Copy my Sublime Text settings into Sublime. Works on Windows, macOS and Linux.

python install.py

Safe to rerun: it only replaces files that changed, and backs them up first.
"""
import os
import shutil
import sys
from datetime import datetime
from pathlib import Path

SETTINGS = Path(__file__).resolve().parent / "settings"
BACKUPS = Path.home() / ".config" / "sublime-backups"

if sys.platform == "win32":
    PLATFORM, DEFAULT = "Windows", Path(os.environ["APPDATA"]) / "Sublime Text"
elif sys.platform == "darwin":
    PLATFORM, DEFAULT = "OSX", Path.home() / "Library" / "Application Support" / "Sublime Text"
else:
    PLATFORM, DEFAULT = "Linux", Path.home() / ".config" / "sublime-text"


def ask_folder():
    print("Where is Sublime Text? For a portable copy, type the folder that sublime_text is in.")
    while True:
        answer = input(f"Folder (Enter for {DEFAULT}): ").strip(" \"'")
        folder = Path(answer).expanduser() if answer else DEFAULT
        for data in (folder / "Data", folder):  # a portable copy keeps its settings in Data
            if (data / "Packages").is_dir() and (data / "Installed Packages").is_dir():
                return data / "Packages" / "User"
        print(f"No Sublime Text settings in {folder}. Open Sublime Text once first, or type another folder.\n")


def main():
    user = ask_folder()
    user.mkdir(exist_ok=True)
    backup = BACKUPS / datetime.now().strftime("%Y%m%d-%H%M%S")
    for source in sorted(SETTINGS.iterdir()):
        # Sublime's own Key Bindings menu opens the file named after the platform.
        dest = user / source.name.replace("Default.sublime-keymap", f"Default ({PLATFORM}).sublime-keymap")
        if dest.exists():
            if dest.read_bytes() == source.read_bytes():
                print(f"OK      {dest.name}")
                continue
            backup.mkdir(parents=True, exist_ok=True)
            shutil.copy2(dest, backup)
            print(f"UPDATE  {dest.name} (old version in {backup})")
        else:
            print(f"CREATE  {dest.name}")
        shutil.copyfile(source, dest)

    print(f"\nInstalled to {user}")
    print("Next: in Sublime Text, choose Tools > Install Package Control, then restart it to get the packages.")
    if not shutil.which("sql-formatter"):
        print("For the SQL format command, also run: npm install -g sql-formatter")


if __name__ == "__main__":
    try:
        main()
    except (EOFError, KeyboardInterrupt):
        sys.exit("\nStopped. Nothing more was changed.")
