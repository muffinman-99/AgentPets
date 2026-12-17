#!/usr/bin/env python3
"""
Safely installs or removes AgentPets hooks for Claude Code and Antigravity.
Always backs up existing configuration files before editing.
Usage:
  python3 scripts/install-hooks.py            # install/update hooks
  python3 scripts/install-hooks.py --remove   # remove AgentPets hooks cleanly
"""

import json
import shutil
import sys
from pathlib import Path

HOME = Path.home()
REPORTER = str(HOME / ".local" / "bin" / "agent-pets-report")
MARKERS = ("agent-pets-report", "agent-desk-report")


def is_our_hook_entry(entry: dict) -> bool:
    if not isinstance(entry, dict):
        return False
    for h in entry.get("hooks") or []:
        cmd = str(h.get("command") or "")
        if any(m in cmd for m in MARKERS):
            return True
    return False


def update_claude_hooks(remove: bool = False, enable_quota_statusline: bool = False) -> None:
    settings_path = HOME / ".claude" / "settings.json"
    if not settings_path.exists():
        if remove or not settings_path.parent.is_dir():
            print(f"Skip Claude hooks: {settings_path} not found")
            return
        # Fresh Claude Code installs may have no settings file yet
        settings_path.write_text("{}\n", encoding="utf-8")

    backup_path = HOME / ".claude" / "settings.json.bak.agent-pets"
    if not backup_path.exists() and not remove:
        shutil.copy2(settings_path, backup_path)
        print(f"Backed up Claude settings to {backup_path}")

    with open(settings_path, "r", encoding="utf-8") as f:
        data = json.load(f)

    hooks = data.setdefault("hooks", {})
    events = ["UserPromptSubmit", "PreToolUse", "PostToolUse", "Notification", "Stop"]

    for event in events:
        entries = [e for e in hooks.get(event, []) if not is_our_hook_entry(e)]
        if not remove:
            entries.append({
                "matcher": "",
                "hooks": [
                    {
                        "type": "command",
                        "command": f"{REPORTER} --hook claude {event}",
                        "timeout": 5,
                    }
                ],
            })
        if entries:
            hooks[event] = entries
        elif event in hooks:
            del hooks[event]

    if not hooks and "hooks" in data:
        del data["hooks"]

    # Optional: configure official Claude Code statusLine for 5h/weekly quota sync
    if remove:
        sl = data.get("statusLine")
        if isinstance(sl, dict) and "agent-pets-report" in str(sl.get("command") or ""):
            del data["statusLine"]
    elif enable_quota_statusline:
        if "statusLine" not in data:
            data["statusLine"] = {
                "type": "command",
                "command": f"{REPORTER} --claude-statusline",
            }
            print("Enabled official Claude Code statusLine quota sync")
        else:
            print("Skip statusLine: user already has a custom statusLine configured")

    with open(settings_path, "w", encoding="utf-8") as f:
        json.dump(data, f, indent=2, ensure_ascii=False)
        f.write("\n")
    print(f"{'Removed' if remove else 'Updated'} Claude hooks in {settings_path}")


def update_antigravity_hooks(remove: bool = False) -> None:
    hooks_path = HOME / ".gemini" / "config" / "hooks.json"
    if remove and not hooks_path.exists():
        return
    if not remove and not (HOME / ".gemini").exists():
        print("Skip Antigravity hooks: ~/.gemini not found")
        return

    hooks_path.parent.mkdir(parents=True, exist_ok=True)
    data = {}
    if hooks_path.exists():
        backup_path = HOME / ".gemini" / "config" / "hooks.json.bak.agent-pets"
        if not backup_path.exists() and not remove:
            shutil.copy2(hooks_path, backup_path)
            print(f"Backed up Antigravity hooks to {backup_path}")
        with open(hooks_path, "r", encoding="utf-8") as f:
            raw = f.read().strip()
            if raw:
                data = json.loads(raw)

    # Remove any legacy agent-desk or existing agent-pets block
    data.pop("agent-desk", None)
    data.pop("agent-pets", None)

    if not remove:
        data["agent-pets"] = {
            "enabled": True,
            "PreInvocation": [
                {
                    "type": "command",
                    "command": f"{REPORTER} --hook antigravity PreInvocation",
                    "timeout": 5,
                }
            ],
            "PreToolUse": [
                {
                    "matcher": "*",
                    "hooks": [
                        {
                            "type": "command",
                            "command": f"{REPORTER} --hook antigravity PreToolUse",
                            "timeout": 5,
                        }
                    ],
                }
            ],
            "PostToolUse": [
                {
                    "matcher": "*",
                    "hooks": [
                        {
                            "type": "command",
                            "command": f"{REPORTER} --hook antigravity PostToolUse",
                            "timeout": 5,
                        }
                    ],
                }
            ],
            "Stop": [
                {
                    "type": "command",
                    "command": f"{REPORTER} --hook antigravity Stop",
                    "timeout": 5,
                }
            ],
        }

    with open(hooks_path, "w", encoding="utf-8") as f:
        json.dump(data, f, indent=2, ensure_ascii=False)
        f.write("\n")
    print(f"{'Removed' if remove else 'Updated'} Antigravity hooks in {hooks_path}")


if __name__ == "__main__":
    remove_mode = "--remove" in sys.argv[1:]
    with_quota = "--with-claude-quota" in sys.argv[1:]
    update_claude_hooks(remove=remove_mode, enable_quota_statusline=with_quota)
    update_antigravity_hooks(remove=remove_mode)
