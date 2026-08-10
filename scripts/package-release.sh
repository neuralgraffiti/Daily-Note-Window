#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

VERSION="$(node -p "require('./package.json').version")"
MANIFEST_VERSION="$(node -p "require('./plugin/manifest.json').version")"
if [[ "$VERSION" != "$MANIFEST_VERSION" ]]; then
  echo "Version mismatch: package=$VERSION manifest=$MANIFEST_VERSION" >&2
  exit 1
fi

"$ROOT/scripts/build-all.sh"

OUT="$ROOT/release"
STAGE="$(mktemp -d /tmp/daily-note-window-release.XXXXXX)"
trap 'rm -rf "$STAGE"' EXIT
rm -rf "$OUT"
mkdir -p "$OUT" "$STAGE/daily-note-window-v2"

cp "$ROOT/dist/plugin/main.js" "$STAGE/daily-note-window-v2/main.js"
cp "$ROOT/dist/plugin/manifest.json" "$STAGE/daily-note-window-v2/manifest.json"
cp "$ROOT/dist/plugin/styles.css" "$STAGE/daily-note-window-v2/styles.css"

PLUGIN_ARCHIVE="$OUT/daily-note-window-plugin-$VERSION.zip"
ditto -c -k --sequesterRsrc --keepParent "$STAGE/daily-note-window-v2" "$PLUGIN_ARCHIVE"

ARCH="$(uname -m)"
APP_ARCHIVE="$OUT/Daily-Note-Window-macOS-$ARCH-$VERSION.zip"
ditto -c -k --sequesterRsrc --keepParent \
  "$ROOT/dist/Daily Note Window Standalone.app" \
  "$APP_ARCHIVE"

(
  cd "$OUT"
  shasum -a 256 "$(basename "$PLUGIN_ARCHIVE")" "$(basename "$APP_ARCHIVE")" > SHA256SUMS.txt
)

echo "$OUT"
