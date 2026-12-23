#!/usr/bin/env bash
set -euo pipefail

noctaliaConf="$HOME/.config/noctalia/config.toml"
# Noctalia persists runtime overrides here and merges them over the managed
# config.toml. This file may contain only overridden keys, not full widgets.
noctaliaState="$HOME/.local/state/noctalia/settings.toml"
niriOverride="$HOME/.config/niri/override.kdl"
umbrielOverride="$HOME/.config/umbriel/override.toml"

DEFAULT_WM="auto"

notify() {
    local summary="$1" body="$2"
    if command -v notify-send >/dev/null 2>&1; then
        notify-send -a "Transparency" -i "preferences-desktop-display" "$summary" "$body" || true
    elif command -v noctalia >/dev/null 2>&1; then
        noctalia msg notification-show "$summary" "$body" >/dev/null 2>&1 || true
    fi
}

detect_wm() {
    if pgrep -x niri >/dev/null 2>&1; then
        printf 'niri\n'
    elif pgrep -x umbriel >/dev/null 2>&1 ||
        pgrep -x .umbriel-wrappe >/dev/null 2>&1 ||
        pgrep -x start-umbriel >/dev/null 2>&1; then
        printf 'umbriel\n'
    elif [ -n "${NIRI_SOCKET:-}" ] && [ -S "$NIRI_SOCKET" ]; then
        printf 'niri\n'
    elif [ -n "${UMBRIEL_SOCKET:-}" ] && [ -S "$UMBRIEL_SOCKET" ]; then
        printf 'umbriel\n'
    elif [[ "${XDG_CURRENT_DESKTOP:-}" == *[Uu]mbriel* ]]; then
        printf 'umbriel\n'
    elif [[ "${XDG_CURRENT_DESKTOP:-}" == *[Nn]iri* ]]; then
        printf 'niri\n'
    else
        printf 'unknown\n'
    fi
}

# Capsule groups carry their own opacity rather than inheriting
# bar.main.capsule_opacity. Only the array can be overridden through
# config-set, so read the effective array, rewrite its opacity fields, and
# write it back.
noctalia_set_capsule_group_opacity() {
    local opacity="$1" groups
    command -v noctalia >/dev/null 2>&1 || return 0
    groups="$(noctalia msg config-get bar.main.capsule_group 2>/dev/null)" || return 0
    case "$groups" in
        \[*) ;;
        *) return 0 ;;
    esac
    groups="$(printf '%s\n' "$groups" |
        sed -E "s/(opacity[[:space:]]*=[[:space:]]*)[0-9]+(\.[0-9]+)?/\1${opacity}/g" |
        tr '\n' ' ')"
    noctalia msg config-set bar.main.capsule_group "$groups" >/dev/null 2>&1 || true
}

