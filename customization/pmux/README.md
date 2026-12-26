# pmux

Created 2026-12-26. Updated 2026-12-26.

My [psmux](https://github.com/psmux/psmux) setup (tmux for Windows): session notes, and a session menu that shows them.

## Set up a new PC

Double-click `setup.cmd`. It installs PowerShell 7 and psmux if they are missing, then the config and the commands below. It asks which folder to put the commands in, and adds that folder to PATH. Open a new terminal afterwards.

After editing anything here, run it again. Replaced files are backed up in `~\.config\pmux-backups`. Sessions that are already open keep the old config until they are recreated.

## Commands

| Command | What it does |
|---|---|
| `pm 2` | Open session 2. Just `pm` opens the last one |
| `pmls` | List sessions with their notes |
| `pmnote 2 some text` | Set the note of session 2 |
| `Ctrl+b s` | Session menu with notes, dates and window counts |
| `Ctrl+b S` | The original session list |
| `Ctrl+b w` | All windows of all sessions |

`pmmenu.cmd` builds the `Ctrl+b s` menu. You don't run it yourself.

Later runs update the commands where they already are, without asking. The config runs `pmmenu` by name, so that folder has to stay in PATH.
