#!/usr/bin/env python3
"""
AgentPets status reporter (~/.local/bin/agent-pets-report)
Supports:
  1. Claude Code hooks:   agent-pets-report --hook claude <event_hint>
     - Auto-routes Claude Desktop Code (CLAUDE_CODE_ENTRYPOINT == "claude-desktop") -> claude_app
     - Auto-routes Terminal Claude CLI -> claude_cli
  2. Antigravity hooks:   agent-pets-report --hook antigravity <event_hint>
     - Auto-routes Antigravity CLI (antigravity-cli in path) -> agy_cli
     - Auto-routes Antigravity App -> agy_app
  3. Direct CLI report:   agent-pets-report <agent> <state> [task] [detail] [appName] [sessionId]
     Agents: claude_app, claude_cli, codex, agy_app, agy_cli, gemini, muse, cursor, windsurf, opencode, aider
     States: working, thinking, approval, stuck, waiting_reply, idle
"""

import json
import os
import platform
import plistlib
import re
import shutil
import subprocess
import sys
import tempfile
import time
from datetime import datetime, timedelta
from pathlib import Path

STATUS_DIR = Path.home() / ".local" / "share" / "agent-pets" / "status"
QUOTA_DIR = Path.home() / ".local" / "share" / "agent-pets" / "quota"
SESSION_TTL_SECONDS = 1800

STATE_PRIORITY = {
    "approval": 6,
    "stuck": 5,
    "working": 4,
    "thinking": 3,
    "waiting_reply": 2,
    "idle": 1,
    "offline": 0,
}


def is_chinese() -> bool:
    """Follow the app's language choice, else the system. AGENTPETS_LANG=zh|en overrides.
    Only Simplified Chinese is written here; the app translates the English sentences into other languages."""
    lang = os.environ.get("AGENTPETS_LANG", "")
    prefs = Path.home() / "Library" / "Preferences"
    for plist, key in (("com.agentpets.app.plist", "AgentPets.language"), (".GlobalPreferences.plist", "AppleLanguages")):
        if lang:
            break
        try:
            with open(prefs / plist, "rb") as f:
                value = plistlib.load(f)[key]
            lang = value[0] if isinstance(value, list) else value
        except Exception:
            pass
    lang = lang or os.environ.get("LANG", "")
    return lang.startswith("zh") and not any(tag in lang for tag in ("Hant", "TW", "HK", "MO"))


def T(zh: str, en: str) -> str:
    return zh if is_chinese() else en


def detect_terminal_app() -> str:
    term_prog = os.environ.get("TERM_PROGRAM", "")
    mapping = {
        "Apple_Terminal": "Terminal",
        "iTerm.app": "iTerm2",
        "ghostty": "Ghostty",
        "WarpTerminal": "Warp",
        "vscode": "Visual Studio Code",
    }
    return mapping.get(term_prog, "")


def normalize_agent(agent: str) -> str:
    a = agent.lower().strip()
    aliases = {
        "claude": "claude_cli",
        "cc": "claude_cli",
        "agy": "agy_app",
        "antigravity": "agy_app",
        "antigravity_app": "agy_app",
        "antigravity_cli": "agy_cli",
    }
    return aliases.get(a, a)


