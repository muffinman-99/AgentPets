"""Paths and autostart shared by the pet app and the installer."""

import os
import sys
import winreg
from pathlib import Path

DATA_DIR = Path(os.environ.get("LOCALAPPDATA") or Path.home() / "AppData" / "Local") / "AgentPets"
RUN_KEY = r"Software\Microsoft\Windows\CurrentVersion\Run"


def pythonw() -> str:
    """The console-less interpreter next to the running one."""
    candidate = Path(sys.executable).with_name("pythonw.exe")
    return str(candidate if candidate.exists() else sys.executable)


def autostart_enabled() -> bool:
    try:
        with winreg.OpenKey(winreg.HKEY_CURRENT_USER, RUN_KEY) as key:
            winreg.QueryValueEx(key, "AgentPets")
        return True
    except OSError:
        return False


def set_autostart(enabled: bool, app: Path) -> None:
    with winreg.CreateKey(winreg.HKEY_CURRENT_USER, RUN_KEY) as key:
        if enabled:
            winreg.SetValueEx(key, "AgentPets", 0, winreg.REG_SZ, f'"{pythonw()}" "{app}"')
        elif autostart_enabled():
            winreg.DeleteValue(key, "AgentPets")
