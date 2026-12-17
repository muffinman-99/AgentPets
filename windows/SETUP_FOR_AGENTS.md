# Set up AgentPets on Windows for your user (instructions for AI agents)

You are an AI agent and your user wants AgentPets: small pixel pets on the desktop that show what each AI agent is doing and whether it is waiting for them.

You do the work; your user makes the choices. Do not assume a technical background, and never remark on their skill level or experience.

## How to talk to them
- Use their language. Short sentences, everyday words. No "hook", "repo", "CLI" without a plain explanation.
- One step, one question at a time. Say what you are about to do and why, then report what happened.
- Never paste long logs. Say what went wrong in one sentence and what you will do about it.

## Rules you must follow
1. Get a clear yes before: installing Python, running the installer, editing any settings file, or turning on any usage source.
2. Never open, print or copy passwords, API keys, tokens, cookies or chat transcripts. Nothing here needs them.
3. Never ask for administrator rights. Never turn off Windows security features.
4. If a check fails, stop and explain. Do not improvise around it.

## Step 1: check the PC
Windows 10 or 11, and `python --version` 3.9 or newer (from python.org, which includes tkinter).

## Step 2: explain, then install
Installing copies the app to `%LOCALAPPDATA%\AgentPets`, starts it with Windows, and adds a small "report my status"
entry to the settings of Claude Code and Antigravity if present (the old settings file is backed up first). After a yes:
```powershell
python windows\install.py               # or --no-hooks: no settings changes, pets only show open/closed
```

## Step 3: check it works
```powershell
python "$env:LOCALAPPDATA\AgentPets\agent-pets-report.py" --doctor
```
Ask: "Do you see little pixel creatures at the bottom right, and a small icon by the clock?" (It may be under the ^ arrow.)
Hover a pet for details, click for a card, double-click to jump to that app, drag to move, right-click for the menu.
Agents already running may need a restart before their status shows.

## Step 4: choose pets and language
Right-click a pet, "Customize" shows the pet workshop (show or hide, colours, accessories). "Language" has 16 languages;
the default follows Windows.

## Step 5: usage bars (optional, OFF by default)
Ask whether they want to see how much of their usage limit is left. Explain each source first:

| source | what turning it on does |
|---|---|
| Claude | every 5 minutes runs `claude -p "/usage"`, which asks Anthropic using their existing sign-in |
| Antigravity | every 5 minutes runs `agy -p "/usage"`, which asks Google using their existing sign-in |
| Codex | no network; reads only the quota numbers from Codex's local session logs |

They turn these on themselves in the Setup window (click a pet, "Turn on usage bars", or right-click a pet). Do not estimate or invent numbers.

## Step 6: tell them what it can see
"It looks at which programs are running, which window is in front, and how long since you last typed or clicked. It does
not record keys, take screenshots or send anything anywhere. For Antigravity it reads the last line of the local chat log
to know whether a tool is waiting for you. Task and folder names can appear on screen, so watch out when screen sharing."

## Troubleshooting
| Symptom | Check |
|---|---|
| No pets | run `pythonw "$env:LOCALAPPDATA\AgentPets\agent_pets.pyw"`; if nothing happens use `python` to see the error |
| Pets never change while an agent works | `--doctor` hook lines; run the installer again; restart that agent |
| No usage bars | `python ...\agent-pets-report.py --refresh-quota claude` and read the message |

## Uninstall
`python windows\install.py --remove`