noctalia_set_opacity() {
    local bg="$1" capsule="$2" card="$3" blur="${4:-true}"
    command -v noctalia >/dev/null 2>&1 || return 0

    local path
    for path in \
        bar.main.background_opacity \
        bar.bottom.background_opacity \
        dock.background_opacity \
        notification.background_opacity \
        osd.background_opacity; do
        noctalia msg config-set "$path" "$bg" >/dev/null 2>&1 || true
    done

    # The main bar's palette-colored segments stay fully opaque so the bar
    # background opacity and blur can toggle without tinting the segment
    # palette roles with the wallpaper behind them.
    noctalia msg config-set bar.main.capsule_opacity "$capsule" >/dev/null 2>&1 || true
    noctalia msg config-set bar.main.compositor_blur "$blur" >/dev/null 2>&1 || true
    noctalia_set_capsule_group_opacity "$capsule"

    if [ -f "$noctaliaConf" ]; then
        local widget
        while IFS= read -r widget; do
            [ -n "$widget" ] || continue
            noctalia msg config-set "widget.${widget}.capsule_opacity" "$capsule" >/dev/null 2>&1 || true
        done < <(awk '
        /^[[:space:]]*\[widget\./ {
          name = $0
          sub(/^[[:space:]]*\[widget\./, "", name)
          sub(/\][[:space:]]*$/, "", name)
          section = name
          next
        }
        /^[[:space:]]*\[/ { section = "" }
        /^[[:space:]]*capsule_opacity[[:space:]]*=/ && section != "" {
          print section
          section = ""
        }
      ' "$noctaliaConf")
    fi

    # Desktop widget cards (e.g. media_player) keep more of their background
    # than the shell capsules so text stays readable, but still let the blur
    # through. Widget declarations can live in config.toml while settings.toml
    # only stores runtime overrides (and Noctalia may migrate widget IDs per
    # output), so scan both files and dedupe IDs.
    local widget_file widget
    local -A seen_widgets=()
    for widget_file in "$noctaliaState" "$noctaliaConf"; do
        [ -f "$widget_file" ] || continue
        while IFS= read -r widget; do
            [ -n "$widget" ] || continue
            if [ -n "${seen_widgets[$widget]:-}" ]; then
                continue
            fi
            seen_widgets[$widget]=1
            noctalia msg config-set "desktop_widgets.widget.${widget}.settings.background_opacity" "$card" >/dev/null 2>&1 || true
        done < <(awk '
        /^[[:space:]]*\[desktop_widgets\.widget\./ {
          name = $0
          sub(/^[[:space:]]*\[desktop_widgets\.widget\./, "", name)
          sub(/\.settings\][[:space:]]*$/, "", name)
          sub(/\][[:space:]]*$/, "", name)
          if (name != "" && !(name in seen)) {
            seen[name] = 1
            print name
          }
        }
      ' "$widget_file")
    done
}

ensure_umbriel_override() {
    if [ ! -f "$umbrielOverride" ]; then
        cat >"$umbrielOverride" <<'EOF'
# Writable Umbriel overrides. Not managed by Home Manager.
# transparency-toggle.sh toggles the two include entries below.
# Blur settings live here so they can be changed live.

[include.optional]
files = [
  # "~/.config/umbriel/solid.toml",
  # "~/.config/umbriel/transparency.toml",
]

[appearance.blur]
enabled = true
optimized = true
passes = 4
radius = 5
noise = 0.06
saturation = 1.8

[[window_rule]]
blur = true
EOF
        return
    fi

    if ! rg -q 'solid\.toml' "$umbrielOverride" || ! rg -q 'transparency\.toml' "$umbrielOverride"; then
        notify "Transparency" "override.toml is missing the toggle entries."
        exit 1
    fi
}

toggle_niri() {
    if rg -q '^\s*//\s*include\s+"transparency\.kdl"' "$niriOverride"; then
        sd '^\s*//\s*include\s+"transparency\.kdl".*' 'include "transparency.kdl"' "$niriOverride"
        noctalia_set_opacity 1.00 1.00 1.00 false
        notify "Transparency off" "Niri windows and shell are opaque."
    else
        sd '^\s*include\s+"transparency\.kdl".*' '// include "transparency.kdl"' "$niriOverride"
        noctalia_set_opacity 0.95 1.00 0.92 true
        notify "Transparency on" "Niri windows and shell are translucent."
    fi
}

toggle_umbriel() {
    ensure_umbriel_override

    if rg -q '^\s*"~/.config/umbriel/transparency\.toml"' "$umbrielOverride"; then
        sd '^(\s*)("~/.config/umbriel/transparency\.toml".*)' '${1}# ${2}' "$umbrielOverride"
        sd '^(\s*)#\s*("~/.config/umbriel/solid\.toml".*)' '${1}${2}' "$umbrielOverride"
        noctalia_set_opacity 1.00 1.00 1.00 false
        notify "Transparency off" "Umbriel windows and shell are opaque."
    else
        sd '^(\s*)#\s*("~/.config/umbriel/transparency\.toml".*)' '${1}${2}' "$umbrielOverride"
        sd '^(\s*)("~/.config/umbriel/solid\.toml".*)' '${1}# ${2}' "$umbrielOverride"
        noctalia_set_opacity 0.95 1.00 0.92 true
        notify "Transparency on" "Umbriel windows and shell are translucent."
    fi
}

refresh_which_key() {
    local script
    script="$(dirname "$0")/which-key.sh"
    if [ ! -x "$script" ]; then
        script="$(command -v which-key.sh || true)"
    fi
    if [ -n "$script" ]; then
        "$script" "$wm" >/dev/null 2>&1 || true
    fi
}

wm="${1:-$DEFAULT_WM}"
if [ "$wm" = "auto" ]; then
    wm="$(detect_wm)"
fi

case "$wm" in
niri) toggle_niri ;;
umbriel) toggle_umbriel ;;
*)
    notify "Transparency" "No supported compositor detected."
    exit 1
    ;;
esac

refresh_which_key
