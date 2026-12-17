"""16 languages. Strings live in lang/<code>.json, keyed by id; English is the fallback."""

import ctypes
import json
import locale
import os
import re
from pathlib import Path

HERE = Path(__file__).resolve().parent
CONFIG = Path(os.environ.get("LOCALAPPDATA") or Path.home() / "AppData" / "Local") / "AgentPets" / "config.json"

LANGUAGES = {
    "en": "English", "zh-Hans": "简体中文", "zh-Hant": "繁體中文", "ja": "日本語", "ko": "한국어",
    "es": "Español", "fr": "Français", "de": "Deutsch", "pt-BR": "Português (Brasil)", "it": "Italiano",
    "ru": "Русский", "id": "Bahasa Indonesia", "vi": "Tiếng Việt", "th": "ไทย", "tr": "Türkçe", "pl": "Polski",
}


def system_language() -> str:
    lcid = ctypes.windll.kernel32.GetUserDefaultUILanguage()
    name = locale.windows_locale.get(lcid, "en_US").replace("_", "-")
    primary = name.split("-")[0]
    if primary == "zh":
        return "zh-Hant" if name.split("-")[-1] in ("TW", "HK", "MO") else "zh-Hans"
    if primary == "pt":
        return "pt-BR"
    return primary if primary in LANGUAGES else "en"


def chosen() -> str:
    """The saved choice, or "" to follow the system."""
    try:
        value = json.loads(CONFIG.read_text(encoding="utf-8")).get("language", "")
    except (OSError, ValueError, AttributeError):
        value = ""
    return value if value in LANGUAGES else ""


def current() -> str:
    env = os.environ.get("AGENTPETS_LANG", "")
    if env in LANGUAGES:
        return env
    if env:
        return "zh-Hans" if env.startswith("zh") else "en"
    return chosen() or system_language()


def load(code: str) -> dict:
    try:
        return json.loads((HERE / "lang" / f"{code}.json").read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return {}


_english = load("en")
_table = {}


def set_language(code: str) -> None:
    global _table
    _table = load(code)


def tr(key: str, **values) -> str:
    text = _table.get(key) or _english.get(key, key)
    try:
        return text.format(**values)
    except (KeyError, IndexError, ValueError):
        return _english.get(key, key).format(**values)


def from_english(sentence: str) -> str:
    """Translate an already formatted English sentence, as the shared reporter produces them."""
    for key, template in _english.items():
        if not key.startswith("rep_"):
            continue
        pattern = "".join(f"(?P<{p[1:-1]}>.*?)" if p.startswith("{") else re.escape(p)
                          for p in re.split(r"(\{\w+\})", template))
        match = re.fullmatch(pattern, sentence)
        if match:
            return tr(key, **match.groupdict())
    return sentence


set_language(current())
