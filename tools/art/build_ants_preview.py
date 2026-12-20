"""Review mockups for the ant sprites (art/SPEC.md §4, Phase 3 step 4).

    python tools/art/build_ants_preview.py <output root> <preview folder> [ant ...]

Reads <root>/art/ants/*.png and ants.json (run make_ants.py first) and writes,
for each ant (default: all in ants.json), into the preview folder:
  <ant>_closeup.png      every animation, side and diagonal, big, on tunnel and sand
  <ant>_directions.png   the walk in all 8 directions, big
  <ant>_animated.gif     every animation playing at its real speed, big
  <ant>_scene_<k>x.png   a small piece of farm at true size, shown at 2x/3x/4x
  <ant>_scene_<k>x.gif   the same, with ants walking, carrying and digging
Colors: the reddish brown ant ramp, as the game starts.
"""
import json
import os
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFont

import pixel as px

RAMP = px.ramp(px.ANT_COLORS["reddish_brown"])
TICK_MS = 40  # GIF frame time; each animation frame lasts a whole number of ticks

# SPEC §4.2: facing -> (view, turn). Turn: 0 none, 1 = 90 degrees left, -1 = 90 right.
DIRS = {
    "right": ("side", 0, False), "left": ("side", 0, True),
    "up": ("side", 1, False), "down": ("side", -1, False),
    "up_right": ("diag", 0, False), "up_left": ("diag", 0, True),
    "down_right": ("diag", -1, False), "down_left": ("diag", -1, True),
}
ORDER = ["right", "down_right", "down", "down_left", "left", "up_left", "up", "up_right"]


def load(root):
    with open(os.path.join(root, "art/ants/ants.json")) as f:
        meta = json.load(f)
    sheets = {}
    for ant in meta:
        for view in ("side", "diag"):
            p = os.path.join(root, f"art/ants/{ant}_{view}.png")
            if os.path.exists(p):
                arr = np.array(Image.open(p).convert("RGBA"))
                g = np.full(arr.shape[:2], -1, dtype=int)
                for i, v in enumerate(px.GRAYS):
                    g[(arr[..., 3] > 0) & (arr[..., 0] == v) & (arr[..., 1] == v)] = i
                rgba = arr.copy()
                sheets[(ant, view)] = (g, rgba)
    return meta, sheets


def frame(meta, sheets, ant, view, anim, i):
    """RGBA of one frame, tinted (grays) and fixed colors kept."""
    m = meta[ant]
    n = m["frame"]
    rows = list(m["anims"])
    if view == "diag" and anim not in m.get("diag", rows):
        view = "side"
    if view == "diag":
        rows = m["diag"]
    r = rows.index(anim)
    g, rgba = sheets[(ant, view)]
    sub_g = g[r * n:(r + 1) * n, i * n:(i + 1) * n]
    out = rgba[r * n:(r + 1) * n, i * n:(i + 1) * n].copy()
    t = px.tint(sub_g, RAMP)
    out[sub_g >= 0] = t[sub_g >= 0]
    return out


def turn(img, rot, flip):
    if rot:
        img = np.rot90(img, rot)
    if flip:
        img = np.fliplr(img)
    return img


def turn_point(p, n, rot, flip):
    x, y = p
    if rot == 1:  # 90 degrees left (counter-clockwise)
        x, y = y, n - 1 - x
    elif rot == -1:
        x, y = n - 1 - y, x
    if flip:
        x = n - 1 - x
    return x, y


def directed(meta, sheets, ant, anim, i, facing):
    view, rot, flip = DIRS[facing]
    if anim in ("dead", "fly"):
        view, rot = "side", 0
        flip = facing in ("left", "up_left", "down_left")
    return turn(frame(meta, sheets, ant, view, anim, i), rot, flip)


def mouth(meta, ant, facing):
    m = meta[ant]
    view, rot, flip = DIRS[facing]
    p = m["mouth"] if view == "side" else m["mouth_diag"]
    return turn_point(p, m["frame"], rot, flip)


def over(dst, src, x, y):
    h, w = src.shape[:2]
    H, W = dst.shape[:2]
    x0, y0 = max(0, x), max(0, y)
    x1, y1 = min(W, x + w), min(H, y + h)
    if x0 >= x1 or y0 >= y1:
        return
    s = src[y0 - y:y1 - y, x0 - x:x1 - x]
    a = s[..., 3] > 0
    d = dst[y0:y1, x0:x1]
    d[a] = s[a]


def up(img, k):
    return np.repeat(np.repeat(img, k, axis=0), k, axis=1)


def fill(h, w, name):
    img = np.zeros((h, w, 4), np.uint8)
    img[...] = (*px.rgb(px.HEX[name]), 255)
    return img


