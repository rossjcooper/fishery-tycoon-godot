#!/usr/bin/env bash
# Runs the web game's sim and the Godot sim side by side and compares every day.
# Usage: tools/parity/run_parity.sh <path to web index.html> [policy] [years] [stock seed]
# Needs node, python3 and godot (set GODOT=/path/to/godot if it isn't on your PATH).
set -euo pipefail
cd "$(dirname "$0")/../.."
WEB_INDEX="$1"; POLICY="${2:-tend}"; YEARS="${3:-2}"; SEED="${4:-1}"
GODOT="${GODOT:-godot}"
OUT="$(mktemp -d)"
node tools/parity/web_snapshot.js "$WEB_INDEX" "$POLICY" "$YEARS" "$SEED" > "$OUT/web.jsonl"
"$GODOT" --headless --script res://tools/parity/parity_snapshot.gd -- "$POLICY" "$YEARS" "$SEED" 2>/dev/null > "$OUT/godot.jsonl"
echo -n "$POLICY, $YEARS years, seed $SEED: "
python3 tools/parity/compare.py "$OUT/web.jsonl" "$OUT/godot.jsonl"
