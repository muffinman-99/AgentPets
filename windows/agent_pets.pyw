#!/usr/bin/env python3
"""AgentPets for Windows: the pet bar, tray icon, menu and alerts (AgentPetsApp.swift, DeskView.swift)."""

import ctypes
import math
import os
import sys
import time
import tkinter as tk
import winsound
from pathlib import Path

import dialogs
import i18n
import looks
import popups
import win_common as common
import winapi
from engine import AGENTS, ATTENTION, STATE_COLORS, Engine
from i18n import tr

HERE = Path(__file__).resolve().parent
KEY = "#010203"  # pixels of this colour are invisible and click-through
SIZES = {"small": 3, "medium": 4, "large": 5}
FRAME_MS, POLL_SECONDS = 240, 2.0
SOUNDS = {"approval": "Windows Notify System Generic.wav", "stuck": "Windows Background.wav",
          "waiting_reply": "Windows Navigation Start.wav"}
DOTS = {"approval": "🔴", "stuck": "🟡", "waiting_reply": "💬", "working": "🟢", "thinking": "🔵",
        "idle": "⚪", "offline": "⚫"}
TRAY_ART = [
    "................", "................", ".......MM.......", "......MMMM......",
    "..M...MMMM...M..", "..MM.MMMMMM.MM..", "...MMMMMMMMMM...", "..MMMEEMMEEMMM..",
    "MMMMMEEMMEEMMMMM", ".MMMMMMMMMMMMMM.", "..MMMMMMMMMMMM..", "...MMMMMMMMMM...",
    "....MMMMMMMM....", "...MM......MM...", "..MM........MM..", "................",
]


def play(state: str) -> None:
    path = Path(os.environ.get("WINDIR", r"C:\Windows")) / "Media" / SOUNDS[state]
    if path.exists():
        winsound.PlaySound(str(path), winsound.SND_FILENAME | winsound.SND_ASYNC)
    else:
        winsound.MessageBeep()


def capsule(x0, y0, x1, y1):
    r = (y1 - y0) / 2
    return [x0 + r, y0, x0 + r, y0, x1 - r, y0, x1 - r, y0, x1, y0, x1, y0 + r, x1, y1, x1 - r, y1,
            x1 - r, y1, x0 + r, y1, x0 + r, y1, x0, y1, x0, y0 + r, x0, y0]