def font():
    try:
        return ImageFont.truetype("DejaVuSans.ttf", 14)
    except OSError:
        return ImageFont.load_default()


def label(img, text, x, y, color=(235, 235, 235)):
    im = Image.fromarray(img)
    ImageDraw.Draw(im).text((x, y), text, fill=color, font=font())
    return np.array(im)


BG = (30, 30, 34, 255)


# --- close-up sheet -----------------------------------------------------------

def closeup(meta, sheets, ant, k=12):
    m = meta[ant]
    n = m["frame"]
    anims = list(m["anims"])
    cols = max(v[0] for v in m["anims"].values())
    cell = n * k + 4
    lw = 70
    block = lw + cols * cell + 20
    W = 2 * block + 20
    H = 40 + len(anims) * (cell * 2 + 8)
    img = np.zeros((H, W, 4), np.uint8)
    img[...] = BG
    for b, view in enumerate(("side", "diag")):
        x0 = 10 + b * block
        img = label(img, "side view (facing right)" if view == "side" else "diagonal (facing up-right)", x0, 8)
        for r, anim in enumerate(anims):
            y0 = 36 + r * (cell * 2 + 8)
            has = view == "side" or anim in m.get("diag", anims)
            img = label(img, anim, x0, y0 + cell - 10)
            if not has:
                img = label(img, "(side only)", x0 + lw, y0 + cell - 10, (150, 150, 150))
                continue
            for i in range(m["anims"][anim][0]):
                f = frame(meta, sheets, ant, view, anim, i)
                for j, bg in enumerate(("open_0", "soil_0")):
                    t = fill(n, n, bg)
                    over(t, f, 0, 0)
                    big = up(t, k)
                    yy = y0 + j * cell
                    xx = x0 + lw + i * cell
                    img[yy:yy + n * k, xx:xx + n * k] = big
    return img


def directions(meta, sheets, ant, k=12):
    n = meta[ant]["frame"]
    cell = n * k + 6
    W = 10 + len(ORDER) * cell
    H = 30 + 2 * cell + 10
    img = np.zeros((H, W, 4), np.uint8)
    img[...] = BG
    for i, d in enumerate(ORDER):
        x = 10 + i * cell
        img = label(img, d.replace("_", "-"), x, 6)
        second = "carry" if "carry" in meta[ant]["anims"] else "greet"
        for j, (anim, bg) in enumerate((("walk", "open_0"), (second, "soil_0"))):
            t = fill(n, n, bg)
            over(t, directed(meta, sheets, ant, anim, 0, d), 0, 0)
            if anim == "carry":
                mx, my = mouth(meta, ant, d)
                t[my, mx] = (*px.rgb(px.HEX["crumb"]), 255)
            img[28 + j * cell:28 + j * cell + n * k, x:x + n * k] = up(t, k)
    return img


