# Security & Privacy Policy

AgentPets is designed from the ground up to be safe for developer workstations:

- **No network code of its own**: AgentPets opens no connections. Quota queries are off by default. For each source you enable, it runs the official `claude` and `agy` CLIs (`-p "/usage"`), and those CLIs contact their own services with their own sign-in.
- **Local-Only State**: Status JSON files are written strictly to `~/.local/share/agent-pets/status/` with atomic file replacement.
- **No Credential Access**: AgentPets never reads `~/.ssh`, `.env` files, API keys or OAuth tokens. For Codex quota it scans local session logs in `~/.codex/sessions` and uses only the `rate_limits` field; nothing else from them is kept.
- **Safe Hook Installation**: `scripts/install-hooks.py` always creates a `.bak.agent-pets` backup before appending hooks to existing configurations, and `uninstall.sh` removes only AgentPets-owned hook entries.

## What AgentPets reads on your Mac
No macOS permission (Accessibility, Screen Recording, Input Monitoring) is required.

| Read | Used for | Not read |
|---|---|---|
| Paths, parent/child relations and CPU time of running processes | which agents are open or busy; whether an approved command started | arguments, open files |
| Name of the frontmost app, and seconds since your last input | clearing the "waiting for you" bubble once you have looked | window titles, screen contents, which keys or buttons |
| Pointer position while you drag or hover the pets | moving and popups | global mouse or keyboard events |
| `~/AI_Hub`, only if you switch that menu item on (shown only when the folder exists) | personal task-board integration | |

## What is stored
Status files under `~/.local/share/agent-pets/` hold state, tool name, project folder name, and the text of permission notices sent by Claude Code (which can mention a command). Your prompts are not stored. Task text and folder names appear in pop-ups and system notifications, so they are visible when you record or share your screen.
