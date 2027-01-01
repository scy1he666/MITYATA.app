#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
engine="${GODOT:-.tools/Godot.app/Contents/MacOS/Godot}"
if [ ! -x "$engine" ] && [ -z "${GODOT:-}" ]; then engine=godot; fi
if [ -f ".tools/home/Library/Application Support/Godot/export_templates/4.0.stable/windows_release_x86_64.exe" ]; then
    export HOME="$PWD/.tools/home"
fi
mkdir -p export/Windows
touch export/.gdignore
"$engine" --headless --path . --script res://tests/notices.gd
"$engine" --headless --path . --export-release "Windows x64" export/Windows/MITYATA.exe
test -s export/Windows/MITYATA.exe
test -s export/Windows/MITYATA.pck
cp .tools/Notices.txt export/Windows/Notices.txt
