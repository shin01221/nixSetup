"""Shared theme colors and prompt-style ANSI rendering for TUIOS dock cells.

The dock scripts mirror the Starship prompt: stepped matugen container
backgrounds, `` pixel seams between segments, and a transparent trailing
seam. Colors come from the active TUIOS theme file, using the extra `prompt`
object rendered by the Noctalia template. Older theme files without that
object fall back to a neutral palette chosen from the theme's own background.
"""

from __future__ import annotations

import json
import re
import subprocess
import unicodedata
from pathlib import Path

THEMES_DIR = Path.home() / ".config/tuios" / "themes"
HEX_RE = re.compile(r"^#[0-9a-fA-F]{6}$")
CONTROL_RE = re.compile(r"[\x00-\x1f\x7f-\x9f]")
SEAM = "\ue0c4"

# Miasma dark values, used when a theme file predates the prompt roles.
DARK_FALLBACK = {
    "bg": "#222222",
    "s0": "#4d382b",
    "s1": "#343434",
    "s2": "#2a2a2a",
    "s3": "#3e3e3e",
    "s4": "#4f3b2c",
    "t0": "#df956a",
    "t1": "#c2c2b0",
    "t3": "#c2c2b0",
    "t4": "#e09a66",
    "tide": "#bb7744",
    "seal": "#b36d43",
    "outline": "#666666",
}

# Neutral light fallback with the same role names.
LIGHT_FALLBACK = {
    "bg": "#fafaf5",
    "s0": "#f0e3d8",
    "s1": "#e8e8e0",
    "s2": "#f2f2ec",
    "s3": "#deded6",
    "s4": "#f3e0d4",
    "t0": "#7a4a2e",
    "t1": "#222222",
    "t3": "#222222",
    "t4": "#7a4a2e",
    "tide": "#9a5a2e",
    "seal": "#a94438",
    "outline": "#797974",
}

PROMPT_FIELDS = {
    "bg": "background",
    "s0": "secondary_container",
    "s1": "surface_container_high",
    "s2": "surface_container",
    "s3": "surface_container_highest",
    "s4": "tertiary_container",
    "t0": "on_secondary_container",
    "t1": "on_surface",
    "t3": "on_surface",
    "t4": "on_tertiary_container",
    "tide": "tertiary",
    "seal": "error",
    "outline": "outline",
}

BOLD_ON = "\x1b[1m"
BOLD_OFF = "\x1b[22m"
RESET_FG = "\x1b[39m"
RESET_BG = "\x1b[49m"


def _valid_hex(value: object) -> str:
    if isinstance(value, str) and HEX_RE.fullmatch(value.strip()):
        return value.strip()
    return ""


def _rgb(hexcode: str) -> tuple[int, int, int]:
    return int(hexcode[1:3], 16), int(hexcode[3:5], 16), int(hexcode[5:7], 16)


def _luminance(hexcode: str) -> float:
    def linear(channel: int) -> float:
        value = channel / 255.0
        return value / 12.92 if value <= 0.04045 else ((value + 0.055) / 1.055) ** 2.4

    r, g, b = _rgb(hexcode)
    return 0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)


def theme_file() -> Path | None:
    """Find the theme file the active TUIOS session is using."""
    theme_id = ""
    try:
        result = subprocess.run(
            ["tuios", "get-config", "appearance.theme"],
            capture_output=True,
            text=True,
            timeout=1,
        )
        theme_id = result.stdout.strip()
    except Exception:
        pass
    if theme_id:
        path = THEMES_DIR / f"{theme_id}.json"
        if path.is_file():
            return path
    candidates = sorted(
        THEMES_DIR.glob("noctalia-[0-9]*.json"),
        key=lambda path: path.stat().st_mtime,
        reverse=True,
    )
    if candidates:
        return candidates[0]
    path = THEMES_DIR / "noctalia.json"
    return path if path.is_file() else None


def roles() -> dict[str, str]:
    """Resolve prompt palette roles from the active theme file."""
    data: dict = {}
    path = theme_file()
    if path is not None:
        try:
            loaded = json.loads(path.read_text())
            if isinstance(loaded, dict):
                data = loaded
        except Exception:
            data = {}

    prompt = data.get("prompt")
    if not isinstance(prompt, dict):
        prompt = {}

    bg_hint = _valid_hex(prompt.get("background")) or _valid_hex(data.get("bg"))
    light = bool(bg_hint) and _luminance(bg_hint) > 0.5
    resolved = dict(LIGHT_FALLBACK if light else DARK_FALLBACK)
    if bg_hint:
        resolved["bg"] = bg_hint

    for key, field in PROMPT_FIELDS.items():
        value = _valid_hex(prompt.get(field))
        if value:
            resolved[key] = value

    # Keep the neutral step useful for themes written before prompt roles.
    if not prompt:
        chrome = data.get("chrome")
        if isinstance(chrome, dict):
            surface = _valid_hex(chrome.get("surface"))
            if surface:
                resolved["s2"] = surface

    return resolved


def fg(hexcode: str) -> str:
    r, g, b = _rgb(hexcode)
    return f"\x1b[38;2;{r};{g};{b}m"


def bg(hexcode: str) -> str:
    r, g, b = _rgb(hexcode)
    return f"\x1b[48;2;{r};{g};{b}m"


def ink(text: str, color: str, *, bold: bool = False) -> str:
    """Style text with a foreground and bold state; the segment owns the bg."""
    return fg(color) + (BOLD_ON if bold else BOLD_OFF) + text


def seam(previous_bg: str, next_bg: str | None) -> str:
    """A pixelated seam from the previous segment into the next one.

    `next_bg=None` ends the chain on the default (transparent) background, so
    the dock cell's trailing padding stays clear.
    """
    next_sequence = RESET_BG if next_bg is None else bg(next_bg)
    return BOLD_OFF + fg(previous_bg) + next_sequence + SEAM


def render_chain(segments: list[tuple[str, str]], base_bg: str) -> str:
    """Render prompt-style segments: seam, body, seam, body, ..., end seam."""
    parts: list[str] = []
    previous = base_bg
    for ground, body in segments:
        parts.append(seam(previous, ground))
        parts.append(bg(ground) + BOLD_OFF + body)
        previous = ground
    parts.append(seam(previous, None))
    return "".join(parts)


def clean(text: object) -> str:
    """Strip control characters so titles/session names cannot inject ANSI."""
    return CONTROL_RE.sub("", str(text or ""))


def char_width(char: str) -> int:
    if unicodedata.combining(char):
        return 0
    return 2 if unicodedata.east_asian_width(char) in ("W", "F") else 1


def display_width(text: str) -> int:
    return sum(char_width(char) for char in text)


def truncate_width(text: str, max_cells: int, ellipsis: str = "…") -> str:
    """Truncate to a rendered cell budget, adding an ellipsis when cut."""
    if max_cells <= 0:
        return ""
    if display_width(text) <= max_cells:
        return text
    marker = ellipsis if display_width(ellipsis) < max_cells else ""
    budget = max_cells - display_width(marker)
    out: list[str] = []
    used = 0
    for char in text:
        width = char_width(char)
        if used + width > budget:
            break
        out.append(char)
        used += width
    return "".join(out) + marker
