#!/usr/bin/env bash

notify_error() {
    printf 'Error: %s\n' "$2" >&2
    if command -v notify-send >/dev/null 2>&1; then
        notify-send -a "Luciole" -u critical "$1" "$2" >/dev/null 2>&1 || true
    fi
}

output=$(magick.sh --resize-height --replace "$@" 90 2>&1)
status=$?
if [ "$status" -ne 0 ]; then
    notify_error "Resize image" "${output:-Failed to resize image(s)}"
    exit "$status"
fi
[ -n "$output" ] && printf '%s\n' "$output"
