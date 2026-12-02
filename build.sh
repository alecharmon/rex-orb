#!/usr/bin/env bash
set -euo pipefail

DIR="$(cd "$(dirname "$0")" && pwd)"
APP="$DIR/RexOrb.app"
BIN="$APP/Contents/MacOS/RexOrb"

mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

cat > "$APP/Contents/Info.plist" << 'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleExecutable</key>
  <string>RexOrb</string>
  <key>CFBundleIdentifier</key>
  <string>com.alecharmon.rex-orb</string>
  <key>CFBundleName</key>
  <string>RexOrb</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>CFBundleShortVersionString</key>
  <string>0.1.1</string>
  <key>LSUIElement</key>
  <true/>
  <key>NSHighResolutionCapable</key>
  <true/>
</dict>
</plist>
EOF

echo "Compiling RexOrb..."
swiftc -O -target arm64-apple-macos14.0 \
  "$DIR/Sources/RexOrb/main.swift" \
  -framework Cocoa -framework SwiftUI -framework CoreGraphics -framework Carbon \
  -o "$BIN"

# Ad-hoc sign, so Gatekeeper does not reject the unsigned bundle on first launch.
codesign --force --deep --sign - "$APP" >/dev/null 2>&1 || \
  echo "warning: ad-hoc codesign failed; the app may be blocked on first launch"

echo "Built: $APP"

if [[ "${1:-}" == "--install" ]]; then
  rm -rf "/Applications/RexOrb.app"
  cp -R "$APP" "/Applications/RexOrb.app"
  echo "Installed: /Applications/RexOrb.app"
fi