def write_status(
    agent: str,
    state: str,
    task: str = "",
    detail: str = "",
    app_name: str = "",
    session_id: str = "default",
    pending_command: bool = False,
) -> None:
    STATUS_DIR.mkdir(parents=True, exist_ok=True)
    agent_id = normalize_agent(agent)
    target = STATUS_DIR / f"{agent_id}.json"
    now = time.time()

    sessions = {}
    if target.exists():
        try:
            with open(target, "r", encoding="utf-8") as f:
                existing = json.load(f)
            raw_sessions = existing.get("sessions")
            if isinstance(raw_sessions, dict):
                for sid, sdata in raw_sessions.items():
                    if isinstance(sdata, dict) and (now - float(sdata.get("updatedAt", 0))) < SESSION_TTL_SECONDS:
                        sessions[sid] = sdata
        except Exception:
            sessions = {}

    sid = str(session_id or "default")
    sessions[sid] = {
        "state": state.lower(),
        "task": task[:160],
        "detail": detail[:240],
        "appName": app_name,
        "pid": os.getppid(),
        "updatedAt": now,
    }
    if pending_command:
        sessions[sid]["pendingCommand"] = True

    best_sid, best = max(
        sessions.items(),
        key=lambda kv: (
            STATE_PRIORITY.get(str(kv[1].get("state", "idle")).lower(), 0),
            float(kv[1].get("updatedAt", 0)),
        ),
    )

    active_count = sum(
        1 for s in sessions.values()
        if str(s.get("state", "idle")).lower() in ("approval", "stuck", "working", "thinking", "waiting_reply")
    )
    total_sessions = len(sessions)

    agg_detail = best.get("detail") or ""
    if total_sessions > 1:
        suffix = T(f" · 共 {total_sessions} 个会话（{active_count} 活跃）", f" · {total_sessions} sessions ({active_count} active)")
        agg_detail = (agg_detail + suffix) if agg_detail else suffix.lstrip(" · ")

    payload = {
        "agent": agent_id,
        "state": best["state"],
        "task": best["task"],
        "detail": agg_detail[:240],
        "appName": best.get("appName") or app_name,
        "pid": best.get("pid") or os.getppid(),
        "updatedAt": best["updatedAt"],
        "activeSessionId": best_sid,
        "sessionCount": total_sessions,
        "sessions": sessions,
    }

    fd, tmp_path = tempfile.mkstemp(dir=str(STATUS_DIR), suffix=".tmp")
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            json.dump(payload, f, ensure_ascii=False)
        os.replace(tmp_path, target)
    except Exception:
        try:
            os.unlink(tmp_path)
        except OSError:
            pass


def session_state(agent_id: str, session_id: str) -> str:
    try:
        with open(STATUS_DIR / f"{agent_id}.json", "r", encoding="utf-8") as f:
            return str(json.load(f)["sessions"][session_id]["state"])
    except Exception:
        return ""


def read_stdin_json() -> dict:
    try:
        if not sys.stdin.isatty():
            raw = sys.stdin.read().strip()
            if raw:
                return json.loads(raw)
    except Exception:
        pass
    return {}


def handle_claude_hook(event_hint: str) -> None:
    data = read_stdin_json()
    event = data.get("hook_event_name") or event_hint
    tool = data.get("tool_name") or ""
    notif_type = data.get("notification_type") or ""
    message = data.get("message") or ""
    cwd = data.get("cwd") or ""
    proj = Path(cwd).name if cwd else ""
    session_id = data.get("session_id") or f"ppid-{os.getppid()}"

    is_desktop = os.environ.get("CLAUDE_CODE_ENTRYPOINT") == "claude-desktop"
    agent_id = "claude_app" if is_desktop else "claude_cli"
    display_label = "Claude App" if is_desktop else "Claude CLI"
    app_name = "Claude" if is_desktop else (detect_terminal_app() or "Terminal")

    if event == "Notification":
        if notif_type in ("permission_prompt", "elicitation_dialog") or "approv" in message.lower() or "permission" in message.lower():
            write_status(agent_id, "approval", message or T("等待你的权限审批！", "Waiting for your permission!"), T(f"项目: {proj}", f"Project: {proj}") if proj else T(f"请切回 {display_label} 确认", f"Switch to {display_label} to confirm"), app_name, session_id)
        elif notif_type == "idle_prompt":
            # Fires ~60s after Stop; re-stamping would bring back a "?" the user already saw
            if session_state(agent_id, session_id) == "waiting_reply":
                return
            write_status(agent_id, "waiting_reply", T("等待你的下一步回复", "Waiting for your reply"), T(f"项目: {proj}", f"Project: {proj}") if proj else "", app_name, session_id)
        else:
            write_status(agent_id, "approval", message or T(f"{display_label} 正在等你确认", f"{display_label} is waiting for you"), T(f"项目: {proj}", f"Project: {proj}") if proj else "", app_name, session_id)
    elif event == "PermissionRequest":
        write_status(agent_id, "approval", T(f"请求权限：{tool}", f"Permission needed: {tool}") if tool else T("等待权限审批！", "Waiting for permission!"), message or T(f"项目: {proj}", f"Project: {proj}"), app_name, session_id)
    elif event == "UserPromptSubmit":
        write_status(agent_id, "thinking", T("收到指令，思考中...", "Got it, thinking..."), T(f"项目: {proj}", f"Project: {proj}") if proj else "", app_name, session_id)
    elif event == "PreToolUse" and tool in ("AskUserQuestion", "ExitPlanMode"):
        # These tools block until the user answers, so they alert like an approval
        ask = T("在问你问题，等你选择！", "Has a question for you!") if tool == "AskUserQuestion" else T("计划写好了，等你批准！", "Plan ready for your approval!")
        write_status(agent_id, "approval", ask, T(f"项目: {proj}", f"Project: {proj}") if proj else "", app_name, session_id)
    elif event == "PreToolUse":
        write_status(agent_id, "working", T(f"执行工具：{tool}", f"Running: {tool}") if tool else T("干活中...", "Working..."), T(f"项目: {proj}", f"Project: {proj}") if proj else "", app_name, session_id)
    elif event == "PostToolUse":
        write_status(agent_id, "working", T(f"处理 {tool} 结果...", f"Reading {tool} result...") if tool else T("处理结果中...", "Reading result..."), T(f"项目: {proj}", f"Project: {proj}") if proj else "", app_name, session_id)
    elif event == "Stop":
        write_status(agent_id, "waiting_reply", T("本轮已完成，等你回复～", "Done, your turn"), T(f"项目: {proj}", f"Project: {proj}") if proj else "", app_name, session_id)
    else:
        write_status(agent_id, "working", T(f"事件：{event}", f"Event: {event}"), "", app_name, session_id)


