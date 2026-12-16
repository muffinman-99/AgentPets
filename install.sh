#!/bin/bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"
APP_SRC="$PROJECT_DIR/build/AgentPets.app"
APP_DST="$HOME/Applications/AgentPets.app"
BIN_DIR="$HOME/.local/bin"
PLIST_DST="$HOME/Library/LaunchAgents/com.agentpets.app.plist"
LOG_PATH="$HOME/Library/Logs/agent-pets.log"
UID_NUM="$(id -u)"
SKIP_HOOKS=0

for arg in "$@"; do
  case "$arg" in
    --no-hooks) SKIP_HOOKS=1 ;;
  esac
done

if [ ! -d "$APP_SRC" ]; then
  echo "App bundle not found at $APP_SRC, compiling first..."
  "$PROJECT_DIR/build.sh"
fi

mkdir -p "$HOME/Applications" "$BIN_DIR" "$HOME/.local/share/agent-pets/status" "$HOME/Library/LaunchAgents" "$HOME/Library/Logs"

# Stop existing AgentPets (and legacy AgentDesk if present)
launchctl bootout "gui/$UID_NUM/com.agentpets.app" 2>/dev/null || true
launchctl bootout "gui/$UID_NUM/com.user.agent-desk" 2>/dev/null || true
pkill -x AgentPets 2>/dev/null || true
pkill -x AgentDesk 2>/dev/null || true

# Install .app bundle & reporter CLI
rm -rf "$APP_DST"
cp -R "$APP_SRC" "$APP_DST"
cp "$PROJECT_DIR/scripts/agent-pets-report.py" "$BIN_DIR/agent-pets-report"
chmod +x "$BIN_DIR/agent-pets-report"

# Install Claude Code & Antigravity hooks unless --no-hooks is passed
if [ "$SKIP_HOOKS" -eq 0 ]; then
  python3 "$PROJECT_DIR/scripts/install-hooks.py"
fi

# Dynamically generate LaunchAgent plist using current user's $HOME
cat > "$PLIST_DST" << EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>com.agentpets.app</string>
    <key>ProgramArguments</key>
    <array>
        <string>$APP_DST/Contents/MacOS/AgentPets</string>
    </array>
    <key>RunAtLoad</key>
    <true/>
    <key>KeepAlive</key>
    <true/>
    <key>StandardOutPath</key>
    <string>$LOG_PATH</string>
    <key>StandardErrorPath</key>
    <string>$LOG_PATH</string>
</dict>
</plist>
EOF

launchctl bootstrap "gui/$UID_NUM" "$PLIST_DST"
echo "AgentPets installed and started! Look at the bottom-right corner of your desktop & menu bar."
