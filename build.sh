#!/bin/bash
set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "$0")" && pwd)"
UNIVERSAL=0
OUT_DIR="$PROJECT_DIR/build/AgentPets.app"

for arg in "$@"; do
  case "$arg" in
    --universal) UNIVERSAL=1 ;;
    *) OUT_DIR="$arg" ;;
  esac
done

CONTENTS_DIR="$OUT_DIR/Contents"
MACOS_DIR="$CONTENTS_DIR/MacOS"
mkdir -p "$MACOS_DIR"

SOURCES=(
  "$PROJECT_DIR/Sources/L10n.swift"
  "$PROJECT_DIR/Sources/Models.swift"
  "$PROJECT_DIR/Sources/ProcessMonitor.swift"
  "$PROJECT_DIR/Sources/AIHubReader.swift"
  "$PROJECT_DIR/Sources/PixelArt.swift"
  "$PROJECT_DIR/Sources/StatusEngine.swift"
  "$PROJECT_DIR/Sources/DeskView.swift"
  "$PROJECT_DIR/Sources/PetStudioView.swift"
  "$PROJECT_DIR/Sources/OnboardingView.swift"
  "$PROJECT_DIR/Sources/AgentPetsApp.swift"
)

if [ "$UNIVERSAL" -eq 1 ]; then
  echo "Compiling Universal Binary (arm64 + x86_64)..."
  swiftc -O -swift-version 5 -target arm64-apple-macosx14.0 \
    -framework AppKit -framework SwiftUI -framework Combine \
    "${SOURCES[@]}" -o "$MACOS_DIR/AgentPets-arm64"
  swiftc -O -swift-version 5 -target x86_64-apple-macosx14.0 \
    -framework AppKit -framework SwiftUI -framework Combine \
    "${SOURCES[@]}" -o "$MACOS_DIR/AgentPets-x86_64"
  lipo -create -output "$MACOS_DIR/AgentPets" "$MACOS_DIR/AgentPets-arm64" "$MACOS_DIR/AgentPets-x86_64"
  rm -f "$MACOS_DIR/AgentPets-arm64" "$MACOS_DIR/AgentPets-x86_64"
else
  echo "Compiling AgentPets.app for current architecture..."
  swiftc -O -swift-version 5 \
    -framework AppKit -framework SwiftUI -framework Combine \
    "${SOURCES[@]}" -o "$MACOS_DIR/AgentPets"
fi

mkdir -p "$CONTENTS_DIR/Resources"
cp "$PROJECT_DIR/scripts/agent-pets-report.py" "$CONTENTS_DIR/Resources/agent-pets-report.py"
mkdir -p "$CONTENTS_DIR/Resources/lang"
cp "$PROJECT_DIR"/windows/lang/*.json "$CONTENTS_DIR/Resources/lang/"
cp "$PROJECT_DIR/SETUP_FOR_AGENTS.md" "$CONTENTS_DIR/Resources/SETUP_FOR_AGENTS.md"

cat > "$CONTENTS_DIR/Info.plist" << 'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleExecutable</key>
    <string>AgentPets</string>
    <key>CFBundleIdentifier</key>
    <string>com.agentpets.app</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>AgentPets</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>1.0.0</string>
    <key>CFBundleVersion</key>
    <string>1</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
</dict>
</plist>
EOF

echo "Built successfully: $OUT_DIR"
