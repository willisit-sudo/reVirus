#!/bin/sh
set -eu
cd -- "$(dirname -- "$0")"
chmod +x godot/godot
python3 tools/setup.py "$@"
exec sh godot/Play.sh
