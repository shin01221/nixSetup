#!/bin/sh
# Left dock cell: prompt-style repo and session segments.
# The focused pane's git repo replaces the old 死Shin identity segment: it
# wears the Starship git icon and tertiary_container style, and disappears
# outside a repository. The TUIOS session follows on surface_container_high.
DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
export DOCK_DIR="$DIR"

python3 -c '
import json, os, subprocess, sys
from pathlib import Path
sys.path.insert(0, os.environ["DOCK_DIR"])
import dock_theme as t

ICON_GIT = "\uf419"
ICON_SESSION = "\U000f018d"


def query(args):
    try:
        result = subprocess.run(
            ["tuios", *args], capture_output=True, text=True, timeout=2
        )
        return json.loads(result.stdout)
    except Exception:
        return {}


def repo_name(path):
    if not path:
        return ""
    try:
        p = Path(path).expanduser()
        if not p.is_dir():
            return ""
        p = p.resolve(strict=True)
    except (OSError, RuntimeError):
        return ""
    for d in (p, *p.parents):
        try:
            if (d / ".git").exists():
                return t.clean(d.name or "/")
        except OSError:
            return ""
    return ""


session = query(["session-info", "--json"])
windows = query(["list-windows", "--json"])

name = t.truncate_width(t.clean(session.get("session_name") or ""), 16)

cwd = ""
for w in windows.get("windows", []):
    if w.get("focused"):
        cwd = str(w.get("cwd") or "")
        break
repo = t.truncate_width(repo_name(cwd), 12)

r = t.roles()
segments = []
if repo:
    segments.append((r["s4"], t.ink(f" {ICON_GIT} {repo} ", r["t4"], bold=True)))
if name:
    segments.append((r["s1"], t.ink(f" {ICON_SESSION} {name} ", r["t1"], bold=True)))
if not segments:
    raise SystemExit
print(t.render_chain(segments, r["bg"]))
'
