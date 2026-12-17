"""Port of StatusEngine.swift, ProcessMonitor.swift and AIHubReader.swift."""

import json
import os
import shutil
import subprocess
import sys
import time
import winreg
from datetime import datetime
from pathlib import Path

import winapi
from i18n import from_english, tr

HOME = Path.home()
LOCAL = Path(os.environ.get("LOCALAPPDATA") or HOME / "AppData" / "Local")
SHARE = HOME / ".local" / "share" / "agent-pets"
STATUS_DIR, QUOTA_DIR = SHARE / "status", SHARE / "quota"
CONFIG = LOCAL / "AgentPets" / "config.json"

# id: (short label, display name, sprite, is CLI, primary colour, accent colour)
AGENTS = {
    "claude_app": ("Claude", "Claude App", "claude", False, "#F0835A", "#FFD166"),
    "claude_cli": ("CC>_", "Claude CLI", "claude", True, "#F0835A", "#FFD166"),
    "codex": ("Codex", "Codex", "codex", True, "#4AD295", "#A0F0D0"),
    "agy_app": ("AGY", "Antigravity App", "agy", False, "#4285F4", "#34A853"),
    "agy_cli": ("AGY>_", "Antigravity CLI", "agy", True, "#4285F4", "#34A853"),
    "gemini": ("Gemini", "Gemini CLI", "gemini", True, "#7375FF", "#B8D8FF"),
    "muse": ("Muse", "Muse", "muse", False, "#0A84FF", "#5AC8FA"),
    "cursor": ("Cursor", "Cursor", "cursor", False, "#94A3B8", "#E2E8F0"),
    "windsurf": ("Surf", "Windsurf", "windsurf", False, "#06B6D4", "#67E8F9"),
    "opencode": ("OpenC", "OpenCode", "opencode", True, "#818CF8", "#C7D2FE"),
    "aider": ("Aider", "Aider", "aider", True, "#22C55E", "#86EFAC"),
}

STATE_COLORS = {"working": "#4ADE80", "thinking": "#60A5FA", "approval": "#FF5C77", "stuck": "#FBBF24",
                "waiting_reply": "#22D3EE", "idle": "#94A3B8", "offline": "#475569"}
ATTENTION = ("approval", "stuck")
REPLY_SECONDS, HOOK_TTL, APPROVAL_AFTER = 15 * 60, 1800, 10

TERMINALS = ("windowsterminal.exe", "cmd.exe", "powershell.exe", "pwsh.exe", "conhost.exe", "mintty.exe")
APP_EXES = {
    "claude": ("claude.exe",), "antigravity": ("antigravity.exe",), "codex": ("codex.exe",),
    "muse": ("muse.exe",), "cursor": ("cursor.exe",), "windsurf": ("windsurf.exe",),
    "windows terminal": ("windowsterminal.exe",), "visual studio code": ("code.exe",), "terminal": TERMINALS,
}
EDITORS = ("cursor.exe", "code.exe")
DEFAULT_EXES = {
    "claude_app": ("claude.exe",), "claude_cli": TERMINALS + EDITORS, "codex": ("codex.exe",) + TERMINALS,
    "agy_app": ("antigravity.exe",), "agy_cli": TERMINALS, "gemini": TERMINALS, "opencode": TERMINALS,
    "aider": TERMINALS, "muse": ("muse.exe",), "cursor": ("cursor.exe",), "windsurf": ("windsurf.exe",),
}
TRANSCRIPT_DIRS = {"agy_app": "antigravity", "agy_cli": "antigravity-cli"}
PROVIDERS = ("claude", "agy", "codex")

DEFAULTS = {"size": "medium", "background": "transparent", "on_top": True, "muted": False, "stuck_minutes": 3,
            "running_only": False, "ai_hub": False, "quota_providers": [], "language": "", "onboarded": False,
            "anchor": None, "pets": None}


def read_json(path: Path):
    try:
        with open(path, "r", encoding="utf-8") as f:
            data = json.load(f)
        return data if isinstance(data, dict) else None
    except (OSError, ValueError):
        return None


def write_json(path: Path, data: dict) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_suffix(".tmp")
    tmp.write_text(json.dumps(data, indent=2, ensure_ascii=False), encoding="utf-8")
    for _ in range(20):
        try:
            return os.replace(tmp, path)
        except PermissionError:
            time.sleep(0.02)


