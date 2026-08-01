#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
SOURCE="$ROOT/dist/Daily Note Window Standalone.app"
TARGET="$HOME/Applications/Daily Note Window Standalone.app"

"$ROOT/scripts/build-all.sh"
mkdir -p "$HOME/Applications"
rm -rf "$TARGET"
cp -R "$SOURCE" "$TARGET"
echo "$TARGET"
