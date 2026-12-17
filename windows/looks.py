"""Palettes, accessories, status bubbles and motion: the drawing half of PixelArt.swift."""

import sprites
from engine import AGENTS

ACCESSORIES = ("none", "crown", "headphones", "sprout", "bow", "shades")
TINTS = {  # main, light, dark, outline
    "original": None,
    "coral": ("#F27149", "#FFA67A", "#C84B2B", "#8F2E1A"),
    "mint": ("#45D993", "#9AF7C9", "#249963", "#186E47"),
    "sky": ("#0A84FF", "#5AC8FA", "#0055D4", "#003B99"),
    "violet": ("#8B5CF6", "#C4B5FD", "#6D28D9", "#4C1D95"),
    "gold": ("#F59E0B", "#FDE68A", "#B45309", "#78350F"),
    "sakura": ("#EC4899", "#FBCFE8", "#BE185D", "#831843"),
}


def shade_offline(color: str) -> str:
    r, g, b = (int(color[i:i + 2], 16) for i in (1, 3, 5))
    grey = 0.3 * r + 0.59 * g + 0.11 * b
    return "#" + "".join(f"{max(0, min(255, int((grey + (c - grey) * 0.08 - 128) * 0.9 + 113))):02x}" for c in (r, g, b))


def palette(agent: str, tint: str, state: str) -> dict:
    colors = dict(sprites.PALETTES[agent], **sprites.SHARED)
    if TINTS.get(tint):
        colors.update(zip("MLDO", TINTS[tint]))
    if state == "offline":
        colors = {k: shade_offline(v) for k, v in colors.items()}
    return colors


def _accessory(put, accessory: str) -> None:
    if accessory == "shades":
        for c in range(2, 14):
            put(7, c, "V")
        for c in (3, 4, 5, 6, 9, 10, 11, 12):
            put(8, c, "V")
        put(7, 4, "W")
        put(7, 10, "W")
    elif accessory == "crown":
        for c in (5, 8, 11):
            put(0, c, "K")
        for c in range(5, 12):
            put(1, c, "K")
            put(2, c, "K")
        put(1, 8, "J")
    elif accessory == "sprout":
        for r, c in ((0, 6), (0, 7), (0, 9), (0, 10), (1, 7), (1, 8), (1, 9), (2, 8)):
            put(r, c, "P")
    elif accessory == "bow":
        for r, c, ch in ((1, 9, "J"), (1, 10, "U"), (1, 12, "U"), (1, 13, "J"), (2, 10, "J"), (2, 11, "U"),
                         (2, 12, "J"), (3, 9, "J"), (3, 13, "J")):
            put(r, c, ch)
    elif accessory == "headphones":
        for c in range(4, 12):
            put(2, c, "H")
        for r in range(3, 10):
            put(r, 2, "H")
            put(r, 13, "H")
        for r in range(6, 10):
            put(r, 1, "U")
            put(r, 14, "U")


def grid(agent: str, state: str, frame: int, accessory: str = "none") -> list:
    sleepy = state in ("idle", "offline")
    args = {"sleepy": sleepy, "excited": state in ("approval", "working", "waiting_reply"),
            "step": not sleepy and frame % 2 == 1, "showSparkles": state == "working"}
    fn = getattr(sprites, AGENTS[agent][2])
    rows = [list(r.ljust(16, ".")) for r in fn(*(args[a] for a in fn.__code__.co_varnames[:fn.__code__.co_argcount]))]
    if agent in ("claude_cli", "agy_cli"):  # built-in terminal visor
        for c in range(3, 13):
            rows[7][c] = rows[8][c] = "V"
        if not sleepy:
            for c in (4, 5, 10, 11):
                rows[8][c] = "T"

    def put(r, c, ch):
        if 0 <= r < 16 and 0 <= c < 16:
            rows[r][c] = ch

    _accessory(put, accessory)
    return ["".join(r) for r in rows]


def status_icon(state: str, frame: int):
    even = frame % 2 == 0
    if state == "working":
        k = "L" if even else "G"
        return (["..G....L..", ".GGGGGGGG.", "GWWWWWWWWG", f"GW{k}W{k}W{k}W{k}G", "GWWWWWWWWG", ".GGGGGGGG."],
                {"G": "#22C55E", "L": "#86EFAC", "W": "#14532D"})
    if state == "thinking":
        d = ["A" if frame % 3 == i else "D" for i in range(3)]
        return ([".WWWWWWWW.", "WWWWWWWWWW", f"W{d[0]}WW{d[1]}WW{d[2]}WW", "WWWWWWWWWW", ".WWWWWWWW.",
                 "..WW......", ".W........"], {"W": "#F8FAFC", "D": "#64748B", "A": "#2563EB"})
    if state == "approval":
        return ([".RRRRRR.", "RRRWWRRR", "RRRWWRRR", "RRRWWRRR", "RRRRRRRR", "RRRWWRRR", ".RRRRRR.", "..RR...."],
                {"R": "#FF3B5C" if even else "#FF6B81", "W": "#FFFFFF"})
    if state == "stuck":
        return (["...BB...", "..BLBB..", "..BLBB..", ".BLLBBB.", ".BBBBBB.", ".BBBBBB.", "..BBBB.."],
                {"B": "#38BDF8", "L": "#E0F2FE"})
    if state == "waiting_reply":
        return ([".CCCCCCCC.", "CCWWWWWWCC", "CCWCCCCWCC", "CCCCCWWCCC", "CCCCWCCCCC", "CCCCCCCCCC",
                 "CCCCWCCCCC", ".CCCCCCCC.", "..CC......"], {"C": "#06B6D4" if even else "#22D3EE", "W": "#FFFFFF"})
    if state == "idle":
        rows = (["....ZZZZ", "......Z.", ".....Z..", "....ZZZZ", "zzz.....", "..z.....", ".z......", "zzz....."]
                if frame % 4 < 2 else
                ["...ZZZZ.", ".....Z..", "....Z...", "...ZZZZ.", ".zzz....", "...z....", "..z.....", ".zzz...."])
        return rows, {"Z": "#CBD5E1", "z": "#94A3B8"}
    return None


def bounce(state: str, frame: int):
    """(dx, dy) in sprite pixels."""
    if state == "working":
        return 0, -(frame % 2)
    if state == "thinking":
        return 0, 0 if frame % 4 < 2 else -0.5
    if state == "approval":
        return 0, -1.6 if frame % 2 == 0 else 0
    if state == "stuck":
        return -0.5 if frame % 2 == 0 else 0.5, 0
    if state == "waiting_reply":
        return 0, -0.8 if frame % 4 < 2 else 0
    return 0, 0


def draw_grid(canvas, rows, colors, x, y, px) -> None:
    for r, row in enumerate(rows):
        c = 0
        while c < len(row):
            color = colors.get(row[c])
            end = c + 1
            while end < len(row) and row[end] == row[c]:
                end += 1
            if color:
                canvas.create_rectangle(round(x + c * px), round(y + r * px), round(x + end * px),
                                        round(y + (r + 1) * px), fill=color, outline="")
            c = end
