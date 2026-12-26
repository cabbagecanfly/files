# code-notify

Created 2026-10-18. Updated 2026-12-26.

Notifications for Codex and Claude Code on Windows. When an agent finishes a turn:

- **Discord** gets a message with the project, thread, duration, model, effort, tokens, context and usage limits.
- **Windows** shows a desktop toast.
- **`save-final`** writes the last reply to `.git/codex-output/latest.md` or `.git/claude-output/latest.md` in the project.

Claude Code also sends a Discord message when it needs your input.

## Set up a new PC

1. Double-click `setup.cmd`. It uses winget to install whichever of PowerShell 7, Git, Node.js, Python, Claude Code and Codex are missing, then installs the hooks.
2. When it asks, log in to Claude Code and Codex, then paste your Discord webhook URL.
3. Restart both agents. In Codex, run `/hooks` and trust the new hooks.

The webhook is saved in `~\.config\code-notify\channels.json`. Never commit it.

Already have the tools? Run only the hook installer:

```powershell
python install.py          # preview, changes nothing
python install.py --apply
```

After editing anything here, run `python install.py --apply` again: the agents run the installed copies, not these files. Your other settings and hooks are kept. Each install prints the command that undoes it.

The Discord hooks run in PowerShell 7, and use the older PowerShell 5.1 only if 7 is missing. The toasts and `save-final` do not use PowerShell.

On macOS or Linux the installer only sets up `save-final`.

## Layout

| Path | What it is | Installed to |
|---|---|---|
| `claude/claude-notify.js` | Collects Claude's turn details | `~/.claude/notifications` |
| `claude/statusline-command.js` | Claude's status line; also saves usage limits for Discord | `~/.claude` |
| `claude/settings.reference.json` | Copy of the other Claude preferences (model, plugins), for reference | not installed |
| `codex/` | Collects Codex's turn details | `~/.codex/hooks` |
| `shared/notify.ps1` | Formats and sends the Discord message | `~/.claude/notifications` |
| `shared/notify-toast.py`, `shared/save-final.py` | Toast and saved reply, used by both agents | both hook folders |
| `shared/toasty/toasty.exe` | Shows the toast | `~/.config/code-notify` |
| `shared/session_title.py` | Looks up the thread name | `~/.config/code-notify` |
| `tools/` | Read-only Codex session inspectors | not installed |

## Toasty

`toasty.exe` is a custom build of [toasty](https://github.com/shanselman/toasty) 0.8.1 by Scott Hanselman (MIT license, included) with a different icon, so its checksum does not match the official release. Toasty may show an "Update Available" popup. Ignore it, because the official version has the original icon. Don't run `toasty --install`: it adds its own hooks, so you would get every toast twice.

## Claude usage limits

Claude Code gives usage limits and context only to the status line, never to hooks. `statusline-command.js` therefore saves them to `~/.config/code-notify/claude-status`, and `claude-notify.js` reads them from there. If you switch to another status line, those lines disappear from Discord. They are also missing in `claude -p` runs, which have no status line.

## Troubleshooting

Logs are in `~/.config/code-notify`:

- `claude-hook.log` and `codex-stop.log`: one line per notification, listing which details were found.
- `delivery-errors.log`: failed Discord sends.

Set `CODE_NOTIFY_CLAUDE_QUESTION_HEURISTIC=0` or `CODE_NOTIFY_CODEX_QUESTION_HEURISTIC=0` to stop replies ending in a question from being labelled "may need your reply".

The final reply text is not sent to Discord. The code for it is commented out in `notify.ps1`.

## Tests

```powershell
node --test tests/codex.test.js tests/claude.test.js
python tests/test_install.py
```
