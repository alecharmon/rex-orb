#!/usr/bin/env bash
# RexOrb build + install script.
#   ./build.sh [--arch arm64|x86_64|universal] [--install] [--zip] [--uninstall] [--version] [--help]
# Env: MACOS_MIN (default 14.0), VERSION_FILE (default DIR/VERSION).
set -euo pipefail

DIR="$(cd "$(dirname "$0")" && pwd)"
VERSION_FILE="${VERSION_FILE:-$DIR/VERSION}"
VERSION="$(tr -d ' \t\n' < "$VERSION_FILE" 2>/dev/null || echo "0.2.0")"
APP="$DIR/RexOrb.app"
DIST="$DIR/dist"

ARCH="host"
INSTALL=0
MAKEZIP=0

usage() {
  cat <<EOF
RexOrb $VERSION — build script

Usage: ./build.sh [options]

  --arch arm64|x86_64|universal  Build arch (default: host arch via 'uname -m')
  --install                      Copy built RexOrb.app to /Applications
  --zip                          Zip built app to dist/RexOrb-<version>-<arch>.zip + .sha256
  --uninstall                    Remove /Applications/RexOrb.app (does not touch config)
  --version                      Print version and exit
  --help                         Print this help and exit

Env:
  MACOS_MIN      Minimum macOS version (default 14.0)
  VERSION_FILE   Path to VERSION file (default ./VERSION)

Examples:
  ./build.sh
  ./build.sh --arch universal --zip
  ./build.sh --install
  MACOS_MIN=14.0 ./build.sh --arch arm64 --install
EOF
}

die() { echo "error: $*" >&2; exit 1; }

while [[ $# -gt 0 ]]; do
  case "$1" in
    --arch) ARCH="${2:-}"; shift 2 ;;
    --arch=*) ARCH="${1#--arch=}"; shift ;;
    --install) INSTALL=1; shift ;;
    --zip) MAKEZIP=1; shift ;;
    --uninstall) rm -rf "/Applications/RexOrb.app"; echo "Uninstalled: /Applications/RexOrb.app (config kept at ~/.config/rex/orb.json)"; exit 0 ;;
    --version) echo "$VERSION"; exit 0 ;;
    --help|-h) usage; exit 0 ;;
    *) die "unknown flag: $1 (see --help)" ;;
  esac
done

case "$ARCH" in
  host)
    case "$(uname -m)" in
      arm64) ARCH="arm64" ;;
      x86_64) ARCH="x86_64" ;;
      *) die "cannot detect arch from '$(uname -m)'; pass --arch explicitly" ;;
    esac
    ;;
  arm64|x86_64|universal) ;;
  *) die "--arch must be arm64, x86_64, or universal" ;;
esac

command -v swiftc >/dev/null 2>&1 || die "swiftc not found — install Xcode Command Line Tools: xcode-select --install"
if [[ "$ARCH" == "universal" ]]; then
  command -v lipo >/dev/null 2>&1 || die "lipo not found (Xcode CLT required for --arch universal)"
fi
command -v codesign >/dev/null 2>&1 || die "codesign not found (Xcode CLT required)"

MACOS_MIN="${MACOS_MIN:-14.0}"
SRC="$DIR/Sources/RexOrb/main.swift"
[[ -f "$SRC" ]] || die "missing source: $SRC"

echo "Building RexOrb $VERSION (arch=$ARCH, macos>=$MACOS_MIN)..."

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

cat > "$APP/Contents/Info.plist" <<EOF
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
  <string>$VERSION</string>
  <key>CFBundleVersion</key>
  <string>$VERSION</string>
  <key>LSUIElement</key>
  <true/>
  <key>NSHighResolutionCapable</key>
  <true/>
</dict>
</plist>
EOF

build_one() {
  local arch="$1" out="$2"
  echo "Compiling ($arch)..."
  swiftc -O -target "${arch}-apple-macos${MACOS_MIN}" \
    "$SRC" \
    -framework Cocoa -framework SwiftUI -framework CoreGraphics -framework Carbon \
    -o "$out"
}

BIN="$APP/Contents/MacOS/RexOrb"
if [[ "$ARCH" == "universal" ]]; then
  TMPDIR_BIN="$(mktemp -d)"
  trap 'rm -rf "$TMPDIR_BIN"' EXIT
  build_one arm64 "$TMPDIR_BIN/RexOrb-arm64"
  build_one x86_64 "$TMPDIR_BIN/RexOrb-x86_64"
  lipo -create "$TMPDIR_BIN/RexOrb-arm64" "$TMPDIR_BIN/RexOrb-x86_64" -output "$BIN"
  rm -rf "$TMPDIR_BIN"
  trap - EXIT
  echo "Universal binary: $(lipo -archs "$BIN")"
else
  build_one "$ARCH" "$BIN"
fi

# Ad-hoc sign so the app is not rejected as an unsigned bundle. Releases are not
# notarized yet, so Homebrew still clears the download's quarantine flag.
codesign --force --deep --sign - "$APP" 2>/dev/null \
  && echo "Signed (ad-hoc)." \
  || echo "warning: ad-hoc codesign failed — app is unsigned" >&2

echo "Built: $APP"

if [[ $INSTALL -eq 1 ]]; then
  rm -rf "/Applications/RexOrb.app"
  cp -R "$APP" "/Applications/RexOrb.app"
  echo "Installed: /Applications/RexOrb.app"
  echo "If macOS quarantines the app, run: xattr -dr com.apple.quarantine /Applications/RexOrb.app"
fi

if [[ $MAKEZIP -eq 1 ]]; then
  mkdir -p "$DIST"
  ZIP="$DIST/rex-orb-${VERSION}-${ARCH}.zip"
  (cd "$DIR" && ditto -c -k --sequesterRsrc --keepParent "RexOrb.app" "$ZIP")
  (cd "$DIST" && shasum -a 256 "$(basename "$ZIP")" > "$(basename "$ZIP").sha256")
  echo "Zipped: $ZIP"
  cat "$DIST/$(basename "$ZIP").sha256"
fi
