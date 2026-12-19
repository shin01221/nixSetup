#!/usr/bin/env bash

notify_error() {
    printf 'Error: %s\n' "$2" >&2
    if command -v notify-send >/dev/null 2>&1; then
        notify-send -a "Luciole" -u critical "$1" "$2" >/dev/null 2>&1 || true
    fi
}

if [ "$#" -eq 0 ]; then
    notify_error "HandBrake" "No file selected"
    exit 1
fi

command -v ghb >/dev/null 2>&1 || {
    notify_error "HandBrake" "HandBrake (ghb) not found"
    exit 1
}

if [ ! -e "$1" ]; then
    notify_error "HandBrake" "File not found: $1"
    exit 1
fi

ghb -d "$1"
status=$?
if [ "$status" -ne 0 ]; then
    notify_error "HandBrake" "Failed to open in HandBrake: $(basename "$1")"
    exit "$status"
fi
