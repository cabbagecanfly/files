# Sublime Text

Created 2026-12-26. Updated 2026-12-26.

My keybinds, settings, package list and SQL format command. Works on Windows, macOS and Linux.

1. Install [Sublime Text](https://www.sublimetext.com/download) and open it once.
2. Run `python install.py` (`python3` on macOS and Linux). It asks where Sublime Text is: press Enter for a normal install, or type the folder of a portable copy.
3. In Sublime Text, choose Tools > Install Package Control, then restart. It downloads the packages in the list.
4. For the "SQL: Format Document / Selection" command, run `npm install -g sql-formatter`.
5. On Windows, run `OpenWithSublime.bat` to add "Open with Sublime Text" to the right-click menu. It asks where Sublime Text is, unless it sits next to a `Sublime Text 3` folder.

Replaced files are backed up in `~/.config/sublime-backups`. On macOS and Linux, Windows-only packages such as AutoHotkey may not install.

To save newer settings here, copy them from Sublime's `Packages/User` folder into `settings`. The keybinds file is called `Default.sublime-keymap` here, without the platform name.

Test: `python test_install.py`
