"""Pet workshop and setup guide (PetStudioView.swift, OnboardingView.swift)."""

import shutil
import tkinter as tk
from pathlib import Path
from tkinter import ttk

import looks
from engine import AGENTS, PROVIDERS, QUOTA_DIR, provider_available, quota_rows, read_json, refresh_path
from i18n import tr

FONT = "Segoe UI"
SIZES = ("small", "medium", "large")


def _combo(parent, values: list, keys: list, current: str, width: int, on_pick):
    box = ttk.Combobox(parent, values=values, state="readonly", width=width)
    box.current(keys.index(current) if current in keys else 0)
    box.bind("<<ComboboxSelected>>", lambda _: on_pick(keys[box.current()]))
    return box


class Studio:
    def __init__(self, app):
        self.app, engine = app, app.engine
        self.window = win = tk.Toplevel(app.root)
        win.title(tr("studio_title"))
        win.resizable(False, False)
        win.attributes("-topmost", True)
        body = ttk.Frame(win, padding=14)
        body.pack()

        head = ttk.Frame(body)
        head.pack(fill="x")
        ttk.Label(head, text="✦ " + tr("studio_title"), font=(FONT, 12, "bold")).pack(side="left")
        _combo(head, [tr(s) for s in SIZES], list(SIZES), engine.config["size"], 10,
               lambda k: engine.set("size", k)).pack(side="right")
        ttk.Label(body, text=tr("studio_sub"), foreground="#666").pack(anchor="w", pady=(2, 8))

        self.previews = {}
        rows = ttk.Frame(body)
        rows.pack(fill="x")
        for row, agent in enumerate(AGENTS):
            short, name, _, is_cli, _, _ = AGENTS[agent]
            pet = engine.pet(agent)
            enabled = tk.BooleanVar(value=pet["enabled"])
            ttk.Checkbutton(rows, variable=enabled,
                            command=lambda a=agent, v=enabled: engine.set_pet(a, enabled=v.get())
                            ).grid(row=row, column=0, padx=(0, 6))
            size = app.px(36)
            canvas = tk.Canvas(rows, width=size, height=size, bg="#C9CBD1", highlightthickness=0)
            canvas.grid(row=row, column=1, pady=1)
            self.previews[agent] = (canvas, enabled)
            ttk.Label(rows, text=f"{name}\n{'CLI' if is_cli else 'Desktop App'} · {short}", font=(FONT, 9)
                      ).grid(row=row, column=2, sticky="w", padx=8)
            _combo(rows, [tr("acc_" + a) for a in looks.ACCESSORIES], list(looks.ACCESSORIES), pet["accessory"], 18,
                   lambda k, a=agent: engine.set_pet(a, accessory=k)).grid(row=row, column=3, padx=3)
            _combo(rows, [tr("tint_" + t) for t in looks.TINTS], list(looks.TINTS), pet["tint"], 14,
                   lambda k, a=agent: engine.set_pet(a, tint=k)).grid(row=row, column=4, padx=3)

        foot = ttk.Frame(body)
        foot.pack(fill="x", pady=(10, 0))
        ttk.Button(foot, text=tr("detect"), command=lambda: self.rebuild(engine.redetect)).pack(side="left")
        ttk.Button(foot, text=tr("reset_looks"), command=lambda: self.rebuild(engine.reset_looks)
                   ).pack(side="left", padx=6)
        ttk.Label(foot, text="v1.0 · MIT Open Source", foreground="#888").pack(side="right")

    def rebuild(self, action):
        action()
        self.window.destroy()
        self.app.studio = Studio(self.app)

    def animate(self, frame: int):
        if not self.window.winfo_exists():
            return
        px = self.app.px(2)
        for agent, (canvas, enabled) in self.previews.items():
            pet = self.app.engine.pet(agent)
            state = "working" if enabled.get() else "offline"
            canvas.delete("all")
            looks.draw_grid(canvas, looks.grid(agent, state, frame, pet["accessory"]),
                            looks.palette(agent, pet["tint"], state), px, px, px)


