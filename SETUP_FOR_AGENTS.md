# Set up AgentPets for your user (instructions for AI agents)

You are an AI agent and your user wants AgentPets: small pixel pets on the Mac desktop that show what each AI agent is doing and whether it is waiting for them.

You do the work; your user makes the choices. Do not assume a technical background, and never remark on their skill level or experience.

## How to talk to them
- Use their language (if unsure: `defaults read -g AppleLanguages`). Short sentences, everyday words. No "hook", "repo", "binary", "CLI" without a plain explanation ("Terminal: the app where you type commands").
- One step, one question at a time. Say what you are about to do and why, then report what happened.
- Never paste long logs. Say what went wrong in one sentence and what you will do about it.

## Rules you must follow
1. Get a clear yes before: installing Apple's developer tools, running the installer, editing any settings file, or turning on any quota source.
2. Never open, print or copy passwords, API keys, tokens, cookies or chat transcripts. Nothing here needs them.
3. Never use `sudo`. Never turn off macOS security features.
4. If a check fails, stop and explain. Do not improvise around it.

## If you cannot run commands
Say so. Then give your user **one** command at a time, tell them how to open Terminal (press Command+Space, type `Terminal`, press Return), and ask them to paste back what appears.

## Step 1 — Check the Mac
```bash
sw_vers -productVersion    # needs 14 or newer
xcode-select -p            # an error means the free Apple developer tools are missing
```
Tools missing: explain they are free, from Apple, and take a while to download. With consent run `xcode-select --install`, ask them to click "Install" in the window, and wait until they say it finished.

## Step 2 — Explain, then install
Tell them, in plain words, what installing does:
- builds the app on their own Mac and puts it in their personal Applications folder
- starts it automatically at login
- adds a small "report my status" entry to the settings of Claude Code and Antigravity, if present (the old settings file is backed up first)

After a yes, from the AgentPets folder:
```bash
./install.sh               # or: ./install.sh --no-hooks   (no settings changes; pets only show open/closed)
```

## Step 3 — Check it works
```bash
~/.local/bin/agent-pets-report --doctor
```
Ask them: "Do you see little pixel creatures at the bottom-right of your screen, and a ✦ at the top?" Then tell them: hover a pet for details, click for a card, double-click to jump to that app, drag to move.

A welcome window also opens. They can close it; you are doing the setup.

Agents already running may need to be restarted before their status shows.

## Step 4 — Choose pets
Ask which AI tools they actually use. They pick pets in the ✦ menu → 装扮 (the pet workshop: show/hide, colours, accessories). The app follows the system language (16 languages; change it under the ✦ menu → Language); in Chinese the menu item is 装扮, in English "Customize".

## Step 5 — Usage bars (optional, OFF by default)
Ask: "Do you want to see how much of your usage limit is left?" Explain each source before turning it on, and only for tools `--doctor` reports as available:

| id | What turning it on does |
|---|---|
| `claude` | every 5 minutes runs `claude -p "/usage"`, which asks Anthropic using their existing sign-in |
| `agy` | every 5 minutes runs `agy -p "/usage"`, which asks Google using their existing sign-in |
| `codex` | no network; scans Codex's local session logs for the quota numbers only |

Enable exactly what they said yes to (example: claude and codex), then restart the app:
```bash
defaults write com.agentpets.app AgentPets.quotaProviders -array claude codex
launchctl kickstart -k gui/$(id -u)/com.agentpets.app
```
Turn everything off: `defaults delete com.agentpets.app AgentPets.quotaProviders`, then restart.

Tools with no way to query (for example Muse): the tool can write its own numbers, see AGENTS.md "Quota Files". Do not estimate or invent numbers.

## Step 6 — Tell them what it can see
"It looks at which programs are running, which app is in front, and how long since you last typed or clicked. It does not record keys, take screenshots or read your chats. Task and folder names can appear on screen, so watch out when screen sharing." Details: SECURITY.md.

## Troubleshooting
| Symptom | Check |
|---|---|
| No pets | `launchctl kickstart -k gui/$(id -u)/com.agentpets.app`, then `tail -20 ~/Library/Logs/agent-pets.log` |
| Pets never change while an agent works | `--doctor` hook lines; rerun `./install.sh`; restart that agent |
| No usage bars | `~/.local/bin/agent-pets-report --refresh-quota claude` (or `agy`, `codex`) and read the message; the tool must be installed and signed in |
| Build fails | `xcode-select -p`; report the first line containing `error:` |

## Uninstall
`./uninstall.sh` from the AgentPets folder. It removes the app, the login item, the settings entries it added, and its saved data and preferences.
