#!/bin/sh
cd -- "$(dirname -- "$0")" || exit 1
if [ -n "$WAYLAND_DISPLAY" ] && [ -z "$DISPLAY" ]; then
    set -- --display-driver wayland "$@"
fi
exec ./godot --path . --xr-mode on --rendering-method mobile --rendering-driver vulkan --log-file "$PWD/vr-engine.log" "$@" -- --vr >vr.log 2>&1
