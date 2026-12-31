#!/bin/sh
cd -- "$(dirname -- "$0")" || exit 1
if [ -n "$WAYLAND_DISPLAY" ] && [ -z "$DISPLAY" ]; then
    set -- --display-driver wayland "$@"
fi
exec ./godot --path . --rendering-method gl_compatibility --log-file "$PWD/launcher.log" "$@"
