"""Install the Codex and Claude Code hooks for the current user.

python install.py                  preview, changes nothing
python install.py --apply          install or update, backing up every replaced file
python install.py --rollback DIR   undo one install, using the backup folder it printed

Safe to rerun. Discord and toast hooks are Windows only; elsewhere only save-final is installed.
"""
import argparse
import json
import os
import shutil
import subprocess
import sys
from datetime import datetime
from pathlib import Path

REPO = Path(__file__).resolve().parent
CLAUDE = Path.home() / ".claude"
CODEX = Path(os.environ.get("CODEX_HOME") or Path.home() / ".codex")
CONFIG = Path.home() / ".config" / "code-notify"
WINDOWS = os.name == "nt"
PYTHON = Path(sys.executable).as_posix()
NOTIFICATION_TYPES = "permission_prompt|idle_prompt|agent_needs_input|elicitation_dialog"


def codex_hook(program, script, timeout):
    command = subprocess.list2cmdline([program, (CODEX / "hooks" / script).as_posix()])
    return {"type": "command", "command": command, "timeout": timeout}


def claude_hook(program, script, arg, timeout):
    path = (CLAUDE / "notifications" / script).as_posix()
    return {"type": "command", "command": program, "args": [path, arg], "timeout": timeout}


def register(settings, event, script, hook, matcher=None):
    """Update the hook that already runs this script, or add it."""
    groups = settings.setdefault("hooks", {}).setdefault(event, [])
    for group in groups:
        for existing in group.get("hooks", []):
            if script in json.dumps([existing.get("command"), existing.get("args")]):
                existing.update(hook)
                return
    groups.append({"matcher": matcher, "hooks": [hook]} if matcher else {"hooks": [hook]})


def load(path):
    return json.loads(path.read_text(encoding="utf-8-sig")) if path.exists() else {}


def plan():
    """Return {destination: new bytes} for everything that should exist."""
    files = {}

    def copy(source, dest):
        files[dest] = (REPO / source).read_bytes()

    def save_json(path, data):
        if data != load(path):
            files[path] = (json.dumps(data, indent=2, ensure_ascii=False) + "\n").encode("utf-8")

    if WINDOWS:
        copy("shared/session_title.py", CONFIG / "session_title.py")
        copy("shared/toasty/toasty.exe", CONFIG / "toasty.exe")
        copy("shared/notify.ps1", CLAUDE / "notifications" / "notify.ps1")
        if not (CONFIG / "channels.json").exists():
            save_json(CONFIG / "channels.json", {
                "enabled": True,
                "channels": [{"name": "discord", "provider": "discord", "url": ""}],
            })

    if CODEX.is_dir():
        hooks = load(CODEX / "hooks.json")
        copy("shared/save-final.py", CODEX / "hooks" / "save-final.py")
        register(hooks, "Stop", "save-final.py", codex_hook(PYTHON, "save-final.py", 10))
        if WINDOWS:
            copy("shared/notify-toast.py", CODEX / "hooks" / "notify-toast.py")
            copy("codex/code-notify-stop.js", CODEX / "hooks" / "code-notify-stop.js")
            copy("codex/codex-rollout.js", CODEX / "hooks" / "codex-rollout.js")
            register(hooks, "Stop", "notify-toast.py", codex_hook(PYTHON, "notify-toast.py", 10))
            register(hooks, "Stop", "code-notify-stop.js", codex_hook("node", "code-notify-stop.js", 25))
        save_json(CODEX / "hooks.json", hooks)
    else:
        print(f"SKIPPED Codex: {CODEX} not found. Run Codex once, then rerun this.")

    if CLAUDE.is_dir():
        settings = load(CLAUDE / "settings.json")
        copy("shared/save-final.py", CLAUDE / "notifications" / "save-final.py")
        register(settings, "Stop", "save-final.py", claude_hook(PYTHON, "save-final.py", "claude", 10))
        if WINDOWS:
            copy("shared/notify-toast.py", CLAUDE / "notifications" / "notify-toast.py")
            copy("claude/claude-notify.js", CLAUDE / "notifications" / "claude-notify.js")
            discord = claude_hook("node", "claude-notify.js", "--hook", 25)
            register(settings, "Stop", "notify-toast.py", claude_hook(PYTHON, "notify-toast.py", "claude", 10))
            register(settings, "Stop", "claude-notify.js", discord)
            register(settings, "Notification", "claude-notify.js", discord, NOTIFICATION_TYPES)
            script = CLAUDE / "statusline-command.js"
            status_line = settings.setdefault(
                "statusLine", {"type": "command", "command": f'node "{script.as_posix()}"'})
            if script.name in str(status_line.get("command")):
                copy("claude/statusline-command.js", script)
            else:
                print("WARNING: you have a different Claude status line, so it was left alone.\n"
                      "  Claude's Discord messages will lack usage limits and context.")
        save_json(CLAUDE / "settings.json", settings)
    else:
        print(f"SKIPPED Claude Code: {CLAUDE} not found. Run Claude Code once, then rerun this.")

    return {dest: data for dest, data in files.items()
            if not dest.exists() or dest.read_bytes() != data}


def write(path, data):
    path.parent.mkdir(parents=True, exist_ok=True)
    temp = path.with_name(path.name + ".tmp")
    temp.write_bytes(data)
    os.replace(temp, path)


def apply(files):
    backup = CONFIG / "backups" / datetime.now().strftime("%Y%m%d-%H%M%S")
    backup.mkdir(parents=True)
    manifest = []
    for number, dest in enumerate(files):
        saved = backup / f"{number}-{dest.name}"
        if dest.exists():
            shutil.copy2(dest, saved)
        manifest.append({"Destination": str(dest), "Existed": dest.exists(), "BackupFile": str(saved)})
    write(backup / "manifest.json", json.dumps(manifest, indent=2).encode("utf-8"))
    for dest, data in files.items():
        write(dest, data)
    print(f"Installed. To undo: python install.py --rollback \"{backup}\"")


def rollback(backup):
    for entry in load(backup / "manifest.json") or sys.exit(f"No manifest.json in {backup}"):
        dest = Path(entry["Destination"])
        if entry["Existed"]:
            write(dest, Path(entry["BackupFile"]).read_bytes())
        else:
            dest.unlink(missing_ok=True)
        print(f"{'Restored' if entry['Existed'] else 'Removed'} {dest}")


def check_setup():
    if not WINDOWS:
        return
    if not shutil.which("node"):
        print("MISSING: Node.js is not in PATH. Discord messages need it.")
    if not shutil.which("pwsh"):
        print("MISSING: PowerShell 7 is not in PATH. Discord messages will use PowerShell 5.1 instead.")
    if not any(channel.get("url") for channel in load(CONFIG / "channels.json").get("channels", [])):
        print(f"TO DO: paste your Discord webhook URL into {CONFIG / 'channels.json'}")


def main():
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--apply", action="store_true")
    parser.add_argument("--rollback", type=Path, metavar="DIR")
    args = parser.parse_args()
    if args.rollback:
        return rollback(args.rollback)
    files = plan()
    for dest in files:
        print(f"{'UPDATE' if dest.exists() else 'CREATE'} {dest}")
    if not files:
        print("Everything is already up to date.")
    elif args.apply:
        apply(files)
    else:
        print("Preview only. Run again with --apply to install.")
    check_setup()


if __name__ == "__main__":
    main()