def handle_antigravity_hook(event_hint: str) -> None:
    data = read_stdin_json()
    event = data.get("hookEventName") or event_hint
    tool_call = data.get("toolCall") or {}
    tool_name = tool_call.get("name") or ""
    cwd = data.get("cwd") or ""
    proj = Path(cwd).name if cwd else ""
    session_id = data.get("conversationId") or f"ppid-{os.getppid()}"

    transcript = str(data.get("transcriptPath") or "")
    artifact_dir = str(data.get("artifactDirectoryPath") or "")
    is_cli = ("antigravity-cli" in transcript) or ("antigravity-cli" in artifact_dir)
    target_agent = "agy_cli" if is_cli else "agy_app"
    app_name = (detect_terminal_app() or "Terminal") if is_cli else "Antigravity"

    if event == "PreInvocation":
        write_status(target_agent, "thinking", T("思考规划中...", "Thinking..."), T(f"目录: {proj}", f"Folder: {proj}") if proj else T(f"{app_name} 运行中", f"{app_name} running"), app_name, session_id)
    elif event == "PreToolUse":
        if tool_name == "ask_question":
            write_status(target_agent, "approval", T("向你发起了提问，等待回复！", "Asked you a question!"), T(f"目录: {proj}", f"Folder: {proj}") if proj else "", app_name, session_id)
        else:
            # Antigravity has no permission event; the app infers it from run_command never starting
            write_status(target_agent, "working", T(f"执行工具：{tool_name}", f"Running: {tool_name}") if tool_name else T("干活中...", "Working..."), T(f"目录: {proj}", f"Folder: {proj}") if proj else "", app_name, session_id, pending_command=tool_name == "run_command")
    elif event == "PostToolUse":
        write_status(target_agent, "working", T(f"处理 {tool_name} 结果...", f"Reading {tool_name} result...") if tool_name else T("处理结果中...", "Reading result..."), T(f"目录: {proj}", f"Folder: {proj}") if proj else "", app_name, session_id)
    elif event == "Stop":
        write_status(target_agent, "waiting_reply", T("已回复，正在等你回应～", "Replied, your turn"), T(f"目录: {proj}", f"Folder: {proj}") if proj else "", app_name, session_id)
    else:
        write_status(target_agent, "working", T(f"运行中 ({event})", f"Running ({event})"), "", app_name, session_id)

    sys.stdout.write("{}\n")
    sys.stdout.flush()


