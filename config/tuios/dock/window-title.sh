#!/bin/sh
# Right dock cell: focused window title in a prompt-style crest segment.
# Collapsed to 20 cells unless click-to-expand armed it for this window
# (see window-title-toggle.sh): then the full title shows, still bounded so
# the cell stays within its configured max-width.
FLAG="${XDG_CACHE_HOME:-$HOME/.cache}/tuios/window-title-full"
export TITLE_FLAG="$FLAG"
DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
export DOCK_DIR="$DIR"

tuios list-windows --json 2>/dev/null | python3 -c '
import json, os, sys
sys.path.insert(0, os.environ["DOCK_DIR"])
import dock_theme as t

try:
    d = json.load(sys.stdin)
except Exception:
    raise SystemExit

flag = os.environ.get("TITLE_FLAG", "")
want = ""
try:
    with open(flag) as f:
        want = f.read().strip()
except OSError:
    pass

for w in d.get("windows", []):
    if not w.get("focused"):
        continue
    title = t.clean(w.get("display_name") or w.get("title") or "")
    wid = str(w.get("id") or w.get("window_id") or "")
    if want and wid and want == wid:
        # Expanded: seams, icon and padding take 6 cells of the 60 max-width.
        title = t.truncate_width(title, 54)
    else:
        title = t.truncate_width(title, 20)
    if not title:
        raise SystemExit
    r = t.roles()
    segments = [(r["s3"], t.ink(f" 󰖯 {title} ", r["t3"]))]
    print(t.render_chain(segments, r["bg"]))
    break
'
