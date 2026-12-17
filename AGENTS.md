# AGENTS.md — AI Coding Agent Onboarding & Customization Guide

This file is written for AI coding agents (Claude Code, Codex, Antigravity, Gemini CLI, Cursor, Windsurf, OpenCode, Aider, etc.) so you can understand **AgentPets** in 30 seconds and customize it cleanly on the first try.

---

> Installing AgentPets **for a user**? Read [SETUP_FOR_AGENTS.md](SETUP_FOR_AGENTS.md) instead; this file is for changing the code.

## 1. Architecture Overview

AgentPets is a zero-dependency native macOS (14+) SwiftUI + AppKit menu-bar & floating-panel app (`LSUIElement = true`) compiled directly via `swiftc` (no Xcode project or SPM packages required).

```text
AgentPets/
├── Sources/
│   ├── L10n.swift            # tr("id"): every user-visible string lives in windows/lang/*.json (16 languages, shared with Windows); reporter writes zh/en, translated() matches rep_* ids
│   ├── Models.swift          # AgentID (11 agents), AgentWorkState (7 states), PetAccessory (6), PetColorTint (7), PetSizePreset (S/M/L), DeskBackgroundStyle (3), QuotaInfo, HookStatusPayload
│   ├── PixelArt.swift        # 16×16 ASCII pixel sprites (SpriteLibrary), built-in CLI visor, accessory overlays, 8-bit status bubbles, solid grayscale offline filter
│   ├── ProcessMonitor.swift  # First-launch auto-detection (detectInstalledAgents) + live NSWorkspace & libproc CPU delta polling
│   ├── AIHubReader.swift     # Optional ~/AI_Hub/tasks/claimed & log reader (silently no-ops if ~/AI_Hub does not exist)
│   ├── StatusEngine.swift    # @MainActor state aggregator: merges Hooks + Processes + Quotas + AI_Hub, stuck timer, alerts, sounds, notifications, macOS 15 window activation
│   ├── DeskView.swift        # Main pet bar (DeskView), PetClickDragOverlay (5pt drag threshold + NSTrackingArea(.activeAlways)), DetailPopupHostView, HoverCard, QuotaRows
│   ├── OnboardingView.swift  # First-launch guide + per-provider quota opt-in (QuotaProvider)
│   ├── PetStudioView.swift   # Lightweight SwiftUI window for toggling agents, accessories, color tints, and size presets
│   └── AgentPetsApp.swift    # NSApplicationDelegate: 3 independent NSPanels (main pet bar never resizes on click/hover, detailPanel, quotaPanel) + NSStatusItem menu bar
├── scripts/
│   ├── agent-pets-report.py  # Installed to ~/.local/bin/agent-pets-report; handles Claude/Antigravity hooks, --claude-statusline, --quota, and direct CLI reporting; multi-session priority merge
│   └── install-hooks.py      # Backup-safe hook merger/remover for ~/.claude/settings.json and ~/.gemini/config/hooks.json (supports --with-claude-quota and --remove)
├── assets/
│   └── demo.gif              # 12-frame animated hero GIF for README
├── build.sh                  # Compiles build/AgentPets.app (supports --universal for arm64 + x86_64)
├── install.sh                # Installs ~/Applications/AgentPets.app, ~/.local/bin/agent-pets-report, hooks (skip with --no-hooks), and dynamic $HOME LaunchAgent
├── uninstall.sh              # Cleanly stops LaunchAgent and removes app, CLI, plist, and AgentPets hooks
└── .github/workflows/release.yml  # Auto-builds Universal Binary .zip and .dmg on v* tags
```

---

## 2. Local File Protocols

### Status Files (`~/.local/share/agent-pets/status/<agent_id>.json`)
Written atomically by `~/.local/bin/agent-pets-report`. Multi-session safe: concurrent sessions are stored under `sessions[session_id]` (pruned after 30 min) and aggregated by priority (`approval > stuck > working > thinking > waiting_reply > idle`):

```json
{
  "agent": "claude_cli",
  "state": "working",
  "task": "执行工具：edit_file",
  "detail": "项目: AgentPets",
  "appName": "Terminal",
  "pid": 12345,
  "updatedAt": 1797414000.0,
  "activeSessionId": "sess_abc",
  "sessionCount": 1,
  "sessions": {
    "sess_abc": { "state": "working", "task": "...", "detail": "...", "appName": "Terminal", "pid": 12345, "updatedAt": 1797414000.0 }
  }
}
```

### Quota Files (`~/.local/share/agent-pets/quota/<pool>.json`)
Written by `agent-pets-report --refresh-quota` (run by the app only for providers the user opted into, named as arguments: `--refresh-quota claude agy codex`; no arguments does nothing), by `--claude-statusline`, or manually by `--quota <pool> <5h%> <week%> [5h_reset] [week_reset]` (legacy `fiveHourPercent`/`weeklyPercent` keys, still supported):