def write_quota(agent: str, five_h: str, weekly: str = "", five_h_reset: str = "", weekly_reset: str = "") -> None:
    QUOTA_DIR.mkdir(parents=True, exist_ok=True)
    target = QUOTA_DIR / f"{agent.lower().strip()}.json"
    payload = {"updatedAt": time.time()}
    if five_h != "" and five_h != "-":
        try:
            payload["fiveHourPercent"] = float(five_h)
        except ValueError:
            pass
    if weekly != "" and weekly != "-":
        try:
            payload["weeklyPercent"] = float(weekly)
        except ValueError:
            pass
    if five_h_reset:
        payload["fiveHourReset"] = five_h_reset
    if weekly_reset:
        payload["weeklyReset"] = weekly_reset

    fd, tmp_path = tempfile.mkstemp(dir=str(QUOTA_DIR), suffix=".tmp")
    try:
        with os.fdopen(fd, "w", encoding="utf-8") as f:
            json.dump(payload, f, ensure_ascii=False)
        os.replace(tmp_path, target)
    except Exception:
        try:
            os.unlink(tmp_path)
        except OSError:
            pass


def write_windows(pool: str, windows: list, note: str = "") -> None:
    """Write quota/<pool>.json. windows: [{"label", "percent" (used), "resetsAt" (epoch), "group"}]"""
    QUOTA_DIR.mkdir(parents=True, exist_ok=True)
    payload = {"updatedAt": time.time(), "windows": windows}
    if note:
        payload["note"] = note
    fd, tmp_path = tempfile.mkstemp(dir=str(QUOTA_DIR), suffix=".tmp")
    with os.fdopen(fd, "w", encoding="utf-8") as f:
        json.dump(payload, f, ensure_ascii=False)
    os.replace(tmp_path, QUOTA_DIR / f"{pool}.json")


# MARK: - Quota refresh (asks each official CLI; AgentPets never reads credentials)

def find_cli(name: str) -> str:
    candidates = [
        Path.home() / ".local" / "bin" / name,
        Path("/opt/homebrew/bin") / name,
        Path("/usr/local/bin") / name,
    ]
    for p in candidates:
        if p.is_file() and os.access(p, os.X_OK):
            return str(p)
    return shutil.which(name) or ""


def run_cli(cmd: list) -> str:
    env = dict(os.environ)
    env.pop("CLAUDE_CODE_ENTRYPOINT", None)
    QUOTA_DIR.mkdir(parents=True, exist_ok=True)
    res = subprocess.run(
        cmd, cwd=str(QUOTA_DIR), env=env, stdin=subprocess.DEVNULL,
        stdout=subprocess.PIPE, stderr=subprocess.DEVNULL, timeout=60,
    )
    return res.stdout.decode("utf-8", "replace")


def parse_claude_reset(text: str, tz_name: str):
    """'Dec 16 at 9:30pm' / 'Dec 17 at 12am' / '9:30pm' -> epoch seconds, or None."""
    try:
        from zoneinfo import ZoneInfo
        tz = ZoneInfo(tz_name)
        now = datetime.now(tz)
        m = re.match(r"(?:([A-Z][a-z]{2}) (\d{1,2})(?:, \d{4})?(?: at|,)? )?(\d{1,2})(?::(\d\d))?\s*([ap]m)", text.strip())
        if not m:
            return None
        mon, day, hour, minute, ampm = m.groups()
        hour = int(hour) % 12 + (12 if ampm == "pm" else 0)
        dt = now.replace(hour=hour, minute=int(minute or 0), second=0, microsecond=0)
        if mon:
            month = "Jan Feb Mar Apr May Jun Jul Aug Sep Oct Nov Dec".split().index(mon) + 1
            dt = dt.replace(month=month, day=int(day))
            if (now - dt).days > 180:
                dt = dt.replace(year=dt.year + 1)
        elif dt < now:
            dt += timedelta(days=1)
        return dt.timestamp()
    except Exception:
        return None


