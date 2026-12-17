#!/usr/bin/env python3
"""
Install or remove AgentPets on Windows.
  python windows\\install.py               install, add Claude Code hooks, start with Windows
  python windows\\install.py --no-hooks    install without touching any agent config
  python windows\\install.py --with-claude-quota   also sync usage through Claude Code's statusLine
  python windows\\install.py --remove      remove everything this script added
"""

import importlib.util
import json
import shutil
import subprocess
import sys
from pathlib import Path

import win_common as common

HERE = Path(__file__).resolve().parent
SCRIPTS = HERE.parent / "scripts"
APP_DIR = common.DATA_DIR
FILES = ["agent_pets.pyw", "agent-pets-report.py", "dialogs.py", "engine.py", "i18n.py", "install.py", "looks.py",
         "popups.py", "sprites.py", "win_common.py", "winapi.py", "SETUP_FOR_AGENTS.md"]


def load_hooks_module():
    """The shared, backup-safe hook merger, with the command pointed at our reporter."""
    path = SCRIPTS / "install-hooks.py"
    if not path.exists():
        path = APP_DIR / "install_hooks_core.py"
    spec = importlib.util.spec_from_file_location("install_hooks_core", path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    python = Path(sys.executable).with_name("python.exe").as_posix()
    # Forward slashes and quotes work in every shell Claude Code may use for hooks
    module.REPORTER = f'"{python}" "{(APP_DIR / "agent-pets-report.py").as_posix()}"'
    return module


def drop_gating_hooks() -> None:
    """Antigravity on Windows treats a PreToolUse hook without a decision as a denial, and answering
    "allow" would skip the user's approvals. So never gate: the app reads the transcript instead."""
    path = Path.home() / ".gemini" / "config" / "hooks.json"
    if not path.exists():
        return
    data = json.loads(path.read_text(encoding="utf-8") or "{}")
    if data.get("agent-pets", {}).pop("PreToolUse", None) is not None:
        path.write_text(json.dumps(data, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")


def stop_running() -> None:
    subprocess.run(
        ["powershell", "-NoProfile", "-Command",
         "Get-CimInstance Win32_Process -Filter \"Name='pythonw.exe'\" | "
         "Where-Object { $_.CommandLine -like '*AgentPets*agent_pets.pyw*' } | "
         "ForEach-Object { Stop-Process -Id $_.ProcessId }"],
        check=False,
    )


def install(hooks: bool, claude_quota: bool = False) -> None:
    stop_running()
    APP_DIR.mkdir(parents=True, exist_ok=True)
    for name in FILES:
        if HERE != APP_DIR:
            shutil.copy2(HERE / name, APP_DIR / name)
    if HERE != APP_DIR:
        shutil.copytree(HERE / "lang", APP_DIR / "lang", dirs_exist_ok=True)
    if SCRIPTS.exists():
        shutil.copy2(SCRIPTS / "agent-pets-report.py", APP_DIR / "reporter_core.py")
        shutil.copy2(SCRIPTS / "install-hooks.py", APP_DIR / "install_hooks_core.py")
    if hooks:
        module = load_hooks_module()
        module.update_claude_hooks(enable_quota_statusline=claude_quota)
        module.update_antigravity_hooks()
        drop_gating_hooks()
    app = APP_DIR / "agent_pets.pyw"
    common.set_autostart(True, app)
    subprocess.Popen([common.pythonw(), str(app)], creationflags=subprocess.DETACHED_PROCESS)
    print(f"Installed to {APP_DIR}")


def remove() -> None:
    stop_running()
    module = load_hooks_module()
    module.update_claude_hooks(remove=True)
    module.update_antigravity_hooks(remove=True)
    common.set_autostart(False, APP_DIR / "agent_pets.pyw")
    shutil.rmtree(APP_DIR, ignore_errors=True)
    print("Removed AgentPets. Config backups next to the agent settings were kept.")


if __name__ == "__main__":
    if "--remove" in sys.argv[1:]:
        remove()
    else:
        install(hooks="--no-hooks" not in sys.argv[1:], claude_quota="--with-claude-quota" in sys.argv[1:])
