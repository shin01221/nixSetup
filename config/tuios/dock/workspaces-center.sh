#!/bin/sh
# Center dock cell: workspaces as a prompt-style stepped strip.
# Occupied workspaces show Roman numerals, empty ones a middle dot, and the
# current workspace steps up onto tertiary_container with a pixel seam.
DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
export DOCK_DIR="$DIR"

tuios list-workspaces --json 2>/dev/null | python3 -c '
import json, os, sys
sys.path.insert(0, os.environ["DOCK_DIR"])
import dock_theme as t

try:
    d = json.load(sys.stdin)
except Exception:
    raise SystemExit

cur = d.get("current_workspace", 1)
counts = {w.get("workspace"): w.get("window_count", 0) for w in d.get("workspaces", [])}
ROMAN = {1: "I", 2: "II", 3: "III", 4: "IV", 5: "V",
         6: "VI", 7: "VII", 8: "VIII", 9: "IX"}
r = t.roles()


def token(i):
    num = ROMAN.get(i, str(i))
    if counts.get(i, 0) > 0:
        return t.ink(num, r["t1"])
    return t.ink("\u00b7", r["outline"])


before = [token(i) for i in range(1, 10) if i < cur]
after = [token(i) for i in range(1, 10) if i > cur]
segments = []
if before:
    segments.append((r["s1"], " " + " ".join(before) + " "))
if 1 <= cur <= 9:
    num = ROMAN.get(cur, str(cur))
    segments.append((r["s4"], t.ink(f" {num} ", r["t4"], bold=True)))
if after:
    segments.append((r["s1"], " " + " ".join(after) + " "))
if not segments:
    raise SystemExit
print(t.render_chain(segments, r["bg"]))
'
