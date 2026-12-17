#!/bin/bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"
UID_NUM="$(id -u)"

echo "Stopping AgentPets..."
launchctl bootout "gui/$UID_NUM/com.agentpets.app" 2>/dev/null || true
pkill -x AgentPets 2>/dev/null || true

echo "Removing app, LaunchAgent, and CLI..."
rm -rf "$HOME/Applications/AgentPets.app"
rm -f "$HOME/Library/LaunchAgents/com.agentpets.app.plist"
rm -f "$HOME/.local/bin/agent-pets-report"

echo "Removing saved status, usage numbers and preferences..."
rm -rf "$HOME/.local/share/agent-pets"
rm -f "$HOME/Library/Logs/agent-pets.log"
defaults delete com.agentpets.app 2>/dev/null || true

echo "Removing AgentPets hooks..."
python3 "$PROJECT_DIR/scripts/install-hooks.py" --remove || true

echo "AgentPets uninstalled cleanly."
