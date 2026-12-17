"""Hover card (with usage bars) and detail drawer."""

import time
import tkinter as tk
from datetime import datetime

import winapi
from engine import AGENTS, STATE_COLORS, provider_available, quota_rows
from i18n import tr

BG, FG, DIM, FAINT = "#141824", "#F8FAFC", "#B6BAC6", "#7D8294"
FONT = "Segoe UI"


def age_text(seconds: float) -> str:
    minutes = int(seconds // 60)
    if minutes < 1:
        return tr("now")
    if minutes < 60:
        return tr("min_ago", n=minutes)
    if minutes < 1440:
        return tr("h_ago", n=minutes // 60)
    return tr("d_ago", n=minutes // 1440)


def reset_text(row: dict) -> str:
    at = row.get("resetsAt")
    if at is None:
        return row.get("resetText") or ""
    mins = int(at - time.time()) // 60
    if mins <= 0:
        return tr("q_reset")
    if mins < 60:
        return f"{mins}m"
    if mins < 1440:
        return f"{mins // 60}h {mins % 60}m"
    return f"{mins // 1440}d {mins % 1440 // 60}h"


def elapsed(seconds: float) -> str:
    seconds = max(0, int(seconds))
    if seconds < 60:
        return f"{seconds}s"
    if seconds < 3600:
        return f"{seconds // 60}m {seconds % 60}s"
    return f"{seconds // 3600}h {seconds % 3600 // 60}m"


class Popup:
    """A borderless, rounded, always-on-top window that is rebuilt from scratch on change."""

    def __init__(self, root, scale: float, width: int, border: str):
        self.scale = scale
        self.window = tk.Toplevel(root)
        self.window.withdraw()
        self.window.overrideredirect(True)
        self.window.attributes("-topmost", True)
        self.window.attributes("-alpha", 0.96)
        self.window.configure(bg=border)
        self.body = tk.Frame(self.window, bg=BG, padx=self.px(10), pady=self.px(8))
        self.body.pack(padx=1, pady=1)
        tk.Frame(self.body, bg=BG, width=self.px(width), height=0).pack()

    def px(self, value) -> int:
        return round(value * self.scale)

    def text(self, value, color=FG, size=9, bold=False, parent=None, **pack):
        label = tk.Label(parent or self.body, text=value, bg=BG, fg=color, justify="left", anchor="w",
                         font=(FONT, size, "bold" if bold else "normal"), wraplength=self.px(250), padx=0, pady=0)
        label.pack(**(pack or {"fill": "x"}))
        return label

    def button(self, parent, value, color, command):
        label = tk.Label(parent, text=value, bg=color, fg=FG, font=(FONT, 9, "bold"), padx=self.px(8),
                         pady=self.px(3), cursor="hand2")
        label.pack(side="left", padx=(0, self.px(6)))
        label.bind("<ButtonRelease-1>", lambda _: command())

    def quota(self, data: dict) -> None:
        rows = quota_rows(data)
        group = None
        for row in rows:
            if row.get("group") and row["group"] != group:
                group = row["group"]
                self.text(group, DIM, 8, True)
            percent = min(100, max(0, float(row.get("percent") or 0)))
            color = "#FF5C77" if percent >= 85 else "#FBBF24" if percent >= 60 else "#4ADE80"
            line = tk.Frame(self.body, bg=BG)
            line.pack(fill="x")
            label = str(row.get("label", "")).replace("周", tr("q_week")).replace("月", tr("q_month"))
            tk.Label(line, text=label, bg=BG, fg=DIM, font=(FONT, 8, "bold"), anchor="w", width=8).pack(side="left")
            tk.Label(line, text=reset_text(row), bg=BG, fg=FAINT, font=(FONT, 8), anchor="e", width=8).pack(side="right")
            tk.Label(line, text=f"{round(percent)}%", bg=BG, fg=color, font=(FONT, 8, "bold"), anchor="e",
                     width=5).pack(side="right")
            width, height = self.px(90), self.px(5)
            bar = tk.Canvas(line, width=width, height=height, bg="#3A3F4E", highlightthickness=0)
            bar.pack(side="left", fill="x", expand=True, padx=self.px(4))
            bar.create_rectangle(0, 0, max(2, width * percent / 100), height, fill=color, outline="")
        note = data.get("note") or ("" if rows else tr("q_expired"))
        if note:
            self.text(note, DIM, 8)
        if rows:
            self.text(tr("q_caption"), FAINT, 8)
            updated = data.get("updatedAt")
            if updated:
                date = datetime.fromtimestamp(updated)
                stamp = date.strftime("%H:%M" if date.date() == datetime.now().date() else "%m-%d %H:%M")
                age = tr("q_updated", time=stamp, ago=age_text(time.time() - updated))
                stale = time.time() - updated > 86400
                self.text(tr("q_stale", age=age) if stale else age, "#FBBF24" if stale else DIM, 8)

    def show(self, anchor: tuple, center_x: int) -> None:
        """anchor is the pet bar's (left, top, right, bottom): above it if it fits, else below."""
        self.window.update_idletasks()
        width, height = self.window.winfo_reqwidth(), self.window.winfo_reqheight()
        left, top, right, bottom = winapi.work_area()
        x = max(left + 8, min(center_x - width // 2, right - width - 8))
        if x + width < anchor[0] or x > anchor[2]:  # bar sits on another monitor
            x = center_x - width // 2
        y = anchor[1] - height - 4
        if y < top:
            y = anchor[3] + 4
        self.window.geometry(f"+{x}+{y}")
        self.window.deiconify()
        winapi.round_corners(self.window, width, height, self.px(14))

    def contains_pointer(self) -> bool:
        w = self.window
        x, y = w.winfo_pointerx() - w.winfo_rootx(), w.winfo_pointery() - w.winfo_rooty()
        return 0 <= x < w.winfo_width() and 0 <= y < w.winfo_height()

    def destroy(self) -> None:
        self.window.destroy()


def provider_of(agent: str):
    if agent.startswith("claude"):
        return "claude"
    if agent.startswith("agy"):
        return "agy"
    return "codex" if agent == "codex" else None


def can_enable(agent: str, providers: list) -> bool:
    provider = provider_of(agent)
    return bool(provider) and provider not in providers


def enable_label(agent: str) -> str:
    return tr("q_enable" if provider_available(provider_of(agent)) else "src_how")


def missing_quota_text(agent: str, providers: list) -> str:
    provider = provider_of(agent)
    if provider and not provider_available(provider):
        return tr("hv_need")
    if can_enable(agent, providers):
        return tr("hv_off")
    if agent == "muse":
        return tr("hv_muse")
    if provider in ("claude", "agy"):
        return tr("hv_cli")
    return tr("hv_codex" if agent == "codex" else "hv_none")


def header(popup: Popup, snap: dict, size: int, right: str, on_close=None) -> None:
    line = tk.Frame(popup.body, bg=BG)
    line.pack(fill="x")
    dot = tk.Canvas(line, width=popup.px(8), height=popup.px(8), bg=BG, highlightthickness=0)
    dot.pack(side="left", padx=(0, popup.px(5)))
    dot.create_oval(0, 0, popup.px(7), popup.px(7), fill=STATE_COLORS[snap["state"]], outline="")
    tk.Label(line, text=AGENTS[snap["id"]][1], bg=BG, fg=FG, font=(FONT, size, "bold")).pack(side="left")
    if on_close:
        close = tk.Label(line, text="✕", bg=BG, fg=DIM, font=(FONT, 9), cursor="hand2")
        close.pack(side="right", padx=(popup.px(8), 0))
        close.bind("<ButtonRelease-1>", lambda _: on_close())
    tk.Label(line, text=right, bg=BG, fg=DIM, font=(FONT, 8)).pack(side="right", padx=(popup.px(8), 0))


def hover_card(root, scale, snap: dict, providers: list) -> Popup:
    popup = Popup(root, scale, 240, "#3A3F4E")
    header(popup, snap, 9, tr(snap["state"]))
    popup.text(snap["task"], DIM)
    if snap["quota"] is not None:
        popup.quota(snap["quota"])
    else:
        popup.text(missing_quota_text(snap["id"], providers), FAINT, 8)
    return popup


def detail_drawer(root, scale, snap: dict, on_jump, on_ack, on_close, on_enable=None) -> Popup:
    state = snap["state"]
    urgent = state in ("approval", "stuck", "waiting_reply")
    popup = Popup(root, scale, 276, STATE_COLORS[state] if urgent else AGENTS[snap["id"]][4])
    header(popup, snap, 10, f"{tr(state)}  ·  {elapsed(time.time() - snap['since'])}", on_close)
    popup.text(snap["task"], FG, 10)
    if snap["detail"]:
        popup.text(snap["detail"], DIM)
    if snap["quota"] is not None:
        popup.quota(snap["quota"])
    elif on_enable:
        row = tk.Frame(popup.body, bg=BG)
        row.pack(fill="x", pady=(popup.px(4), 0))
        popup.button(row, enable_label(snap["id"]), "#2563EB", on_enable)
    if snap["hub"].get("claim"):
        popup.text("AI_Hub: " + snap["hub"]["claim"], AGENTS[snap["id"]][5], 8)
    elif snap["hub"].get("log"):
        popup.text("Log: " + snap["hub"]["log"], DIM, 8)
    buttons = tk.Frame(popup.body, bg=BG)
    buttons.pack(fill="x", pady=(popup.px(6), 0))
    popup.button(buttons, tr("open"), AGENTS[snap["id"]][4], on_jump)
    if urgent:
        popup.button(buttons, tr("got_it"), "#383D4C", on_ack)
    tk.Label(buttons, text=snap["source"], bg=BG, fg=FAINT, font=(FONT, 8)).pack(side="right")
    return popup
