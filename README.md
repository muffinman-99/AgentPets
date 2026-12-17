# ✦ AgentPets

**Cute, zero-background 8-bit pixel pets floating on your macOS desktop to show what all your AI coding agents are doing in real time.**

[English](README.md) | [简体中文](README_ZH.md)

<p align="center">
  <img src="assets/demo.gif" alt="AgentPets Demo" width="680" />
</p>

---

## Let your AI install it

```text
Read https://github.com/muffinman-99/AgentPets/blob/main/SETUP_FOR_AGENTS.md and install AgentPets for me. Tell me what you are doing at each step and ask me before deciding anything.
```

Any AI agent that can run commands on your Mac will do. A chat-only AI works too: it will tell you what to paste, one step at a time.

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
  | **Waiting for Reply** | Cyan `?` bubble | Expectant gentle bounce | Gentle `Tink` + notification (clears once you have viewed the app, or after 15m) |
  | **Idle** | Floating `zZ` | Sleepy eyes, completely still | Silent |
  | **Offline** | None | Solid grayscale (no text bleed), completely still | Silent |
- **Pet Studio (Custom Accessories, Colors & Backgrounds)**:
  - Toggle any of the 11 agents on/off, pick from **6 pixel accessories** (Crown, Headphones, Sprout, Bow, Shades, None; CLI pets like `CC>_` and `AGY>_` carry a built-in terminal visor), customize color tints, choose **Small / Medium / Large** sizes, and switch between **3 background styles** (Transparent / Frosted Glass / Dark Pill).
- **Multi-Session Safe**:
  - Tracks concurrent sessions per agent by `session_id` / `conversationId` and aggregates by priority (`Approval > Stuck > Working > Thinking > Waiting Reply > Idle`), so one finished session never hides another active or approval-blocked session.
- **Zero-Friction, Zero-Shift Interaction**:
  - Drag (> 5pt threshold) anywhere to place on your desktop (position persisted; never steals clicks).
  - **Hover** a pet for a floating card with its current task and 5h / weekly quota bars (works even when unfocused).
  - **Single-click** a pet for a compact independent detail card (never shifts the pet bar; auto-closes after 5s; pauses on hover).
  - **Double-click** a pet to jump straight to its App or Terminal window (macOS 15 reliable activation).
  - Menu bar `✦`: Customize, Size, Background, On top, Running only, Mute, Stuck after, Demo. The app speaks 16 languages, following your system unless you pick one in the menu.

---

## Quick Install (macOS 14+)

Requires macOS 14+ and Apple Command Line Tools (`swiftc`).

```bash
git clone https://github.com/muffinman-99/AgentPets.git
cd AgentPets
chmod +x build.sh install.sh uninstall.sh
./build.sh
./install.sh
```

- Want to install **without** modifying Claude Code / Antigravity hook configs? Run `./install.sh --no-hooks`.
- Want to build a **Universal Binary** (Apple Silicon + Intel)? Run `./build.sh --universal`.
- Want to cleanly remove everything (including LaunchAgent and hooks)? Run `./uninstall.sh`.

---

## Quick Install (Windows 10/11)

Needs Python 3.9+ from python.org. 16 interface languages.

```powershell
git clone https://github.com/muffinman-99/AgentPets.git
cd AgentPets
python windows\install.py
```

Details and uninstall: [windows/README.md](windows/README.md). AI agents: follow [windows/SETUP_FOR_AGENTS.md](windows/SETUP_FOR_AGENTS.md).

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

### Quota Bars (5h / Weekly)

Hover a pet to see used percentage and time until reset. **Off by default**: turn on each source in the first-launch guide (later: menu bar ✦ → Setup…). Enabled sources refresh at launch, every 5 minutes, and on hover when older than 2 minutes.

| Agent | Source |
|---|---|
| Claude App / CLI | `claude -p "/usage"` (Claude Code CLI installed and signed in) |
| Antigravity App / CLI | `agy -p "/usage"`, split into Gemini and Claude/GPT groups (`agy` installed and signed in) |
| Codex | the `rate_limits` field in local session logs under `~/.codex/sessions` (expired windows are hidden) |
| Muse | no query interface; ask Muse to write `~/.local/share/agent-pets/quota/muse.json` itself (format in AGENTS.md); the card shows its age |
| Others | no automatic source yet; write them manually |

Manual write (any agent):

```bash
~/.local/bin/agent-pets-report --quota <agent> <5h_percent> <weekly_percent> [5h_reset] [weekly_reset]
```

---

## Privacy & Security

- **No telemetry, no cloud sync**: AgentPets has no network code. Quota queries are off by default; only after you enable a source does it run the official `claude` / `agy` CLIs (which contact their own services) or read Codex's local logs.
- **Read-only process monitoring**: Uses native macOS `NSWorkspace` and `libproc` CPU deltas only.
- **No secrets or raw prompts**: Hook scripts only record event types, tool names, and directory names — never raw user prompts or credentials. See [SECURITY.md](SECURITY.md).

---

## Customizing with Your Own AI Agent

Want to add a new AI agent, tweak a 16×16 pixel sprite, or wire up a custom quota/hook provider? Point your favorite AI coding agent (Claude Code, Codex, Antigravity, Cursor, etc.) at **[AGENTS.md](AGENTS.md)** and **[CONTRIBUTING.md](CONTRIBUTING.md)** — it contains the full architecture map, pixel palette codes, JSON schemas, and step-by-step modification recipes.

---

## License

[MIT](LICENSE)
