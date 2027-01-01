#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
engine="${GODOT:-.tools/Godot.app/Contents/MacOS/Godot}"
if [ ! -x "$engine" ] && [ -z "${GODOT:-}" ]; then engine=godot; fi
if [ ! -r .tools/macos.zip ]; then
    echo 'Copy templates/macos.zip from the Godot 4.0 stable export templates archive to .tools/macos.zip' >&2
    exit 1
fi
mkdir -p export
touch export/.gdignore
bundle=export/MITYATA.app
"$engine" --headless --path . --script res://tests/notices.gd
"$engine" --headless --path . --export-release macOS "$bundle"
cp .tools/Notices.txt "$bundle/Contents/Resources/Notices.txt"
codesign --force --sign - --timestamp=none "$bundle"
codesign --verify --deep --strict --verbose=2 "$bundle"