def animated(meta, sheets, ant, k=10, seconds=3.0):
    m = meta[ant]
    n = m["frame"]
    anims = list(m["anims"])
    cell = n * k + 6
    lw = 70
    W = 10 + lw + 2 * cell + 10
    H = 30 + len(anims) * cell
    base = np.zeros((H, W, 4), np.uint8)
    base[...] = BG
    base = label(base, "side", 10 + lw, 6)
    base = label(base, "diagonal", 10 + lw + cell, 6)
    for r, anim in enumerate(anims):
        base = label(base, anim, 10, 30 + r * cell + n * k // 2 - 8)
    out = []
    ticks = int(seconds * 1000 / TICK_MS)
    for t in range(ticks):
        img = base.copy()
        for r, anim in enumerate(anims):
            count, fps = m["anims"][anim]
            i = 0 if fps == 0 else int(t * TICK_MS / 1000.0 * fps) % count
            for c, view in enumerate(("side", "diag")):
                if view == "diag" and anim not in m.get("diag", anims):
                    continue
                tile = fill(n, n, "open_0")
                over(tile, frame(meta, sheets, ant, view, anim, i), 0, 0)
                y = 30 + r * cell
                x = 10 + lw + c * cell
                img[y:y + n * k, x:x + n * k] = up(tile, k)
        out.append(Image.fromarray(img[..., :3]))
    return out


# --- true-size scene ------------------------------------------------------------

SW, SH = 128, 74
SURFACE = 24  # first soil row; the sky is above


def scene_base():
    """Sky, sand and a few tunnels: a horizontal one, a shaft and two slopes."""
    img = fill(SH, SW, "sky")
    img[:SURFACE, :] = (*px.rgb(px.HEX["sky_low"]), 255)
    img[:SURFACE - 8, :] = (*px.rgb(px.HEX["sky"]), 255)
    opn = np.zeros((SH, SW), bool)
    T = SURFACE + 26
    opn[T:T + 4, 6:122] = True         # horizontal tunnel
    opn[SURFACE:T + 4, 10:14] = True   # shaft from the surface
    for i in range(26):                # slope down-right from the surface
        opn[SURFACE + i:SURFACE + i + 4, 40 + i:44 + i] = True
    for i in range(26):                # slope down-left
        opn[SURFACE + i:SURFACE + i + 4, 110 - i:114 - i] = True
    opn[T + 8:T + 17, 64:84] = True    # a chamber below
    opn[T + 4:T + 8, 70:74] = True
    below = opn[SURFACE:, :]
    for y in range(SURFACE, SH):
        for x in range(SW):
            col = _soil(below, x, y - SURFACE)
            img[y, x] = (*px.rgb(col), 255)
    return img, opn


def _soil(opn, x, y):
    import build_preview as bp
    h, w = opn.shape
    bp.SOIL_W, bp.SOIL_H = w, h
    return bp.soil_color(opn, x, y)


def scene_ants(meta, items):
    """Each walker: (anim, path points, speed cells/s, carried item)."""
    s = 0  # walker y is in soil cells: -0.5 = on the surface
    return [
        ("walk", [(2, s - 0.5), (60, s - 0.5)], 5, None),            # on the surface
        ("carry", [(126, s - 0.5), (70, s - 0.5)], 5, "crumb"),
        ("walk", [(12, s + 1), (12, 27.5)], 5, None),               # down the shaft
        ("carry", [(12, 27.5), (12, s + 1)], 5, "pellet"),          # up the shaft
        ("walk", [(42, s + 1.5), (66, s + 25.5)], 5, None),         # down-right slope
        ("carry", [(66, s + 25.5), (42, s + 1.5)], 5, "egg"),       # up-left slope
        ("walk", [(112, s + 1.5), (88, s + 25.5)], 5, None),        # down-left slope
        ("carry", [(88, s + 25.5), (112, s + 1.5)], 5, "larva"),    # up-right slope
        ("carry", [(20, 27.5), (118, 27.5)], 5, "body"),            # a body to the waste corner
        ("carry", [(118, 27.5), (20, 27.5)], 5, "crumb"),
    ]


def facing_of(dx, dy):
    """8 slices, as the game picks them (SPEC §4.2). y grows downward."""
    import math
    a = math.degrees(math.atan2(-dy, dx)) % 360  # 0 = right, 90 = up
    names = ["right", "up_right", "up", "up_left", "left", "down_left", "down", "down_right"]
    return names[int(((a + 22.5) % 360) // 45)]


def _anim_frame(meta, sheets, ant, anim, sec, face, offset=0):
    count, fps = meta[ant]["anims"][anim]
    i = 0 if fps == 0 else int(sec * fps + offset) % count
    return directed(meta, sheets, ant, anim, i, face)


def _along(pts, sec, speed, offset=0.0):
    """Position and facing on a path walked back and forth at `speed`."""
    segs = list(zip(pts, pts[1:]))
    lens = [((x1 - x0) ** 2 + (y1 - y0) ** 2) ** 0.5 for (x0, y0), (x1, y1) in segs]
    total = sum(lens)
    d = (sec * speed + offset) % total
    for ((x0, y0), (x1, y1)), ln in zip(segs, lens):
        if d <= ln:
            t = d / ln
            return x0 + (x1 - x0) * t, y0 + (y1 - y0) * t, facing_of(x1 - x0, y1 - y0)
        d -= ln
    (x0, y0), (x1, y1) = segs[-1]
    return x1, y1, facing_of(x1 - x0, y1 - y0)


def _loop(cx, cy, rx, ry, steps=24):
    import math
    return [(cx + rx * math.cos(2 * math.pi * k / steps), cy + ry * math.sin(2 * math.pi * k / steps))
            for k in range(steps + 1)]


def scene_frames(meta, sheets, items, ticks):
    base, _ = scene_base()
    walkers = scene_ants(meta, items)
    m = meta["worker"]
    n = m["frame"]
    has_q, has_d = "queen" in meta, "drone" in meta
    frames = []
    for t in range(ticks):
        img = base.copy()
        sec = t * TICK_MS / 1000.0
        # bodies lying in the waste corner (right end of the surface)
        if has_d:
            _place(img, directed(meta, sheets, "worker", "dead", 0, "right"), 116, -0.5, n, m["feet"], "right")
            dm = meta["drone"]
            _place(img, directed(meta, sheets, "drone", "dead", 0, "left"), 123, -0.5, dm["frame"], dm["feet"], "left")
        for anim, x, y, face in (("dig", 119, 27.5, "right"), ("work", 76, 40.5, "left"),
                                 ("idle", 30, -0.5, "right"), ("work", 68, 40.5, "right")):
            f = _anim_frame(meta, sheets, "worker", anim, sec, face)
            _place(img, f, x, y, n, m["feet"], face)
        for k, (anim, pts, speed, item) in enumerate(walkers):
            x, y, face = _along(pts, sec, speed, k * 7)
            f = _anim_frame(meta, sheets, "worker", anim, sec, face, k).copy()
            if item == "body" and has_d:
                body = directed(meta, sheets, "worker", "dead", 0, "right")
                body = body[np.any(body[..., 3] > 0, axis=1)]
                f = _with_item(f, body[:, :7], mouth(meta, "worker", face), n)
            elif item:
                f = _with_item(f, items[item], mouth(meta, "worker", face), n)
            _place(img, f, x, y, n, m["feet"], face)
        if has_q:  # the queen pacing slowly in the chamber
            q = meta["queen"]
            x, y, face = _along([(70, 40.5), (80, 40.5), (70, 40.5)], sec, 2.5)
            _place(img, _anim_frame(meta, sheets, "queen", "walk", sec * 0.5, face), x, y,
                    q["frame"], q["feet"], face)
        if has_d:  # one drone flying loops in the sky, one walking on the surface
            d = meta["drone"]
            x, y, face = _along(_loop(64, -14, 26, 6), sec, 8)
            fl = "left" if face in ("left", "up_left", "down_left") else "right"
            _place(img, _anim_frame(meta, sheets, "drone", "fly", sec, fl), x, y, d["frame"], d["feet"], "air")
            x, y, face = _along([(80, -0.5), (100, -0.5), (80, -0.5)], sec, 5)
            _place(img, _anim_frame(meta, sheets, "drone", "walk", sec, face), x, y, d["frame"], d["feet"], face)
        frames.append(img)
    return frames


def _with_item(f, item, mp, n):
    """Draws the carried item with its bottom-left pixel on the mouth point,
    on a canvas with room around the frame (items can poke out)."""
    pad = 3
    c = np.zeros((n + 2 * pad, n + 2 * pad, 4), np.uint8)
    over(c, f, pad, pad)
    h = item.shape[0]
    over(c, item, pad + mp[0], pad + mp[1] - h + 1)
    return c


def _place(img, f, x, y, n, feet, face):
    """Frame centre on (x, y) in cells; on the surface, sideways ants stand
    with their feet row on the last sky row."""
    pad = (f.shape[0] - n) // 2
    cx, cy = x, y + SURFACE
    if y < 0 and face in ("left", "right"):
        top = SURFACE - 1 - feet - pad
    else:
        top = int(round(cy - f.shape[0] / 2.0))
    left = int(round(cx - f.shape[1] / 2.0))
    over(img, f, left, top)


def items_of(root):
    arr = np.array(Image.open(os.path.join(root, "art/items/items.png")).convert("RGBA"))
    sizes = {"pellet": (0, 2, 2), "crumb": (1, 1, 1), "egg": (3, 2, 1), "larva": (4, 3, 2)}
    out = {}
    for nm, (i, w, h) in sizes.items():
        out[nm] = arr[0:h, i * 4:i * 4 + w]
    return out


def main(root, out, only=None):
    os.makedirs(out, exist_ok=True)
    meta, sheets = load(root)
    for ant in (only or list(meta)):
        Image.fromarray(closeup(meta, sheets, ant)).save(os.path.join(out, f"{ant}_closeup.png"))
        Image.fromarray(directions(meta, sheets, ant)).save(os.path.join(out, f"{ant}_directions.png"))
        g = animated(meta, sheets, ant)
        g[0].save(os.path.join(out, f"{ant}_animated.gif"), save_all=True, append_images=g[1:],
                  duration=TICK_MS, loop=0)
    if only is None or "worker" in only:
        items = items_of(root)
        sf = scene_frames(meta, sheets, items, int(6000 / TICK_MS))
        for k, name in ((2, "small"), (3, "medium"), (4, "large")):
            Image.fromarray(up(sf[0], k)).save(os.path.join(out, f"worker_scene_{name}_{k}x.png"))
            gif = [Image.fromarray(up(f, k)[..., :3]) for f in sf]
            gif[0].save(os.path.join(out, f"worker_scene_{name}_{k}x.gif"), save_all=True,
                        append_images=gif[1:], duration=TICK_MS, loop=0)
    print("ant previews in", out)


if __name__ == "__main__":
    if len(sys.argv) < 3:
        sys.exit(__doc__)
    main(sys.argv[1], sys.argv[2], sys.argv[3:] or None)
