#!/bin/sh
cd -- "$(dirname -- "$0")" || exit 1
if [ -n "$WAYLAND_DISPLAY" ] && [ -z "$DISPLAY" ]; then
    if [ -f window-size.txt ] && read -r size <window-size.txt; then
        case "$size" in
            *[!0-9x]*|'') ;;
            *x*) set -- --resolution "$size" "$@" ;;
        esac
    fi
    set -- --display-driver wayland "$@"
fi
exec ./godot --path . --rendering-method gl_compatibility --log-file "$PWD/engine.log" "$@" >virus.log 2>&1
