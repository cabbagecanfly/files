"""Stop hook: Toasty notification with session title, project fallback.

Usage: notify-toast.py [codex|claude] < hook.json
"""
import json
import subprocess
import sys
from pathlib import Path

CONFIG = Path.home() / ".config" / "code-notify"
sys.path.insert(0, str(CONFIG))

# No argument means codex: changing that hook's command would make Codex ask to trust it again.
AGENT = sys.argv[1] if len(sys.argv) > 1 else "codex"

try:
    from session_title import get_title
    event = json.load(sys.stdin)
    if not event.get("stop_hook_active"):
        project = Path(event.get("cwd") or "").name or "Unknown project"
        title = get_title(AGENT, event)
        message = f"{title}\nProject: {project}" if title else f"Project: {project}"
        subprocess.run(
            [str(CONFIG / "toasty.exe"), message, "-t", f"{AGENT.capitalize()} finished", "--app", AGENT],
            timeout=8,
            check=True,
        )
except Exception as exc:
    print(f"{AGENT.capitalize()} toast notification failed: {exc}", file=sys.stderr)
finally:
    print("{}")
