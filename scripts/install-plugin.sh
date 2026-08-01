#!/usr/bin/env bash
set -euo pipefail

if [[ $# -ne 1 ]]; then
  echo "Usage: $0 <vault-path>" >&2
  exit 2
fi

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
VAULT="$1"
CONFIG="$VAULT/.obsidian"
TARGET="$CONFIG/plugins/daily-note-window-v2"
ENABLED="$CONFIG/community-plugins.json"

test -d "$CONFIG"
npm --prefix "$ROOT" run build
mkdir -p "$TARGET"
cp "$ROOT/dist/plugin/main.js" "$ROOT/dist/plugin/manifest.json" "$ROOT/dist/plugin/styles.css" "$TARGET/"

if [[ -f "$ENABLED" ]]; then
  cp "$ENABLED" "$ENABLED.daily-note-window-v2.backup"
fi

node - "$ENABLED" <<'NODE'
const fs = require("node:fs");
const file = process.argv[2];
const value = fs.existsSync(file) ? JSON.parse(fs.readFileSync(file, "utf8")) : [];
if (!Array.isArray(value)) throw new Error("community-plugins.json must contain an array");
if (!value.includes("daily-note-window-v2")) value.push("daily-note-window-v2");
fs.writeFileSync(file, `${JSON.stringify(value, null, 2)}\n`);
NODE

echo "$TARGET"