```json
{
  "updatedAt": 1797414000.0,
  "windows": [{ "group": "Gemini", "label": "5h", "percent": 35.6, "resetsAt": 1797417591.0 }],
  "note": "optional text shown instead of / below the bars"
}
```

`percent` is the used share. Sources: `claude -p "/usage"` (text), `agy -p "/usage" --output-format json`, Codex session logs. Both CLIs' output formats can change between versions; the parsers are `parse_claude_usage` / `parse_agy_usage`.

Agents with no query interface (e.g. Muse) can **push** this file themselves: write `quota/<agent_id>.json` with `updatedAt` and `resetsAt` as epoch seconds. No toggle is needed; the app only reads the local file, shows its age, and hides windows past `resetsAt`.

**Antigravity permission prompts** have no hook event. The reporter marks `pendingCommand` on `run_command`, and the app reports `approval` if the agent process has spawned nothing 4s later. Prompts for other tools are not detected.

Quota pool lookup order in `StatusEngine.readQuota(for:)`:
- `claude_app` / `claude_cli` → `<agent_id>.json`, then `claude.json`
- `agy_app` / `agy_cli` → `<agent_id>.json`, then `agy.json`, then `antigravity.json`
- `gemini` (and all other agents) → `<agent_id>.json` only (kept separate from Antigravity!)

---

## 3. Recipes for Common Customizations

### Recipe A: Add a New AI Agent
1. **`Sources/Models.swift`**: Add a case to `AgentID` (`rawValue`, `shortLabel`, `displayName`, `isCLI`, `primaryHex`, `accentHex`). If it has both an App and CLI pair and needs a built-in CLI visor, add it to `hasBuiltInCLIVisor`.
2. **`Sources/PixelArt.swift`**:
   - Add its color map in `SpriteLibrary.basePalette(for:)`.
   - Add a 16-row × 16-char ASCII grid method in `SpriteLibrary` and wire it in `SpriteLibrary.grid(for:state:frame:)`.
3. **`Sources/ProcessMonitor.swift`**:
   - Add install-path check in `detectInstalledAgents()`.
   - Add GUI (`NSWorkspace`) and/or CLI (`proc_pidpath`) matching in `sample()`.
4. **`Sources/StatusEngine.swift`**:
   - Add window activation candidates in `defaultApps(for:)` and fallback `.app` path in `jumpToAgent(_:)`.

### Recipe B: Edit or Create a 16×16 Pixel Sprite
Every sprite in `Sources/PixelArt.swift` is an array of **16 strings, each exactly 16 characters wide** (`.` = transparent):
- Body palette keys (recolored when user picks a `PetColorTint`): `M` (main), `L` (light highlight), `D` (dark shade), `O` (deep outline/feet)
- Fixed accent keys: `E` (eyes), `C` (cheeks/blush), `W` (white glint), `S` (working sparkles)
- Built-in CLI visor & accessory keys: `V` (dark visor/shades), `T` (green visor glow), `K` (crown gold), `J` (jewel/bow red-pink), `P` (sprout leaf), `H` (headphone band), `U` (pink accent)
- **Important**: Keep `step = sleepy ? false : (frame % 2 == 1)` so `idle` and `offline` sprites stay completely still.

### Recipe C: Add a New Pixel Accessory
1. Add a new case to `PetAccessory` in `Sources/Models.swift`.
2. Add its pixel overlay in `SpriteLibrary.applyAccessory(_:to:sleepy:)` in `Sources/PixelArt.swift`.

### Recipe D: Add a New Hook / Agent Status Provider
- Update `scripts/agent-pets-report.py` with a new `--hook <provider>` handler (or call `~/.local/bin/agent-pets-report <agent_id> <state> "<task>" "<detail>" "<appName>" "<sessionId>"` directly from any tool hook).
- Remember: Antigravity hooks MUST print `{}\n` to stdout so they fail open and never block tool execution.

### Recipe E: Build, Hot-Reload, and Test Locally
```bash
./build.sh              # Fast native compile (~20s) into build/AgentPets.app
./install.sh            # Installs ~/Applications/AgentPets.app, CLI, hooks, and restarts LaunchAgent
```
- Test alerts/animations without waiting for real agents: Menu bar `✦` → **演示模式 / Demo** or **测试提醒 / Test alert**.
- Test quota hover/detail card:
  ```bash
  ~/.local/bin/agent-pets-report --quota claude 42 68 "2h 15m" "3d"
  ```
- Inspect runtime logs: `cat ~/Library/Logs/agent-pets.log`.

---

## 4. Non-Negotiable Guardrails
- **Never** add network code, telemetry, or credential/cookie/OAuth token reading. Quota comes from official CLIs or local logs only, and every source stays off until the user turns it on.
- **Never** resize the main pet-bar `NSPanel` on click or hover — keep popups in `detailPanel` and `quotaPanel` so double-clicking never shifts the sprites.
- **Never** hardcode `/Users/<username>` anywhere in tracked files; always derive paths from `$HOME` or `FileManager.default.homeDirectoryForCurrentUser`.
