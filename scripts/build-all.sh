#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

npm run check
swift test
"$ROOT/scripts/build-icon.sh"
"$ROOT/scripts/package-app.sh"
