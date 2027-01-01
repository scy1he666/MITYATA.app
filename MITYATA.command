#!/bin/zsh
set -eu
cd "${0:A:h}"
for engine in "$PWD/.tools/Godot.app/Contents/MacOS/Godot" /Applications/Godot.app/Contents/MacOS/Godot "${commands[godot]:-}"; do
  if [[ -x "$engine" && -f "$engine" ]]; then
    exec "$engine" --path "$PWD" "$@"
  fi
done
print -u2 "Godot 4 не найден. Откройте project.godot в Godot 4.0."
exit 1