def detect_installed() -> set:
    programs = LOCAL / "Programs"
    exists = lambda *paths: any(Path(p).exists() for p in paths)
    packaged = list((LOCAL / "Packages").glob("Claude_*"))
    checks = {
        "claude_app": packaged or exists(LOCAL / "AnthropicClaude"),
        "claude_cli": exists(HOME / ".claude") or shutil.which("claude"),
        "codex": exists(HOME / ".codex") or shutil.which("codex"),
        "agy_app": exists(programs / "antigravity"),
        "agy_cli": exists(HOME / ".gemini" / "antigravity-cli") or shutil.which("agy"),
        "gemini": shutil.which("gemini"),
        "muse": exists(programs / "muse", LOCAL / "Muse"),
        "cursor": exists(programs / "cursor"),
        "windsurf": exists(programs / "Windsurf"),
        "opencode": exists(HOME / ".opencode") or shutil.which("opencode"),
        "aider": shutil.which("aider"),
    }
    return {a for a, found in checks.items() if found} or {"claude_cli", "codex", "agy_app", "cursor"}


def refresh_path() -> None:
    """Our PATH is a copy from start-up; add whatever installers have written to the registry since."""
    known = os.environ.get("PATH", "").split(os.pathsep)
    for root, key in ((winreg.HKEY_CURRENT_USER, "Environment"),
                      (winreg.HKEY_LOCAL_MACHINE, r"SYSTEM\CurrentControlSet\Control\Session Manager\Environment")):
        try:
            with winreg.OpenKey(root, key) as handle:
                value = winreg.QueryValueEx(handle, "Path")[0]
        except OSError:
            continue
        for part in os.path.expandvars(value).split(os.pathsep):
            if part and part not in known:
                known.append(part)
    os.environ["PATH"] = os.pathsep.join(known)


def provider_available(provider: str) -> bool:
    if provider == "codex":
        return (HOME / ".codex" / "sessions").is_dir()
    return bool(shutil.which(provider) or (HOME / ".local" / "bin" / f"{provider}.exe").exists())


class ProcessMonitor:
    def __init__(self):
        self.cpu = {}
        self.at = time.time()

    def classify(self, pid: int, name: str):
        if name in ("node.exe", "python.exe", "pythonw.exe", "bun.exe"):
            line = winapi.command_line(pid).lower().replace("\\", "/")
            if "agentpets" in line or "agent-pets" in line:
                return None
            for needle, agent in (("claude-code", "claude_cli"), ("@openai/codex", "codex"),
                                  ("gemini-cli", "gemini"), ("antigravity-cli", "agy_cli"),
                                  ("opencode", "opencode"), ("aider", "aider")):
                if needle in line:
                    return agent
            return None
        if name == "claude.exe":
            path = winapi.exe_path(pid).lower()
            return "claude_app" if "\\windowsapps\\" in path or "\\anthropicclaude\\" in path else "claude_cli"
        return {"codex.exe": "codex", "antigravity.exe": "agy_app", "agy.exe": "agy_cli", "gemini.exe": "gemini",
                "muse.exe": "muse", "cursor.exe": "cursor", "windsurf.exe": "windsurf",
                "opencode.exe": "opencode", "aider.exe": "aider"}.get(name)

    def sample(self) -> dict:
        now = time.time()
        elapsed = max(0.5, now - self.at)
        table = winapi.processes()
        parents = {pid: parent for pid, parent, _ in table}

        def ours(pid):  # our own quota queries spawn claude/agy; they are not agent activity
            for _ in range(8):
                pid = parents.get(pid)
                if pid == os.getpid():
                    return True
                if not pid:
                    return False
            return False

        result, cpu = {}, {}
        for pid, _, name in table:
            if pid == os.getpid() or ours(pid):
                continue
            agent = self.classify(pid, name)
            if not agent:
                continue
            info = result.setdefault(agent, {"busy": False, "count": 0})
            info["count"] += 1
            seconds = winapi.cpu_seconds(pid)
            if seconds is not None:
                cpu[pid] = seconds
                if pid in self.cpu and (seconds - self.cpu[pid]) / elapsed > 0.06:
                    info["busy"] = True
        self.cpu, self.at = cpu, now
        return result