class Onboarding:
    """Three steps, one button per choice; commands stay behind "Details"."""

    def __init__(self, app):
        self.app, engine = app, app.engine
        self.window = win = tk.Toplevel(app.root)
        win.title(tr("ob_title"))
        win.resizable(False, False)
        win.attributes("-topmost", True)
        body = ttk.Frame(win, padding=18)
        body.pack()
        self.wrap = app.px(400)
        self.open_details = set()
        self.seen = None
        self.copied = None  # which copy control was used; the next-step note stays through redraws

        guide = Path(__file__).resolve().parent / "SETUP_FOR_AGENTS.md"
        help_box = ttk.Frame(body)
        help_box.pack(fill="x")
        link = ttk.Label(help_box, text=tr("ob_help_link"), foreground="#2563EB", cursor="hand2",
                         font=(FONT, 9, "underline"), wraplength=self.wrap)
        link.pack(anchor="w")
        link.bind("<ButtonRelease-1>", lambda _: self.copy("all", tr("ob_prompt", guide=guide), help_box))

        self.heading(body, tr("step_pets"))
        self.button(body, tr("ob_choose"), app.open_studio).pack(anchor="w")
        self.heading(body, tr("step_usage"))
        self.sources = ttk.Frame(body)
        self.sources.pack(fill="x")
        self.heading(body, tr("step_done"))
        ttk.Label(body, text=tr("ob_hint"), foreground="#666", wraplength=self.wrap).pack(anchor="w")
        self.button(body, tr("done"), win.destroy, primary=True).pack(anchor="e", pady=(8, 0))
        self.watch()

    def heading(self, parent, text):
        ttk.Label(parent, text=text, font=(FONT, 11, "bold"), wraplength=self.wrap).pack(anchor="w", pady=(10, 6))

    def button(self, parent, text, command, primary=False):
        return tk.Button(parent, text=text, command=command, font=(FONT, 10, "bold" if primary else "normal"),
                         bg="#2563EB" if primary else "#E5E7EB", fg="white" if primary else "#111827",
                         activebackground="#1D4ED8" if primary else "#D1D5DB",
                         activeforeground="white" if primary else "#111827", relief="flat", padx=14, pady=3,
                         cursor="hand2")

    def copy(self, key, content, parent):
        self.window.clipboard_clear()
        self.window.clipboard_append(content)
        previous, self.copied = self.copied, (key, parent)
        if previous and previous[1].winfo_exists():
            for child in previous[1].winfo_children():
                if getattr(child, "is_note", False):
                    child.destroy()
        self.next_step(parent)

    def next_step(self, parent):
        """Copying does nothing visible by itself, so say what to do with it."""
        note = ttk.Label(parent, text="✓ " + tr("copy_next"), foreground="#15803D", wraplength=self.wrap - 30)
        note.is_note = True
        note.pack(anchor="w", pady=(4, 0))

    def state(self):
        """Everything the source cards show; they are rebuilt only when this changes."""
        refresh_path()
        out = []
        for provider in PROVIDERS:
            data = read_json(QUOTA_DIR / f"{provider}.json") or {}
            used = tuple((str(r.get("label", "")), round(float(r.get("percent") or 0))) for r in quota_rows(data)
                         if not r.get("group"))
            out.append((provider, provider in self.app.engine.config["quota_providers"],
                        provider_available(provider), used))
        return out

    def watch(self):
        if not self.window.winfo_exists():
            return
        self.app.engine.poll_quota()
        state = self.state()
        if state != self.seen:
            self.seen = state
            self.draw_sources()
        self.window.after(2000, self.watch)

    def draw_sources(self):
        for child in self.sources.winfo_children():
            child.destroy()
        for provider, enabled, available, used in self.seen:
            card = ttk.Frame(self.sources, padding=8, relief="solid", borderwidth=1)
            card.pack(fill="x", pady=3)
            name = "Codex" if provider == "codex" else tr("p_" + provider)
            top = ttk.Frame(card)
            top.pack(fill="x")
            ttk.Label(top, text=name, font=(FONT, 10, "bold")).pack(side="left")
            if enabled:
                ttk.Label(top, text="✓ " + tr("src_on"), foreground="#15803D").pack(side="left", padx=8)
                self.button(top, tr("src_turn_off"), lambda p=provider: self.switch(p, False)).pack(side="right")
                text = "   ".join(f"{label.replace('周', tr('q_week'))} {tr('src_used', n=n)}" for label, n in used)
                waiting = tr("src_codex_wait") if provider == "codex" else tr("src_reading")
                ttk.Label(card, text=text or waiting, wraplength=self.wrap - 30).pack(anchor="w", pady=(4, 0))
            elif available:
                self.button(top, tr("src_turn_on"), lambda p=provider: self.switch(p, True), primary=True
                            ).pack(side="right")
                key = "src_line_codex" if provider == "codex" else "src_line"
                ttk.Label(card, text=tr(key), wraplength=self.wrap - 30).pack(anchor="w", pady=(4, 0))
            else:
                missing = tr("src_codex_wait") if provider == "codex" and shutil.which("codex") else tr("src_need")
                ttk.Label(card, text=missing, foreground="#B45309", wraplength=self.wrap - 30
                          ).pack(anchor="w", pady=4)
                if missing == tr("src_need"):
                    tool = {"claude": "Claude Code", "agy": "Antigravity (agy)", "codex": "Codex"}[provider]
                    content = tr("src_prompt", tool=tool)
                    self.button(card, tr("src_install"),
                                lambda p=provider, c=content, box=card: self.copy(p, c, box), primary=True
                                ).pack(anchor="w")
                    ttk.Label(card, text=tr("src_install_note"), foreground="#666", wraplength=self.wrap - 30
                              ).pack(anchor="w", pady=(3, 0))
                    if self.copied and self.copied[0] == provider:
                        self.copied = (provider, card)
                        self.next_step(card)
            open_ = provider in self.open_details
            link = ttk.Label(card, text=("▾ " if open_ else "▸ ") + tr("details"), foreground="#2563EB",
                             cursor="hand2")
            link.pack(anchor="w", pady=(4, 0))
            link.bind("<ButtonRelease-1>", lambda _, p=provider: self.toggle_details(p))
            if open_:
                ttk.Label(card, text=tr(f"p_{provider}_x"), foreground="#666", wraplength=self.wrap - 30
                          ).pack(anchor="w")

    def toggle_details(self, provider):
        self.open_details ^= {provider}
        self.draw_sources()

    def switch(self, provider, on):
        self.app.engine.set_provider(provider, on)
        self.seen = self.state()
        self.draw_sources()
