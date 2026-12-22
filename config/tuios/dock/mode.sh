#!/bin/sh
# Left dock cell: current TUIOS mode in the prompt's stepped style.
# Icons match the built-in mode pill: terminal, window restore, tiling grid,
# and keyboard while the leader is armed. The mode itself is client-side, so
# this polls GetSessionInfo; the daemon's session-info reports "unknown".
DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
export DOCK_DIR="$DIR"

python3 -c '
import json, os, subprocess, sys
sys.path.insert(0, os.environ["DOCK_DIR"])
import dock_theme as t

try:
    result = subprocess.run(
        ["tuios", "run-command", "--json", "GetSessionInfo"],
        capture_output=True,
        text=True,
        timeout=2,
    )
    info = json.loads(result.stdout)
except Exception:
    raise SystemExit
if not isinstance(info, dict) or info.get("success") is False:
    raise SystemExit

ICON_TERMINAL = "\uf120"
ICON_WINDOW = "\uf2d2"
ICON_TILING = "\uf00a"
ICON_PREFIX = "\uf11c"

mode = str(info.get("mode") or "")
if info.get("prefix_active"):
    icon, name = ICON_PREFIX, "prefix"
elif mode == "terminal":
    icon, name = ICON_TERMINAL, "terminal"
elif mode == "window_management":
    icon, name = ICON_WINDOW, "window"
else:
    icon = ICON_TERMINAL
    name = t.clean(mode.replace("_", " ")) or "mode"

r = t.roles()
segments = [(r["s0"], t.ink(f" {icon} {name} ", r["t0"], bold=True))]
if info.get("tiling_enabled"):
    layout = t.clean(str(info.get("layout_mode") or "")) or "tiling"
    segments.append((r["s1"], t.ink(f" {ICON_TILING} {layout} ", r["t1"])))
print(t.render_chain(segments, r["bg"]))
'