def read_hub() -> dict:
    hub = HOME / "AI_Hub"
    out = {}
    if not hub.is_dir():
        return out
    for path in (hub / "tasks" / "claimed").glob("*__*.md"):
        key, slug = path.stem.split("__", 1)
        try:
            modified = path.stat().st_mtime
            lines = path.read_text(encoding="utf-8").splitlines()
        except (OSError, UnicodeError):
            continue
        title = next((line[2:].strip() for line in lines if line.startswith("# ")), slug)
        out.setdefault(key.lower(), {}).update(claim=title, expired=time.time() - modified > 7200)
    today = datetime.now().strftime("%Y-%m-%d")
    for key in ("claude", "codex", "gemini", "muse", "cursor", "windsurf", "opencode", "aider"):
        try:
            lines = [l.strip() for l in (hub / "log" / f"{key}-{today}.md").read_text(encoding="utf-8").splitlines()]
        except (OSError, UnicodeError):
            continue
        lines = [l for l in lines if l]
        if lines:
            out.setdefault(key, {})["log"] = lines[-1]
    return out


def hub_key(agent: str) -> str:
    return {"claude_app": "claude", "claude_cli": "claude", "agy_app": "gemini",
            "agy_cli": "gemini"}.get(agent, agent)


def quota_rows(quota: dict) -> list:
    if "windows" in quota:
        return [w for w in quota["windows"] or [] if (w.get("resetsAt") or float("inf")) > time.time()]
    return [{"label": label, "percent": quota[p], "resetText": quota.get(r, "")}
            for label, p, r in (("5h", "fiveHourPercent", "fiveHourReset"), ("周", "weeklyPercent", "weeklyReset"))
            if quota.get(p) is not None]


def read_quota(agent: str):
    names = [agent]
    if agent.startswith("claude"):
        names.append("claude")
    elif agent.startswith("agy"):
        names += ["agy", "antigravity"]
    for name in names:
        data = read_json(QUOTA_DIR / f"{name}.json")
        if data is not None:
            try:
                if quota_rows(data) or data.get("note") is not None:
                    return data
            except (TypeError, AttributeError):
                pass
    return None


def pending_tool(agent: str, now: float):
    """Antigravity has no usable pre-tool hook on Windows: (tool, started) from its own transcript."""
    brain = HOME / ".gemini" / TRANSCRIPT_DIRS[agent] / "brain"
    try:
        newest = max(brain.glob("*/.system_generated/logs/transcript.jsonl"), key=lambda p: p.stat().st_mtime)
        with open(newest, "rb") as f:
            f.seek(max(0, newest.stat().st_size - 65536))
            last = json.loads(f.read().splitlines()[-1].decode("utf-8"))
        if last.get("type") != "PLANNER_RESPONSE" or not last.get("tool_calls"):
            return None
        started = datetime.fromisoformat(last["created_at"].replace("Z", "+00:00")).timestamp()
        return (str(last["tool_calls"][-1].get("name")), started) if now - started < HOOK_TTL else None
    except (OSError, ValueError, KeyError, IndexError, AttributeError):
        return None


