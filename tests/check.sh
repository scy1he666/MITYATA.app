#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
engine="${GODOT:-.tools/Godot.app/Contents/MacOS/Godot}"
if [ ! -x "$engine" ] && [ -z "${GODOT:-}" ]; then engine=godot; fi
log=$(mktemp)
trap 'rm -f "$log"' EXIT
baseline=''
for fps in 30 60 120; do
    echo "Godot --fixed-fps $fps"
    if ! "$engine" --headless --path . --script res://tests/run.gd --fixed-fps "$fps" >"$log" 2>&1 ||
        grep -Eq 'ERROR:|^FAIL |^Leaked instance:|ObjectDB instances leaked' "$log" ||
        ! grep -q '^Total checks: .*failures: 0' "$log"; then
        head -100 "$log"
        exit 1
    fi
    grep -E '^(Unit checks|Rest |Stop |Drift:|Correction:|Bumps:|LADA:|Total checks:)' "$log"
    result=$(grep -E '^(Stop |Drift:|Correction:)' "$log")
    if [ -n "$baseline" ] && [ "$result" != "$baseline" ]; then
        echo 'Results varied across render rates'
        exit 1
    fi
    baseline=$result
done

if ! "$engine" --headless --path . --script res://tests/winter.gd --fixed-fps 60 >"$log" 2>&1 ||
    grep -Eq 'ERROR:|^FAIL |^Leaked instance:|ObjectDB instances leaked' "$log" ||
    ! grep -q '^Winter checks: .*failures: 0' "$log"; then
    head -100 "$log"
    exit 1
fi
grep -E '^(Snow launch|Winter drive:|Winter checks:)' "$log"
