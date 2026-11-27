#!/usr/bin/env bash
# Builds "Desktop Cat.app" into ./build
# Usage: scripts/build-app.sh            (Apple Silicon)
#        UNIVERSAL=1 scripts/build-app.sh (Apple Silicon + Intel)
set -euo pipefail
cd "$(dirname "$0")/.."

APP="build/Desktop Cat.app"
ARCH_FLAGS=(--arch arm64)
if [[ "${UNIVERSAL:-0}" == "1" ]]; then ARCH_FLAGS=(--arch arm64 --arch x86_64); fi

echo "==> Compiling"
swift build -c release "${ARCH_FLAGS[@]}"
BIN="$(swift build -c release "${ARCH_FLAGS[@]}" --show-bin-path)/DesktopCat"

echo "==> Assembling app bundle"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/DesktopCat"
cp Support/Info.plist "$APP/Contents/Info.plist"

echo "==> Making app icon from the cat itself"
TMP="$(mktemp -d)"
if "$BIN" --snapshot "$TMP/shots" >/dev/null 2>&1 && [[ -f "$TMP/shots/1-idle.png" ]]; then
  ICONSET="$TMP/AppIcon.iconset"; mkdir -p "$ICONSET"
  BASE="$TMP/base.png"
  cp "$TMP/shots/1-idle.png" "$BASE"
  H=$(sips -g pixelHeight "$BASE" | awk '/pixelHeight/{print $2}')
  sips --padToHeightWidth "$H" "$H" "$BASE" >/dev/null
  for s in 16 32 128 256 512; do
    sips -z $s $s "$BASE" --out "$ICONSET/icon_${s}x${s}.png" >/dev/null
    sips -z $((s*2)) $((s*2)) "$BASE" --out "$ICONSET/icon_${s}x${s}@2x.png" >/dev/null
  done
  iconutil -c icns "$ICONSET" -o "$APP/Contents/Resources/AppIcon.icns" || echo "   (icon skipped)"
else
  echo "   (icon skipped)"
fi
rm -rf "$TMP"

echo "==> Signing (ad-hoc)"
codesign --force --deep --sign - "$APP"

echo "Done: $APP"