class Engine:
    def __init__(self, reporter: Path):
        self.reporter = reporter
        self.monitor = ProcessMonitor()
        self.config = self.load_config()
        self.demo = False
        self.snapshots = []
        self.previous, self.since, self.last_alert = {}, {}, {}
        self.ack_until, self.seen_up_to, self.glances = {}, {}, {}
        self.on_alert = lambda snap, strong: None
        self.quota_process = None
        self.quota_requested = set()
        self.quota_at = 0.0
        STATUS_DIR.mkdir(parents=True, exist_ok=True)
        QUOTA_DIR.mkdir(parents=True, exist_ok=True)

    # --- settings ---

    def load_config(self) -> dict:
        saved = read_json(CONFIG) or {}
        config = {**DEFAULTS, **saved}
        if not config["pets"]:
            enabled = set(saved.get("agents") or detect_installed())  # "agents": first Windows build
            config["pets"] = {a: {"enabled": a in enabled, "accessory": "none", "tint": "original"} for a in AGENTS}
        config.pop("agents", None)
        return config

    def save(self) -> None:
        write_json(CONFIG, self.config)

    def set(self, key: str, value) -> None:
        self.config[key] = value
        self.save()

    def pet(self, agent: str) -> dict:
        return self.config["pets"].get(agent) or {"enabled": False, "accessory": "none", "tint": "original"}

    def set_pet(self, agent: str, **changes) -> None:
        self.config["pets"][agent] = {**self.pet(agent), **changes}
        self.save()

    def redetect(self) -> None:
        found = detect_installed()
        for agent in AGENTS:
            self.config["pets"][agent] = {**self.pet(agent), "enabled": agent in found}
        self.save()

    def reset_looks(self) -> None:
        for agent in AGENTS:
            self.config["pets"][agent] = {**self.pet(agent), "accessory": "none", "tint": "original"}
        self.save()

    def enabled(self) -> list:
        chosen = [s for s in self.snapshots if self.pet(s["id"])["enabled"]]
        return chosen or self.snapshots[:4]

    def visible(self) -> list:
        base = self.enabled()
        if not self.config["running_only"] or self.demo:
            return base
        return [s for s in base if s["state"] != "offline"] or base

    # --- refresh ---

    def refresh(self) -> None:
        now = time.time()
        self.poll_quota()
        if self.demo:
            cycle = ["idle", "working", "thinking", "waiting_reply", "stuck", "approval",
                     "working", "thinking", "waiting_reply", "idle", "offline"]
            self.snapshots = [self.demo_snapshot(i, a, cycle[i % len(cycle)], now) for i, a in enumerate(AGENTS)]
            return
        processes = self.monitor.sample()
        hub = read_hub() if self.config["ai_hub"] else {}
        self.snapshots = [self.resolve(a, processes.get(a), hub.get(hub_key(a), {}), now) for a in AGENTS]

    def demo_snapshot(self, index, agent, state, now):
        return {"id": agent, "state": state, "task": tr("demo_task", state=tr(state)), "detail": tr("demo_detail"),
                "since": now - (index + 1) * 19, "source": tr("src_demo"), "app": "", "hub": {},
                "quota": {"updatedAt": now, "fiveHourPercent": (index * 17 + 28) % 95, "fiveHourReset": "2h 15m",
                          "weeklyPercent": (index * 13 + 42) % 92, "weeklyReset": "3d"}}

    def resolve(self, agent, process, hub, now) -> dict:
        running = process is not None
        rest = "idle" if running else "offline"
        name = AGENTS[agent][1]
        state, task, detail, source, app = "offline", tr("not_running"), tr("no_process"), tr("src_scan"), ""
        acked = self.ack_until.get(agent, 0) > now
        hook = read_json(STATUS_DIR / f"{agent}.json")
        try:
            updated = float(hook["updatedAt"])
            reported = str(hook["state"]).lower()
        except (TypeError, KeyError, ValueError):
            hook = None
        hooked = False
        if hook and now - updated < HOOK_TTL:
            age = now - updated
            app = str(hook.get("appName") or "")
            said = str(hook.get("task") or "")
            more = str(hook.get("detail") or "")
            hooked = True
            source = tr("src_hook")
            if reported == "approval" and not acked:
                state, task = "approval", said or tr("wait_approval")
                detail = more or tr("wait_approval_detail")
            elif reported == "stuck" and not acked:
                state, task, detail = "stuck", said or tr("maybe_stuck"), more or tr("stuck_detail")
            elif reported == "waiting_reply":
                if self.has_seen(agent, app, updated):
                    state = rest
                    task = tr("standing_by" if running else "asleep")
                    detail = tr("seen_detail")
                elif not acked and age < REPLY_SECONDS:
                    state, task, detail = "waiting_reply", said or tr("reply_task"), more or tr("reply_detail")
                else:
                    state = rest
                    task = tr("standing_by" if running else "asleep")
                    detail = tr("reply_old")
            elif reported in ("working", "thinking"):
                stuck_after = self.config["stuck_minutes"] * 60
                if age >= stuck_after and not running:
                    state = "offline"
                elif age >= stuck_after and not acked:
                    state = "stuck"
                    task = tr("stalled", n=int(age // 60), what=said or tr("stalled_working"))
                    detail = tr("stalled_detail", n=self.config["stuck_minutes"])
                else:
                    state = reported
                    task = said or tr("running_tool" if reported == "working" else "planning")
                    detail = more or tr("updated_ago", n=int(max(0, age)))
            elif reported == "idle":
                state = rest
                task = said or tr("standing_by" if running else "asleep")
                detail = more or tr("idle_running" if running else "idle_report")

        if state == "offline" or not hooked:
            if running and process["busy"]:
                state, task, source = "working", hub.get("claim") or tr("busy"), tr("src_busy")
                detail = tr("busy_detail", name=name, n=process["count"])
            elif running:
                state, task, source = "idle", tr("open_task"), tr("src_scan")
                detail = tr("open_detail", name=name)

        if agent in TRANSCRIPT_DIRS:
            pending = pending_tool(agent, now)
            if pending and not acked and (running or agent == "agy_app"):
                tool, started = pending
                if tool == "ask_question" or now - started >= APPROVAL_AFTER:
                    state, task = "approval", tr("pending_wait", tool=tool)
                    detail = tr("wait_approval_detail")
                else:
                    state, task = "working", tr("pending_run", tool=tool)

        if hub.get("expired") and not acked and state != "approval" and agent in ("claude_cli", "agy_app", "codex", "muse"):
            state, task, source = "stuck", tr("hub_task"), tr("src_hub")
            detail = tr("hub_detail", claim=hub.get("claim", ""))

        previous = self.previous.get(agent, "offline")
        if previous != state or agent not in self.since:
            self.since[agent] = now
        snap = {"id": agent, "state": state, "task": task, "detail": detail, "since": self.since[agent],
                "source": source, "app": app, "hub": hub, "quota": read_quota(agent)}

        if self.pet(agent)["enabled"] and not acked:
            if state in ATTENTION:
                last = self.last_alert.get(agent, 0)
                repeat = state == "approval" and now - last > 60
                if (previous not in ATTENTION and now - last > 60) or repeat:
                    self.last_alert[agent] = now
                    self.on_alert(snap, True)
            elif state == "waiting_reply" and previous in ("working", "thinking"):
                self.on_alert(snap, False)
        self.previous[agent] = state
        return snap

    def has_seen(self, agent: str, app: str, reported_at: float) -> bool:
        """Read receipt: the agent's app stays in front, with the user active, for two polls.
        It cannot tell which tab or conversation is on screen."""
        if self.seen_up_to.get(agent, 0) >= reported_at:
            return True
        exes = APP_EXES.get(app.lower(), ())
        if winapi.frontmost_exe() not in exes or winapi.user_idle_seconds() >= 60:
            self.glances[agent] = 0
            return False
        self.glances[agent] = self.glances.get(agent, 0) + 1
        if self.glances[agent] < 2:
            return False
        self.glances[agent] = 0
        self.seen_up_to[agent] = reported_at
        return True

    # --- actions ---

    def acknowledge(self, agent: str) -> None:
        self.ack_until[agent] = time.time() + 180
        path = STATUS_DIR / f"{agent}.json"
        payload = read_json(path)
        if payload:
            sessions = payload.get("sessions")
            for entry in [payload] + list(sessions.values() if isinstance(sessions, dict) else []):
                if isinstance(entry, dict) and entry.get("state") in ("approval", "stuck", "waiting_reply"):
                    entry.update(state="idle", task=tr("ack_task"), updatedAt=time.time())
            write_json(path, payload)
        self.refresh()

    def test_alert(self) -> None:
        enabled = self.enabled()
        target = enabled[0]["id"] if enabled else "agy_app"
        app = {"claude_app": "Claude", "agy_app": "Antigravity"}.get(target, "Terminal")
        write_json(STATUS_DIR / f"{target}.json", {
            "agent": target, "state": "approval", "task": tr("test_task"), "detail": tr("test_detail"),
            "appName": app, "updatedAt": time.time()})
        self.ack_until.pop(target, None)
        self.last_alert.pop(target, None)
        self.previous.pop(target, None)
        self.refresh()

    def jump(self, agent: str) -> bool:
        snap = next((s for s in self.snapshots if s["id"] == agent), None)
        preferred = APP_EXES.get((snap or {}).get("app", "").lower(), ())
        return winapi.activate_window(tuple(preferred) + DEFAULT_EXES[agent])

    # --- quota ---

    def set_provider(self, provider: str, enabled: bool) -> None:
        providers = set(self.config["quota_providers"])
        providers.add(provider) if enabled else providers.discard(provider)
        if not enabled:
            (QUOTA_DIR / f"{provider}.json").unlink(missing_ok=True)
        self.set("quota_providers", sorted(providers))
        self.refresh_quota()

    def refresh_quota(self, minimum_age: float = 0) -> None:
        providers = set(self.config["quota_providers"])
        if not providers or self.quota_process or time.time() - self.quota_at < minimum_age:
            return
        self.quota_at, self.quota_requested = time.time(), providers
        python = Path(sys.executable).with_name("python.exe")
        try:
            self.quota_process = subprocess.Popen(
                [str(python), str(self.reporter), "--refresh-quota", *sorted(providers)],
                stdin=subprocess.DEVNULL, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                creationflags=subprocess.CREATE_NO_WINDOW)
        except OSError:
            self.quota_process = None

    def poll_quota(self) -> None:
        if not self.quota_process or self.quota_process.poll() is None:
            return
        self.quota_process = None
        enabled = set(self.config["quota_providers"])
        for provider in self.quota_requested - enabled:  # switched off while the query was running
            (QUOTA_DIR / f"{provider}.json").unlink(missing_ok=True)
        if enabled - self.quota_requested:
            self.refresh_quota()