def parse_claude_usage(text: str) -> list:
    windows = []
    for line in text.splitlines():
        m = re.match(r"\s*Current (session|week(?: \(([^)]*)\))?):\s*([\d.]+)% used(?:.*?resets (.+?) \(([^)]+)\))?", line)
        if not m:
            continue
        kind, scope, pct, reset, tz_name = m.groups()
        if kind == "session":
            label = "5h"
        elif not scope or scope == "all models":
            label = "周"
        else:
            label = "周·" + scope.replace(" only", "")
        entry = {"label": label, "percent": float(pct)}
        ts = parse_claude_reset(reset, tz_name) if reset else None
        if ts:
            entry["resetsAt"] = ts
        windows.append(entry)
    return windows


def parse_agy_usage(text: str) -> list:
    data = json.loads(text)["command"]["data"]
    windows = []
    for group in data.get("groups") or []:
        name = str(group.get("name") or "").replace(" models", "").replace(" Models", "")
        name = name.replace("Claude and GPT", "Claude/GPT")
        buckets = sorted(group.get("buckets") or [], key=lambda b: b.get("window") != "5h")
        for b in buckets:
            remaining = b.get("remaining_fraction")
            if remaining is None or b.get("disabled"):
                continue
            entry = {
                "group": name,
                "label": "周" if b.get("window") == "weekly" else str(b.get("window") or "?"),
                "percent": round((1 - float(remaining)) * 100, 1),
            }
            try:
                ts = datetime.fromisoformat(str(b.get("reset_time")).replace("Z", "+00:00")).timestamp()
                if ts > time.time():
                    entry["resetsAt"] = ts
            except ValueError:
                pass
            windows.append(entry)
    return windows


def read_codex_windows():
    """Codex writes rate_limits into its local session logs; only that field is read."""
    root = Path.home() / ".codex" / "sessions"
    if not root.is_dir():
        return None
    files = sorted(root.rglob("*.jsonl"), key=lambda p: p.stat().st_mtime, reverse=True)
    for path in files[:10]:
        limits = None
        with open(path, "r", encoding="utf-8", errors="ignore") as f:
            for line in f:
                if '"rate_limits"' not in line:
                    continue
                try:
                    limits = json.loads(line)["payload"]["rate_limits"] or limits
                except Exception:
                    pass
        if not limits:
            continue
        windows = []
        for key in ("primary", "secondary"):
            w = limits.get(key) or {}
            if w.get("used_percent") is None:
                continue
            resets = w.get("resets_at")
            if resets and float(resets) < time.time():
                continue  # window already reset, the old number is meaningless
            mins = w.get("window_minutes") or 0
            label = {300: "5h", 10080: "周", 43200: "月"}.get(mins, f"{int(mins) // 60}h")
            entry = {"label": label, "percent": float(w["used_percent"])}
            if resets:
                entry["resetsAt"] = float(resets)
            windows.append(entry)
        return windows
    return None


def refresh_quota(providers: set) -> None:
    """Queries only the providers named by the caller; none named means nothing runs."""
    def attempt(pool, fetch):
        try:
            windows = fetch()
            if windows is None:
                return
            if windows:
                write_windows(pool, windows)
                print(f"{pool}: {len(windows)} window(s)")
            elif pool == "codex":
                write_windows(pool, [], T("上次记录已过期，用一次 Codex 后更新", "Last record expired; use Codex once to update"))
                print(f"{pool}: local record expired")
            else:
                print(f"{pool}: no quota lines in CLI output", file=sys.stderr)
        except Exception as exc:  # one provider failing must not block the others
            print(f"{pool}: {exc.__class__.__name__}: {exc}", file=sys.stderr)

    claude = find_cli("claude")
    if claude and "claude" in providers:
        attempt("claude", lambda: parse_claude_usage(run_cli([
            claude, "-p", "/usage", "--no-session-persistence",
            "--strict-mcp-config", "--settings", '{"disableAllHooks":true}',
        ])))
    agy = find_cli("agy")
    if agy and "agy" in providers:
        attempt("agy", lambda: parse_agy_usage(run_cli([agy, "-p", "/usage", "--output-format", "json"])))
    if "codex" in providers:
        attempt("codex", read_codex_windows)


