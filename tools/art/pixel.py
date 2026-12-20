"""Shared helpers for the Mierenhoop art scripts (art/SPEC.md).

Tinted art is handled as 2D numpy arrays of shade numbers: -1 = see-through,
0-4 = the five grays (SPEC §3.1). Saving turns them into exact gray pixels, so
every pixel is alpha 0 or 255 and the shader can map it to a ramp.
"""
import colorsys
import json
import os

import numpy as np
from PIL import Image

# SPEC §3.1: shade n is this gray. The shader maps them back to 0-4.
GRAYS = [0x20, 0x50, 0x80, 0xB0, 0xE0]

# SPEC §3.2 preset base colors (shade 2 of each ramp).
FRAME_COLORS = {
    "green": "#2f9a4e", "red": "#c8352c", "blue": "#2f6fc4", "yellow": "#e8c22a",
    "purple": "#7a46b0", "black": "#3a3a3e", "white": "#d8d8d4",
}
ANT_COLORS = {
    "reddish_brown": "#7a3018", "black": "#3a3434", "red": "#b42a1c",
    "gold": "#c08a1e", "blue": "#2a4a9a", "purple": "#5e2e8a",
}

# SPEC §3.3 fixed colors (never tinted).
FIXED = [
    ("soil_0", "#d9b77c"), ("soil_1", "#d4b075"), ("soil_2", "#dfbf86"), ("soil_3", "#cfaa6e"),
    ("soil_speck", "#b08a55"),
    ("open_0", "#6b4a2b"), ("open_1", "#664628"), ("wall", "#57391f"),
    ("mound_0", "#c9a066"), ("mound_1", "#c39a60"), ("mound_2", "#cea76d"),
    ("sky", "#bfe3f2"), ("sky_low", "#d6eef7"),
    ("crumb", "#f0d060"), ("crumb_sh", "#c8a040"), ("scrap", "#5c5a2a"),
    ("egg", "#ffffff"), ("egg_sh", "#e2dccc"), ("larva", "#f2e6c4"), ("larva_sh", "#d8c89c"),
    ("larva_gut", "#8a5a30"),
    ("wing", "#dfe8ef"), ("wing_edge", "#b4c4d2"),
    ("lamp", "#ffd84a"), ("lamp_glow", "#ffb020"),
]
HEX = dict(FIXED)


