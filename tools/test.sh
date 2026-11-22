#!/usr/bin/env bash
# Runs one GUT test directory headless with simulated (not wall-clock) physics time.
set -euo pipefail
cd "$(dirname "$0")/.."
dir="${1:-res://tests}"
# Import refreshes the class_name cache so newly added scripts resolve.
if ! import_out=$(godot --headless --import 2>&1); then
	echo "$import_out"
	echo "tools/test.sh: 'godot --headless --import' failed, see output above." >&2
	exit 1
fi
out=$(mktemp)
trap 'rm -f "$out"' EXIT
godot --headless --fixed-fps 60 -s addons/gut/gut_cmdln.gd -gdir="$dir" -ginclude_subdirs -gexit 2>&1 | tee "$out"
# GUT 9.7.1 has no option for this: it skips a script that fails to parse and still reports a pass.
if grep -q 'Failed to load script' "$out"; then
	echo "tools/test.sh: test script failed to load, run is not valid:" >&2
	grep 'Failed to load script' "$out" >&2
	exit 1
fi
