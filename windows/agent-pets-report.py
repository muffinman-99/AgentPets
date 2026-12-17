#!/usr/bin/env python3
"""
Windows wrapper around the shared reporter (scripts/agent-pets-report.py).
Same command line; only the OS-specific parts are replaced.
"""

import importlib.util
import os
import re
import sys
import time
from datetime import datetime, timedelta
from pathlib import Path

HERE = Path(__file__).resolve().parent


def load_core():
    # Installed: reporter_core.py sits next to us. In the repo: ../scripts/
    path = HERE / "reporter_core.py"
    if not path.exists():
        path = HERE.parent / "scripts" / "agent-pets-report.py"
    spec = importlib.util.spec_from_file_location("reporter_core", path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


sys.path.insert(0, str(HERE))
import i18n  # noqa: E402


def translate(zh: str, en: str) -> str:
    """The shared reporter writes Chinese and English; other languages are matched from the English."""
    lang = i18n.current()
    if lang == "zh-Hans":
        return zh
    return en if lang == "en" else i18n.from_english(en)


def detect_terminal_app() -> str:
    if os.environ.get("WT_SESSION"):
        return "Windows Terminal"
    if os.environ.get("TERM_PROGRAM") == "vscode":
        return "Visual Studio Code"
    return "Terminal"


def with_local_fallback(parse):
    """Windows ships no time zone database. The CLI reports the local zone, so local time is equivalent."""
    def parse_reset(text: str, tz_name: str):
        value = parse(text, tz_name)
        if value:
            return value
        match = re.match(r"(?:([A-Z][a-z]{2}) (\d{1,2})(?:, \d{4})?(?: at|,)? )?(\d{1,2})(?::(\d\d))?\s*([ap]m)", text.strip())
        if not match:
            return None
        month, day, hour, minute, ampm = match.groups()
        now = datetime.now()
        when = now.replace(hour=int(hour) % 12 + (12 if ampm == "pm" else 0), minute=int(minute or 0),
                           second=0, microsecond=0)
        if month:
            when = when.replace(month="Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec".split().index(month) + 1,
                                day=int(day))
            if (now - when).days > 180:
                when = when.replace(year=when.year + 1)
        elif when < now:
            when += timedelta(days=1)
        return when.timestamp()
    return parse_reset


def doctor() -> None:
    """Windows version of --doctor. Prints facts only, never file contents."""
    def yn(value) -> str:
        return "yes" if value else "NO"

    def mentions_us(path: Path) -> bool:
        try:
            return "agent-pets-report" in path.read_text(encoding="utf-8")
        except OSError:
            return False

    import engine
    import winapi
    import win_common
    home = Path.home()
    print("app installed:", yn((win_common.DATA_DIR / "agent_pets.pyw").exists()))
    print("app running:", yn(any("agent_pets.pyw" in winapi.command_line(pid)
                                 for pid, _, name in winapi.processes() if name.startswith("python"))))
    print("starts with Windows:", yn(win_common.autostart_enabled()))
    print("Claude Code hooks:", yn(mentions_us(home / ".claude" / "settings.json")))
    print("Antigravity hooks:", yn(mentions_us(home / ".gemini" / "config" / "hooks.json")))
    for provider in engine.PROVIDERS:
        print(f"quota source {provider} available:", yn(engine.provider_available(provider)))
    enabled = (engine.read_json(engine.CONFIG) or {}).get("quota_providers") or []
    print("quota sources enabled:", " ".join(enabled) or "none")


_replace = os.replace


def replace_with_retry(src, dst):
    """Windows refuses to replace a file while the pet app is reading it."""
    for _ in range(20):
        try:
            return _replace(src, dst)
        except PermissionError:
            time.sleep(0.02)
    return _replace(src, dst)


def main():
    # Hook payloads are UTF-8; Windows would otherwise decode them with the ANSI code page
    for stream in (sys.stdin, sys.stdout, sys.stderr):
        if stream is not None:
            stream.reconfigure(encoding="utf-8", errors="replace")
    core = load_core()
    core.T = translate
    core.parse_claude_reset = with_local_fallback(core.parse_claude_reset)
    core.doctor = doctor
    core.detect_terminal_app = detect_terminal_app
    os.replace = replace_with_retry
    core.main()


if __name__ == "__main__":
    main()