class PetApp:
    def __init__(self):
        self.root = tk.Tk()
        self.root.title("AgentPets")
        self.scale = max(1.0, self.root.winfo_fpixels("1i") / 96.0)
        self.engine = Engine(HERE / "agent-pets-report.py")
        self.engine.on_alert = self.alert
        self.engine.demo = "--demo" in sys.argv
        self.frame = 0
        self.size = (0, 0)
        self.anchor = None  # bottom-right corner, so the bar grows leftwards
        self.drag = None
        self.hovered = None
        self.card = self.card_key = None
        self.drawer = self.drawer_key = None
        self.selected, self.close_at = None, 0.0
        self.studio = self.onboarding = None
        self.shown = True
        self.polled = 0.0
        self.quota_at = time.time()
        self.icon_key = None
        self.layout_key = None

        # The frosted and dark backgrounds are a translucent plate behind the colour-keyed bar
        self.plate = tk.Toplevel(self.root)
        self.plate.withdraw()
        self.plate.overrideredirect(True)
        self.plate.configure(bg="#141824")

        self.root.overrideredirect(True)
        self.root.attributes("-transparentcolor", KEY)
        self.root.configure(bg=KEY)
        self.canvas = tk.Canvas(self.root, bg=KEY, highlightthickness=0, bd=0)
        self.canvas.pack(fill="both", expand=True)
        self.canvas.bind("<ButtonPress-1>", self.on_press)
        self.canvas.bind("<B1-Motion>", self.on_drag)
        self.canvas.bind("<ButtonRelease-1>", self.on_release)
        self.canvas.bind("<Double-Button-1>", self.on_double)
        self.canvas.bind("<Button-3>", lambda e: self.show_menu(e.x_root, e.y_root))

        self.tray = winapi.Tray()
        self.engine.refresh()
        self.apply_level()
        self.engine.refresh_quota(1)
        if not self.engine.config["onboarded"]:
            self.engine.set("onboarded", True)
            self.root.after(500, self.open_setup)
        self.tick()
        self.watch_pointer()

    def px(self, value) -> int:
        return round(value * self.scale)

    # --- loops ---

    def tick(self):
        now = time.time()
        if now - self.polled >= POLL_SECONDS:
            self.polled = now
            self.engine.refresh()
            self.update_tray()
            if self.engine.config["on_top"] and self.shown:
                self.root.attributes("-topmost", True)
            if now - self.quota_at >= 300:
                self.quota_at = now
                self.engine.refresh_quota(240)
        self.draw()
        if self.studio:
            self.studio.animate(self.frame)
        self.update_popups()
        self.frame = (self.frame + 1) % 240
        self.root.after(FRAME_MS, self.tick)

    def watch_pointer(self):
        """Polled, because the transparent gaps would fire Leave events and make the card flicker."""
        hit = None if self.drag else self.slot_under_pointer()
        if hit != self.hovered:
            self.hovered = hit
            if hit:
                self.engine.refresh_quota(120)
            self.draw()
            self.update_popups()
        while not self.tray.events.empty():
            self.tray.events.get()
            x, y = self.root.winfo_pointerx(), self.root.winfo_pointery()
            self.root.after(0, lambda x=x, y=y: self.show_menu(x, y))
        self.root.after(100, self.watch_pointer)

    def slot_under_pointer(self):
        if not self.shown:
            return None
        x = self.root.winfo_pointerx() - self.root.winfo_rootx()
        y = self.root.winfo_pointery() - self.root.winfo_rooty()
        return self.agent_at(x) if 0 <= x < self.size[0] and 0 <= y < self.size[1] else None

    def agent_at(self, x: int):
        visible = self.engine.visible()
        index = x * len(visible) // max(1, self.size[0])
        return visible[index]["id"] if 0 <= index < len(visible) else None

    # --- drawing ---

    def pixel(self) -> int:
        return max(2, round(SIZES[self.engine.config["size"]] * self.scale))

    def draw(self):
        visible = self.engine.visible()
        px = self.pixel()
        slot, height = px * 20, px * 32
        self.place(max(1, len(visible)) * slot, height)
        self.canvas.delete("all")
        for index, snap in enumerate(visible):
            self.draw_pet(index * slot, slot, px, snap)

    def draw_pet(self, left, slot, px, snap):
        agent, state, frame = snap["id"], snap["state"], self.frame
        pet = self.engine.pet(agent)
        center, feet = left + slot / 2, px * 27
        color = STATE_COLORS[state]
        urgent = state in ATTENTION or state == "waiting_reply"
        selected, hovered = self.selected == agent, self.hovered == agent

        # Halo of pixels: Tk has no soft glow, and its stipple fill ignores colour on Windows
        halo = None
        if state in ATTENTION:
            halo = (color, frame % 2)
        elif state == "waiting_reply":
            halo = (color, frame // 2 % 2)
        elif selected or hovered:
            halo = (AGENTS[agent][4], 0)
        if halo:
            for i in range(halo[1], 24, 2):
                angle = i * math.pi / 12
                x, y = center + math.cos(angle) * px * 9.5, px * 18.5 + math.sin(angle) * px * 9
                self.canvas.create_rectangle(x - px / 2, y - px / 2, x + px / 2, y + px / 2, fill=halo[0], outline="")

        self.canvas.create_oval(center - px * 5, feet - px, center + px * 5, feet + px * 0.5, fill="#1F2430",
                                outline="")
        zoom = px * (1.07 if hovered else 1.0)
        dx, dy = looks.bounce(state, frame)
        looks.draw_grid(self.canvas, looks.grid(agent, state, frame, pet["accessory"]),
                        looks.palette(agent, pet["tint"], state),
                        center - zoom * 8 + zoom * dx, feet - zoom * 16.8 + zoom * dy, zoom)
        icon = looks.status_icon(state, frame) if state != "offline" else None
        if icon:
            rows, colors = icon
            size = max(2, round(px * 0.8))
            bob = 0 if frame % 2 == 0 else size * 0.8
            looks.draw_grid(self.canvas, rows, colors, left + slot - len(rows[0]) * size - px, px + bob, size)

        # Name tag: state dot + short label
        font = ("Consolas", -max(10, round(px * 3)), "bold")
        top, bottom = feet + px * 0.8, px * 31.6
        middle = (top + bottom) / 2
        text = self.canvas.create_text(center + px * 1.2, middle, text=AGENTS[agent][0], fill="#FFFFFF", font=font)
        x0, _, x1, _ = self.canvas.bbox(text)
        x0, x1 = x0 - px * 3.2, x1 + px * 1.2
        outline = color if urgent else AGENTS[agent][4] if selected else "#333947"
        self.canvas.create_polygon(capsule(x0, top, x1, bottom), fill="#141824", outline=outline, smooth=True)
        self.canvas.tag_raise(text)
        r = px * 0.8
        self.canvas.create_oval(x0 + px * 1.4 - r, middle - r, x0 + px * 1.4 + r, middle + r, fill=color, outline="")

    # --- window ---

    def place(self, width, height):
        if self.anchor is None:
            _, _, right, bottom = winapi.work_area()
            saved = self.engine.config.get("anchor")
            # A saved position may be on a monitor that is no longer there
            fits = saved and 0 < saved[0] <= self.root.winfo_vrootwidth() and 0 < saved[1] <= self.root.winfo_vrootheight()
            self.anchor = list(saved) if fits else [right - 24, bottom - 8]
        key = (width, height, tuple(self.anchor), self.engine.config["background"], self.shown)
        if key == self.layout_key:
            return
        self.layout_key, self.size = key, (width, height)
        x, y = self.anchor[0] - width, self.anchor[1] - height
        self.root.geometry(f"{width}x{height}+{x}+{y}")
        self.place_plate(x, y, width, height)

    def place_plate(self, x, y, width, height):
        style = self.engine.config["background"]
        if style == "transparent" or not self.shown:
            self.plate.withdraw()
            return
        top = self.pixel() * 3
        self.plate.geometry(f"{width}x{height - top}+{x}+{y + top}")
        self.plate.attributes("-alpha", 0.45 if style == "frosted" else 0.88)
        self.plate.deiconify()
        self.plate.update_idletasks()
        winapi.round_corners(self.plate, width, height - top, self.px(32))
        if style == "frosted":
            winapi.blur_behind(self.plate)
        self.root.lift(self.plate)

    def apply_level(self):
        on_top = self.engine.config["on_top"]
        for window in (self.plate, self.root):
            window.attributes("-topmost", on_top)
        if not on_top:  # "on the desktop": behind every other window
            self.root.lower()
            self.plate.lower(self.root)

    def raise_bar(self, force_top: bool):
        if force_top:
            self.plate.attributes("-topmost", True)
            self.root.attributes("-topmost", True)
        self.plate.lift()
        self.root.lift()

    def set_shown(self, shown: bool):
        self.shown = shown
        self.layout_key = None
        if shown:
            self.root.deiconify()
            self.draw()
            self.apply_level()
        else:
            self.root.withdraw()
            self.plate.withdraw()
            self.select(None)

    # --- popups ---

    def select(self, agent, seconds: float = 5.0):
        self.selected, self.close_at = agent, time.time() + seconds
        self.update_popups()

    def update_popups(self):
        snaps = {s["id"]: s for s in self.engine.snapshots}
        if self.selected:
            if self.drawer and self.drawer.contains_pointer():
                self.close_at = time.time() + 5.0
            elif time.time() >= self.close_at:
                self.selected = None
        snap = snaps.get(self.selected) if self.shown else None
        key = snap and (snap["id"], snap["state"], snap["task"], snap["detail"], repr(snap["quota"]),
                        int(time.time()), i18n.current())
        if key != self.drawer_key:
            old, self.drawer = self.drawer, None
            if snap:
                self.drawer = popups.detail_drawer(
                    self.root, self.scale, snap, lambda a=snap["id"]: self.jump(a),
                    lambda a=snap["id"]: self.acknowledge(a), lambda: self.select(None),
                    self.enable_quota if popups.can_enable(snap["id"], self.engine.config["quota_providers"]) else None)
                self.show_popup(self.drawer, snap["id"])
            if old:
                old.destroy()
            self.drawer_key = key

        snap = snaps.get(self.hovered) if self.shown and not self.selected else None
        key = snap and (snap["id"], snap["state"], snap["task"], repr(snap["quota"]), i18n.current(),
                        tuple(self.engine.config["quota_providers"]))
        if key != self.card_key:
            old, self.card = self.card, None
            if snap:
                self.card = popups.hover_card(self.root, self.scale, snap, self.engine.config["quota_providers"])
                self.show_popup(self.card, snap["id"])
            if old:
                old.destroy()
            self.card_key = key

    def show_popup(self, popup, agent):
        ids = [s["id"] for s in self.engine.visible()]
        index = ids.index(agent) if agent in ids else 0
        left, top = self.anchor[0] - self.size[0], self.anchor[1] - self.size[1]
        popup.show((left, top, self.anchor[0], self.anchor[1]),
                   int(left + self.size[0] / max(1, len(ids)) * (index + 0.5)))

    def enable_quota(self):
        """Opens the guide, where each source is explained before the user ticks it."""
        self.select(None)
        self.open_setup()

    def jump(self, agent):
        self.select(None)
        if not self.engine.jump(agent):
            winsound.MessageBeep()  # nothing to jump to

    def acknowledge(self, agent):
        self.select(None)
        self.engine.acknowledge(agent)

    # --- mouse ---

    def on_press(self, event):
        self.drag = (event.x_root, event.y_root, list(self.anchor), False, self.agent_at(event.x))

    def on_drag(self, event):
        if not self.drag:
            return
        x0, y0, start, moved, agent = self.drag
        dx, dy = event.x_root - x0, event.y_root - y0
        if not moved and abs(dx) + abs(dy) <= 5:
            return
        self.drag = (x0, y0, start, True, agent)
        self.anchor = [start[0] + dx, start[1] + dy]
        self.draw()

    def on_release(self, _):
        if not self.drag:
            return
        moved, agent = self.drag[3], self.drag[4]
        self.drag = None
        if moved:
            self.engine.set("anchor", self.anchor)
        elif agent:
            self.select(None if self.selected == agent else agent)

    def on_double(self, event):
        self.drag = None
        agent = self.agent_at(event.x)
        if agent:
            self.jump(agent)

    # --- alerts and tray ---

    def alert(self, snap, strong: bool):
        if strong:
            if not self.shown:
                self.set_shown(True)
            self.raise_bar(True)
            # The engine is mid-refresh here; open the drawer once it has the new snapshot
            self.root.after(0, lambda: self.select(snap["id"], 8.0))
        elif self.shown:
            self.raise_bar(False)
        if self.engine.config["muted"]:
            return
        state = snap["state"]
        play(state)
        key = {"approval": "n_approval", "stuck": "n_stuck"}.get(state, "n_reply")
        self.tray.notify("AgentPets · " + tr(key, name=AGENTS[snap["id"]][1]), snap["task"])

    def update_tray(self):
        states = [s["state"] for s in self.engine.enabled()]
        attention = sum(s in ATTENTION for s in states)
        waiting = states.count("waiting_reply")
        working = sum(s in ("working", "thinking") for s in states)
        kind, color, count = (("alert", "#FF4D6D", attention) if attention else
                              ("reply", "#22D3EE", waiting) if waiting else
                              ("busy", "#4ADE80", 0) if working else ("idle", "#CBD5E1", 0))
        tip = "AgentPets" + (f" · {count}" if count else "")
        if (kind, tip) == self.icon_key:
            return
        self.icon_key = (kind, tip)
        path = common.DATA_DIR / f"tray-{kind}.ico"
        if not path.exists():
            common.DATA_DIR.mkdir(parents=True, exist_ok=True)
            winapi.write_icon(path, TRAY_ART, {"M": color, "E": "#141824"})
        self.tray.set_icon(path, tip)

    # --- menu ---

    def show_menu(self, x, y):
        engine, config = self.engine, self.engine.config
        menu = tk.Menu(self.root, tearoff=0)
        self.menu_vars = []

        def check(label, value, command):
            var = tk.BooleanVar(value=value)
            self.menu_vars.append(var)
            menu.add_checkbutton(label=label, variable=var, command=command)

        def choice(label, options, current, pick):
            sub = tk.Menu(menu, tearoff=0)
            var = tk.StringVar(value=current)
            self.menu_vars.append(var)
            for value, text in options:
                sub.add_radiobutton(label=text, value=value, variable=var, command=lambda v=value: pick(v))
            menu.add_cascade(label=label, menu=sub)

        def apply(key, value):
            engine.set(key, value)
            self.layout_key = None
            self.draw()

        def toggle(key):
            apply(key, not config[key])

        def toggle_level():
            toggle("on_top")
            self.apply_level()

        def toggle_demo():
            engine.demo = not engine.demo
            self.polled = 0.0

        menu.add_command(label="AgentPets", state="disabled")
        for snap in engine.enabled():
            menu.add_command(label=f"{DOTS[snap['state']]} {AGENTS[snap['id']][1]} · {tr(snap['state'])}",
                             command=lambda a=snap["id"]: self.jump(a))
        menu.add_separator()
        menu.add_command(label=tr("m_customize"), command=self.open_studio)
        choice(tr("m_size"), [(k, tr(k)) for k in SIZES], config["size"], lambda v: apply("size", v))
        choice(tr("m_background"), [("transparent", tr("bg_transparent")), ("frosted", tr("bg_frosted")),
                                    ("dark", tr("bg_dark"))], config["background"],
               lambda v: apply("background", v))
        choice(tr("m_language"), [("", tr("m_system"))] + list(i18n.LANGUAGES.items()), config["language"],
               self.set_language)
        menu.add_command(label=tr("m_setup"), command=self.open_setup)
        if config["quota_providers"]:
            menu.add_command(label=tr("m_refresh"), command=engine.refresh_quota)
        else:
            menu.add_command(label=tr("q_enable"), command=self.open_setup)
        if (Path.home() / "AI_Hub").exists():
            check("AI_Hub", config["ai_hub"], lambda: toggle("ai_hub"))
        menu.add_command(label=tr("m_hide" if self.shown else "m_show"),
                         command=lambda: self.set_shown(not self.shown))
        check(tr("m_running_only"), config["running_only"], lambda: toggle("running_only"))
        check(tr("m_on_top"), config["on_top"], toggle_level)
        check(tr("m_mute"), config["muted"], lambda: toggle("muted"))
        choice(tr("m_stuck_after"), [(str(n), tr("m_minutes", n=n)) for n in (2, 3, 5, 10)],
               str(config["stuck_minutes"]), lambda v: engine.set("stuck_minutes", int(v)))
        check(tr("m_autostart"), common.autostart_enabled(),
              lambda: common.set_autostart(not common.autostart_enabled(), Path(__file__).resolve()))
        menu.add_separator()
        check(tr("m_demo"), engine.demo, toggle_demo)
        menu.add_command(label=tr("m_test"), command=engine.test_alert)
        menu.add_separator()
        menu.add_command(label=tr("m_quit"), command=self.quit)
        # Without foreground focus a menu opened from the tray never closes on an outside click
        ctypes.windll.user32.SetForegroundWindow(ctypes.c_void_p(winapi.toplevel_handle(self.root)))
        menu.tk_popup(x, y)

    def set_language(self, code: str):
        self.engine.set("language", code)
        i18n.set_language(i18n.current())
        self.icon_key = None
        self.polled = 0.0
        for dialog in (self.studio, self.onboarding):
            if dialog and dialog.window.winfo_exists():
                dialog.window.destroy()

    def open_studio(self):
        if self.studio and self.studio.window.winfo_exists():
            self.studio.window.lift()
        else:
            self.studio = dialogs.Studio(self)

    def open_setup(self):
        if self.onboarding and self.onboarding.window.winfo_exists():
            self.onboarding.window.lift()
        else:
            self.onboarding = dialogs.Onboarding(self)

    def quit(self):
        self.tray.stop()
        self.root.destroy()


def main():
    ctypes.windll.shcore.SetProcessDpiAwareness(1)
    ctypes.windll.shell32.SetCurrentProcessExplicitAppUserModelID("AgentPets")
    mutex = winapi.kernel32.CreateMutexW(None, False, "AgentPetsSingleInstance")
    if ctypes.get_last_error() == 183:  # already running
        return
    PetApp().root.mainloop()
    del mutex


if __name__ == "__main__":
    main()
