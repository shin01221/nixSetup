#!/usr/bin/env bash

notify_error() {
    printf 'Error: %s\n' "$2" >&2
    if command -v notify-send >/dev/null 2>&1; then
        notify-send -a "Luciole" -u critical "$1" "$2" >/dev/null 2>&1 || true
    fi
}

output=$(noctalia msg wallpaper-set "$@" 2>&1)
status=$?
if [ "$status" -ne 0 ]; then
    notify_error "Wallpaper" "${output:-Failed to set wallpaper}"
    exit "$status"
fi
[ -n "$output" ] && printf '%s\n' "$output"
