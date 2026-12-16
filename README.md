# ✦ AgentPets

**Cute, zero-background 8-bit pixel pets floating on your macOS desktop to show what all your AI coding agents are doing in real time.**

[English](README.md) | [简体中文](README_ZH.md)

<p align="center">
  <img src="assets/demo.gif" alt="AgentPets Demo" width="680" />
</p>

---

## Why AgentPets?

Running multiple AI agents across terminals and desktop apps makes it easy to miss when one is **waiting for approval**, **stuck on a command**, or **finished and waiting for your reply**.

**AgentPets** puts tiny, crisp 16×16 logo-abstracted pixel spirits directly on your desktop — no bulky window box, no background panel, near-zero memory footprint:

- **11 Built-in Agents** with first-launch auto-detection:
  - **Claude App** & **Claude CLI** (automatically split via `CLAUDE_CODE_ENTRYPOINT`)
  - **Codex**
  - **Antigravity App** & **Antigravity CLI** (automatically split via `transcriptPath`)
  - **Gemini CLI**
  - **Muse**
  - **Cursor**, **Windsurf**, **OpenCode**, **Aider**
- **7 Clear Visual States**:
  | State | Pixel Bubble | Pet Behavior | Alert |
  |---|---|---|---|
  | **Working** | Green pixel keyboard | Happy rhythmic bounce | Silent |
  | **Thinking** | White `...` bubble | Gentle bobbing | Silent |
  | **Needs Approval** | Pulsing red `!` bubble | Energetic jump + red glow | Pops to top + chime + macOS notification |
  | **Stuck** | Blue sweat drop | Shivering + amber glow | Pops to top + chime + macOS notification |
  | **Waiting for Reply** | Cyan `?` bubble | Expectant gentle bounce | Gentle `Tink` + notification (auto-idles after 15m) |
  | **Idle** | Floating `zZ` | Sleepy eyes, completely still | Silent |
  | **Offline** | None | Solid grayscale (no text bleed), completely still | Silent |
- **Pet Studio (Custom Accessories, Colors & Backgrounds)**:
  - Toggle any of the 11 agents on/off, pick from **6 pixel accessories** (Crown, Headphones, Sprout, Bow, Shades, None; CLI pets like `CC>_` and `AGY>_` carry a built-in terminal visor), customize color tints, choose **Small / Medium / Large** sizes, and switch between **3 background styles** (Transparent / Frosted Glass / Dark Pill).
- **Multi-Session Safe**:
  - Tracks concurrent sessions per agent by `session_id` / `conversationId` and aggregates by priority (`Approval > Stuck > Working > Thinking > Waiting Reply > Idle`), so one finished session never hides another active or approval-blocked session.
- **Zero-Friction, Zero-Shift Interaction**:
  - Drag (> 5pt threshold) anywhere to place on your desktop (position persisted; never steals clicks).
  - **Hover** a pet with quota data to preview its 5h / weekly usage progress bar in an independent floating tooltip (works even when unfocused).
  - **Single-click** a pet for a compact independent detail card (never shifts the pet bar; auto-closes after 5s; pauses on hover).
  - **Double-click** a pet to jump straight to its App or Terminal window (macOS 15 reliable activation).
  - Menu bar `✦` icon for quick Floating/Desktop layer toggle, Background Style, Hide Offline, Size, Do Not Disturb, Stuck Threshold, Demo Mode, and Pet Studio.

---

## Quick Install (macOS 14+)

Requires macOS 14+ and Apple Command Line Tools (`swiftc`).

```bash
git clone https://github.com/<your-username>/AgentPets.git
cd AgentPets
chmod +x build.sh install.sh uninstall.sh
./build.sh
./install.sh
```

- Want to install **without** modifying Claude Code / Antigravity hook configs? Run `./install.sh --no-hooks`.
- Want to build a **Universal Binary** (Apple Silicon + Intel)? Run `./build.sh --universal`.
- Want to cleanly remove everything (including LaunchAgent and hooks)? Run `./uninstall.sh`.

---

## Custom Agent Reporting Protocol

Any agent, hook, or shell script can report live status with a single command:

```bash
~/.local/bin/agent-pets-report <agent_id> <state> [task_summary] [detail] [app_name] [session_id]
```

- **`agent_id`**: `claude_app`, `claude_cli`, `codex`, `agy_app`, `agy_cli`, `gemini`, `muse`, `cursor`, `windsurf`, `opencode`, `aider`
- **`state`**: `working`, `thinking`, `approval`, `stuck`, `waiting_reply`, `idle`

Example:

```bash
~/.local/bin/agent-pets-report codex approval "Approve rm -rf dist?" "Waiting in Terminal" "Terminal"
```

Status files are stored locally as plain JSON in `~/.local/share/agent-pets/status/<agent_id>.json`.

### Optional 5h / Weekly Quota Hover Bar

AgentPets stays **100% local and never touches credentials or cookies**. You can optionally feed 5-hour and weekly usage percentages to display a sleek hover progress bar above any pet:

#### 1. Claude (App & CLI) — Official Auto-Sync via `statusLine`
Claude Code natively pipes official `rate_limits` (`five_hour` / `seven_day`) JSON to its `statusLine` command. Enable it with one command (does not overwrite an existing custom `statusLine`):

```bash
python3 scripts/install-hooks.py --with-claude-quota
```

Or add to `~/.claude/settings.json` manually:
```json
"statusLine": {
  "type": "command",
  "command": "~/.local/bin/agent-pets-report --claude-statusline"
}
```

#### 2. Any Other Agent (Antigravity, Codex, Gemini CLI, Cursor, Muse, etc.)
Feed quota data from any local script or external usage tool:

```bash
~/.local/bin/agent-pets-report --quota <agent> <5h_percent> <weekly_percent> [5h_reset] [weekly_reset]

# Examples (note: agy and gemini use separate quota pools):
~/.local/bin/agent-pets-report --quota claude 42 68 "2h 15m" "3d"
~/.local/bin/agent-pets-report --quota agy 25 50 "3h 10m" "4d"
~/.local/bin/agent-pets-report --quota gemini 15 30 "4h" "5d"
```

Quota JSON files are stored at `~/.local/share/agent-pets/quota/<agent>.json` (`claude.json` is shared by `claude_app` & `claude_cli`; `agy.json` is shared by `agy_app` & `agy_cli`; `gemini.json` is separate).

---

## Privacy & Security

- **100% local**: Zero network calls, zero telemetry, zero cloud sync.
- **Read-only process monitoring**: Uses native macOS `NSWorkspace` and `libproc` CPU deltas only.
- **No secrets or raw prompts**: Hook scripts only record event types, tool names, and directory names — never raw user prompts or credentials. See [SECURITY.md](SECURITY.md).

---

## Customizing with Your Own AI Agent

Want to add a new AI agent, tweak a 16×16 pixel sprite, or wire up a custom quota/hook provider? Point your favorite AI coding agent (Claude Code, Codex, Antigravity, Cursor, etc.) at **[AGENTS.md](AGENTS.md)** and **[CONTRIBUTING.md](CONTRIBUTING.md)** — it contains the full architecture map, pixel palette codes, JSON schemas, and step-by-step modification recipes.

---

## License

[MIT](LICENSE)
