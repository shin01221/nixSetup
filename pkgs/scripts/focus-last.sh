#!/usr/bin/env bash
# Toggle to the previously focused window, including hidden scratchpad windows.
# `umbriel windows --json` is ordered most-recently-focused first, and
# `window-focus <id>` reveals a hidden scratchpad when the target lives in one.
set -euo pipefail

current_json="$(umbriel focused-window --json 2>/dev/null || true)"
current_id="$(printf '%s' "$current_json" | jq -r '.id // empty' 2>/dev/null || true)"
current_parent="$(printf '%s' "$current_json" | jq -r '.parent // empty' 2>/dev/null || true)"

target="$(
  umbriel windows --json 2>/dev/null | jq -r \
    --arg current "$current_id" \
    --arg parent "$current_parent" '
      [ .[]
        | select(.minimized == false)
        | select(.parent == "")
        | select(.id != $current and .id != $parent)
      ][0].id // empty
    '
)"

[ -n "$target" ] && umbriel msg window-focus "$target"
