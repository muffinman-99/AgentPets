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
import sys
import tempfile
import time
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
        suffix = f" · 共 {total_sessions} 个会话（{active_count} 活跃）"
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
            write_status(agent_id, "approval", message or "等待你的权限审批！", f"项目: {proj}" if proj else f"请切回 {display_label} 确认", app_name, session_id)
        elif notif_type == "idle_prompt":
            write_status(agent_id, "waiting_reply", "等待你的下一步回复", f"项目: {proj}" if proj else "", app_name, session_id)
        else:
            write_status(agent_id, "approval", message or f"{display_label} 正在等你确认", f"项目: {proj}" if proj else "", app_name, session_id)
    elif event == "PermissionRequest":
        write_status(agent_id, "approval", f"请求权限：{tool}" if tool else "等待权限审批！", message or f"项目: {proj}", app_name, session_id)
    elif event == "UserPromptSubmit":
        write_status(agent_id, "thinking", "收到指令，思考中...", f"项目: {proj}" if proj else "", app_name, session_id)
    elif event == "PreToolUse":
        write_status(agent_id, "working", f"执行工具：{tool}" if tool else "干活中...", f"项目: {proj}" if proj else "", app_name, session_id)
    elif event == "PostToolUse":
        write_status(agent_id, "working", f"处理 {tool} 结果..." if tool else "处理结果中...", f"项目: {proj}" if proj else "", app_name, session_id)
    elif event == "Stop":
        write_status(agent_id, "waiting_reply", "本轮已完成，等你回复～", f"项目: {proj}" if proj else "", app_name, session_id)
    else:
        write_status(agent_id, "working", f"事件：{event}", "", app_name, session_id)


def handle_antigravity_hook(event_hint: str) -> None:
    data = read_stdin_json()
    event = data.get("hookEventName") or event_hint
    tool_call = data.get("toolCall") or {}
    tool_name = tool_call.get("name") or ""
    last_input = (data.get("lastUserInput") or "").strip().splitlines()[0] if data.get("lastUserInput") else ""
    cwd = data.get("cwd") or ""
    proj = Path(cwd).name if cwd else ""
    session_id = data.get("conversationId") or f"ppid-{os.getppid()}"

    transcript = str(data.get("transcriptPath") or "")
    artifact_dir = str(data.get("artifactDirectoryPath") or "")
    is_cli = ("antigravity-cli" in transcript) or ("antigravity-cli" in artifact_dir)
    target_agent = "agy_cli" if is_cli else "agy_app"
    app_name = (detect_terminal_app() or "Terminal") if is_cli else "Antigravity"

    if event == "PreInvocation":
        write_status(target_agent, "thinking", "思考规划中...", f"目录: {proj}" if proj else f"{app_name} 运行中", app_name, session_id)
    elif event == "PreToolUse":
        if tool_name == "ask_question":
            write_status(target_agent, "approval", "向你发起了提问，等待回复！", f"目录: {proj}" if proj else "", app_name, session_id)
        else:
            write_status(target_agent, "working", f"执行工具：{tool_name}" if tool_name else "干活中...", f"目录: {proj}" if proj else "", app_name, session_id)
    elif event == "PostToolUse":
        write_status(target_agent, "working", f"处理 {tool_name} 结果..." if tool_name else "处理结果中...", f"目录: {proj}" if proj else "", app_name, session_id)
    elif event == "Stop":
        write_status(target_agent, "waiting_reply", "已回复，正在等你回应～", f"目录: {proj}" if proj else "", app_name, session_id)
    else:
        write_status(target_agent, "working", f"运行中 ({event})", "", app_name, session_id)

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


def format_reset_delta(resets_at) -> str:
    if resets_at is None:
        return ""
    try:
        ts = float(resets_at)
        # Handle milliseconds vs seconds
        if ts > 1e12:
            ts /= 1000.0
        delta = max(0, int(ts - time.time()))
        if delta < 60:
            return "<1m"
        mins = delta // 60
        if mins < 60:
            return f"{mins}m"
        hrs = mins // 60
        rem_m = mins % 60
        if hrs < 24:
            return f"{hrs}h {rem_m}m" if rem_m else f"{hrs}h"
        days = hrs // 24
        rem_h = hrs % 24
        return f"{days}d {rem_h}h" if rem_h else f"{days}d"
    except Exception:
        return str(resets_at)[:16]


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

    if five_pct is not None or seven_pct is not None:
        write_quota(
            "claude",
            "" if five_pct is None else str(five_pct),
            "" if seven_pct is None else str(seven_pct),
            five_reset,
            seven_reset,
        )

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


def main() -> None:
    args = sys.argv[1:]
    if not args:
        sys.exit(0)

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