def handle_claude_statusline() -> None:
    """
    Official Claude Code statusLine consumer.
    Reads official JSON from stdin (rate_limits.five_hour / rate_limits.seven_day),
    writes ~/.local/share/agent-pets/quota/claude.json, and prints a compact status line.
    """
    data = read_stdin_json()
    rate_limits = data.get("rate_limits") or {}
    five = rate_limits.get("five_hour") or {}
    seven = rate_limits.get("seven_day") or {}

    five_pct = five.get("used_percentage")
    seven_pct = seven.get("used_percentage")
    five_reset = format_reset_delta(five.get("resets_at"))
    seven_reset = format_reset_delta(seven.get("resets_at"))

    windows = []
    for label, pct, raw in (("5h", five_pct, five), ("周", seven_pct, seven)):
        if pct is None:
            continue
        entry = {"label": label, "percent": float(pct)}
        ts = raw.get("resets_at")
        if isinstance(ts, (int, float)):
            entry["resetsAt"] = ts / 1000.0 if ts > 1e12 else float(ts)
        windows.append(entry)
    if windows:
        write_windows("claude", windows)

    parts = []
    model_name = (data.get("model") or {}).get("display_name") or ""
    if model_name:
        parts.append(model_name)
    if five_pct is not None:
        parts.append(f"5h {int(round(float(five_pct)))}%")
    if seven_pct is not None:
        parts.append(f"7d {int(round(float(seven_pct)))}%")
    if parts:
        sys.stdout.write(" · ".join(parts) + "\n")
        sys.stdout.flush()


def doctor() -> None:
    """Setup check for humans and agents. Prints facts only, never file contents."""
    def yn(value) -> str:
        return "yes" if value else "NO"

    def mentions_us(path: Path) -> bool:
        try:
            return "agent-pets-report" in path.read_text(encoding="utf-8")
        except OSError:
            return False

    home = Path.home()
    print("macOS:", platform.mac_ver()[0])
    print("app installed:", yn((home / "Applications" / "AgentPets.app").is_dir()))
    running = subprocess.run(["pgrep", "-x", "AgentPets"], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    print("app running:", yn(running.returncode == 0))
    print("Claude Code hooks:", yn(mentions_us(home / ".claude" / "settings.json")))
    print("Antigravity hooks:", yn(mentions_us(home / ".gemini" / "config" / "hooks.json")))
    print("quota source claude available:", yn(find_cli("claude")))
    print("quota source agy available:", yn(find_cli("agy")))
    print("quota source codex available:", yn((home / ".codex" / "sessions").is_dir()))
    enabled = subprocess.run(
        ["defaults", "read", "com.agentpets.app", "AgentPets.quotaProviders"],
        stdout=subprocess.PIPE, stderr=subprocess.DEVNULL,
    ).stdout.decode()
    print("quota sources enabled:", " ".join(re.findall(r"[a-z]+", enabled)) or "none")


def main() -> None:
    args = sys.argv[1:]
    if not args:
        sys.exit(0)

    if args[0] == "--doctor":
        doctor()
        return

    if args[0] == "--refresh-quota":
        refresh_quota(set(args[1:]))
        return

    if args[0] == "--claude-statusline":
        handle_claude_statusline()
        return

    if args[0] == "--quota" and len(args) >= 3:
        agent = args[1]
        five_h = args[2]
        weekly = args[3] if len(args) >= 4 else ""
        five_h_reset = args[4] if len(args) >= 5 else ""
        weekly_reset = args[5] if len(args) >= 6 else ""
        write_quota(agent, five_h, weekly, five_h_reset, weekly_reset)
        return

    if args[0] == "--hook" and len(args) >= 2:
        provider = args[1].lower()
        hint = args[2] if len(args) >= 3 else ""
        if provider == "claude":
            handle_claude_hook(hint)
        elif provider == "antigravity":
            handle_antigravity_hook(hint)
        return

    if len(args) >= 2:
        agent = args[0]
        state = args[1]
        task = args[2] if len(args) >= 3 else ""
        detail = args[3] if len(args) >= 4 else ""
        app_name = args[4] if len(args) >= 5 else ""
        session_id = args[5] if len(args) >= 6 else "default"
        write_status(agent, state, task, detail, app_name, session_id)


if __name__ == "__main__":
    main()
