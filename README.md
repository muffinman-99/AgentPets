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
  | **Offline** | None | Dimmed, completely still | Silent |
- **Pet Studio (Custom Accessories & Colors)**:
  - Toggle any of the 11 agents on/off, pick from **7 pixel accessories** (Terminal Visor `>_`, Crown, Headphones, Sprout, Bow, Shades, None), customize color tints, and choose **Small / Medium / Large** sprite sizes.
- **Multi-Session Safe**:
  - Tracks concurrent sessions per agent by `session_id` / `conversationId` and aggregates by priority (`Approval > Stuck > Working > Thinking > Waiting Reply > Idle`), so one finished session never hides another active or approval-blocked session.
- **Zero-Friction Interaction**:
  - Drag anywhere to place on your desktop (position persisted).
  - **Single-click** a pet for a compact detail card (auto-closes after 5s; pauses on hover).
  - **Double-click** a pet to jump straight to its App or Terminal window.
  - Menu bar `✦` icon for quick Floating/Desktop layer toggle, Hide Offline, Do Not Disturb, Stuck Threshold, Demo Mode, and Pet Studio.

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

Feed local 5-hour and weekly usage percentages to display a sleek hover progress bar above any pet (stays 100% local, zero credentials touched):

```bash
~/.local/bin/agent-pets-report --quota <agent> <5h_percent> <weekly_percent> [5h_reset] [weekly_reset]

# Example (shared across Claude App & Claude CLI):
~/.local/bin/agent-pets-report --quota claude 42 68 "2h 15m" "3d"
```

---

## Privacy & Security

- **100% local**: Zero network calls, zero telemetry, zero cloud sync.
- **Read-only process monitoring**: Uses native macOS `NSWorkspace` and `libproc` CPU deltas only.
- **No secrets or full transcripts**: Hook scripts only extract short event types, tool names, and first-line summaries. See [SECURITY.md](SECURITY.md).

---

## License

[MIT](LICENSE)
