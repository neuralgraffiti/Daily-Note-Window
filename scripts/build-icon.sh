#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
MASTER="$ROOT/Assets/AppIcon/AppIcon-1024.png"
CATALOG="$ROOT/.build/AppIcon.xcassets"
ICONSET="$CATALOG/AppIcon.appiconset"
OUTPUT="$ROOT/.build/AppIconCompiled"

rm -rf "$CATALOG" "$OUTPUT"
mkdir -p "$ICONSET" "$OUTPUT"
cp "$ROOT/Assets/AppIcon/Contents.json" "$ICONSET/Contents.json"

make_icon() {
  local size="$1"
  local output="$2"
  sips -z "$size" "$size" "$MASTER" --out "$ICONSET/$output" >/dev/null
}

make_icon 16 icon_16x16.png
make_icon 32 icon_16x16@2x.png
make_icon 32 icon_32x32.png
make_icon 64 icon_32x32@2x.png
make_icon 128 icon_128x128.png
make_icon 256 icon_128x128@2x.png
make_icon 256 icon_256x256.png
make_icon 512 icon_256x256@2x.png
make_icon 512 icon_512x512.png
make_icon 1024 icon_512x512@2x.png

xcrun actool \
  --compile "$OUTPUT" \
  --platform macosx \
  --minimum-deployment-target 14.0 \
  --app-icon AppIcon \
  --output-partial-info-plist "$ROOT/.build/AppIconInfo.plist" \
  "$CATALOG"

test -f "$OUTPUT/AppIcon.icns"
test -f "$OUTPUT/Assets.car"
