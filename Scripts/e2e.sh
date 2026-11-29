#!/bin/bash
# Runs NextUp's end-to-end checks against the app installed in /Applications.
# Usage: ./Scripts/e2e.sh [screenshot-dir]
# Needs Accessibility access for the app running this script (Terminal, VS Code…).
set -euo pipefail
PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT="${1:-${TMPDIR:-/tmp}}"
BIN="$OUT/nextup-e2e-runner"
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
xcrun swiftc -O -o "$BIN" "$PROJECT_DIR/Scripts/e2e/AX.swift" "$PROJECT_DIR/Scripts/e2e/main.swift"
"$BIN" "$OUT"