def rgb(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


def hexs(c):
    return "#%02x%02x%02x" % tuple(int(v) for v in c)


# --- ramps -----------------------------------------------------------------

# Lightness of shades 0..4 relative to the base (shade 2): darker shades scale
# the base lightness down, lighter ones move it toward white.
_DARK = [0.38, 0.68]
_LIGHT = [0.34, 0.66]
_HUE_SHIFT = 0.035  # of a full turn (about 13 degrees) at the far shades


def _toward(h, target, amount):
    """Moves hue h (0..1) toward target by amount along the short way round."""
    d = ((target - h + 0.5) % 1.0) - 0.5
    step = max(-amount, min(amount, d))
    return (h + step) % 1.0


def ramp(base_hex):
    """Five shades from one base color (SPEC §3.2). Darker shades lean toward
    blue-purple, lighter ones toward yellow; grays (no saturation) just get
    darker and lighter. The game builds custom-hex ramps the same way."""
    r, g, b = (v / 255.0 for v in rgb(base_hex))
    h, l, s = colorsys.rgb_to_hls(r, g, b)
    out = []
    for i in range(5):
        if i < 2:
            k = _DARK[i]
            li = l * k
            hi = _toward(h, 0.72, _HUE_SHIFT * (2 - i) / 2) if s > 0.05 else h
            si = min(1.0, s * (1.0 + 0.15 * (2 - i)))
        elif i == 2:
            li, hi, si = l, h, s
        else:
            k = _LIGHT[i - 3]
            li = l + (1.0 - l) * k
            hi = _toward(h, 0.15, _HUE_SHIFT * (i - 2) / 2) if s > 0.05 else h
            si = s * (1.0 - 0.2 * (i - 2))
        rr, gg, bb = colorsys.hls_to_rgb(hi, li, si)
        out.append(hexs((round(rr * 255), round(gg * 255), round(bb * 255))))
    return out


def all_ramps():
    return {
        "frame": {k: ramp(v) for k, v in FRAME_COLORS.items()},
        "ants": {k: ramp(v) for k, v in ANT_COLORS.items()},
    }


def write_ramps(path):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", newline="\n") as f:
        json.dump(all_ramps(), f, indent=2)
        f.write("\n")


def write_gpl(path):
    lines = ["GIMP Palette", "Name: Mierenhoop", "Columns: 5", "#"]
    for i, v in enumerate(GRAYS):
        lines.append(f"{v:3d} {v:3d} {v:3d}\tshade_{i} (tinted)")
    for n, h in FIXED:
        r, g, b = rgb(h)
        lines.append(f"{r:3d} {g:3d} {b:3d}\t{n}")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with open(path, "w", newline="\n") as f:
        f.write("\n".join(lines) + "\n")


# --- shade grids -------------------------------------------------------------

def blank(w, h):
    return np.full((h, w), -1, dtype=int)


def paste(dst, src, x, y):
    """Draws src onto dst at (x, y); see-through pixels are skipped."""
    h, w = src.shape
    H, W = dst.shape
    for yy in range(h):
        for xx in range(w):
            v = src[yy, xx]
            if v >= 0 and 0 <= y + yy < H and 0 <= x + xx < W:
                dst[y + yy, x + xx] = v


def emboss(mask, light=3, top=4, shadow=1, base=2):
    """Molded-plastic shading for a filled shape (bool mask): light from the
    top-left. Top edge `top`, left edge `light`, right and bottom edges
    `shadow`, the rest `base`. Returns a shade grid (-1 outside)."""
    h, w = mask.shape
    g = np.where(mask, base, -1)

    def empty(y, x):
        return not (0 <= y < h and 0 <= x < w) or not mask[y, x]

    for y in range(h):
        for x in range(w):
            if not mask[y, x]:
                continue
            if empty(y + 1, x) or empty(y, x + 1):
                g[y, x] = shadow
            elif empty(y - 1, x):
                g[y, x] = top
            elif empty(y, x - 1):
                g[y, x] = light
    return g


def groove(g, pts):
    """A molded line pressed into the plastic: each point gets shade 1, and
    the pixel below it shade 3 if that's plain base (a lit lower lip)."""
    h, w = g.shape
    for x, y in pts:
        if 0 <= y < h and 0 <= x < w and g[y, x] >= 0:
            g[y, x] = 1
    for x, y in pts:
        if 0 <= y + 1 < h and 0 <= x < w and g[y + 1, x] == 2 and (x, y + 1) not in pts:
            g[y + 1, x] = 3


def line(x0, y0, x1, y1):
    """Pixel points on a straight line (Bresenham)."""
    pts = []
    dx, dy = abs(x1 - x0), -abs(y1 - y0)
    sx, sy = (1 if x0 < x1 else -1), (1 if y0 < y1 else -1)
    err = dx + dy
    while True:
        pts.append((x0, y0))
        if x0 == x1 and y0 == y1:
            return pts
        e2 = 2 * err
        if e2 >= dy:
            err += dy
            x0 += sx
        if e2 <= dx:
            err += dx
            y0 += sy


# --- images ------------------------------------------------------------------

def to_gray_rgba(g):
    """Shade grid -> RGBA array of the exact SPEC grays."""
    h, w = g.shape
    out = np.zeros((h, w, 4), dtype=np.uint8)
    for i, v in enumerate(GRAYS):
        m = g == i
        out[m] = (v, v, v, 255)
    return out


def tint(g, ramp_hexes):
    """Shade grid -> RGBA in a ramp's colors (what the shader does in game)."""
    h, w = g.shape
    out = np.zeros((h, w, 4), dtype=np.uint8)
    for i, hx in enumerate(ramp_hexes):
        out[g == i] = (*rgb(hx), 255)
    return out


def save_rgba(arr, path):
    os.makedirs(os.path.dirname(path) or ".", exist_ok=True)
    Image.fromarray(arr, "RGBA").save(path)


def save_shades(g, path):
    save_rgba(to_gray_rgba(g), path)


def skip(out_root, rel):
    """True if Michael has hand-edited this file (art/hand_edited.txt), so a
    script must not overwrite it."""
    p = os.path.join(out_root, "art", "hand_edited.txt")
    if not os.path.exists(p):
        return False
    with open(p) as f:
        listed = {ln.strip().replace("\\", "/") for ln in f if ln.strip() and not ln.startswith("#")}
    return rel.replace("\\", "/") in listed
