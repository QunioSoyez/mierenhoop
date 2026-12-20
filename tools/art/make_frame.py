"""Frame and scenery for Mierenhoop (art/SPEC.md §5), in the five grays.

    python tools/art/make_frame.py <output root>

Writes <root>/art/frame/frame.png (256x176) and scenery.png (232x48), unless
they're listed in art/hand_edited.txt.
"""
import os
import sys

import numpy as np

import pixel as px

W, H = 256, 176
NOTCH, NOTCH_H = 12, 10
GLASS = (12, 10, 232, 144)  # x, y, w, h
SCN_W, SCN_H = 232, 48

# 5x7 capitals for the base lettering (SPEC §5.4). '#' = raised.
FONT = {
    "M": ["#...#", "##.##", "#.#.#", "#.#.#", "#...#", "#...#", "#...#"],
    "I": ["#####", "..#..", "..#..", "..#..", "..#..", "..#..", "#####"],
    "E": ["#####", "#....", "#....", "####.", "#....", "#....", "#####"],
    "R": ["####.", "#...#", "#...#", "####.", "#.#..", "#..#.", "#...#"],
    "N": ["#...#", "##..#", "#.#.#", "#.#.#", "#..##", "#...#", "#...#"],
    "H": ["#...#", "#...#", "#...#", "#####", "#...#", "#...#", "#...#"],
    "O": [".###.", "#...#", "#...#", "#...#", "#...#", "#...#", ".###."],
    "P": ["####.", "#...#", "#...#", "####.", "#....", "#....", "#...."],
}


# --- frame -------------------------------------------------------------------

def frame():
    g = px.blank(W, H)
    gx, gy, gw, gh = GLASS
    post = [1, 2, 3, 4, 4, 3, 3, 2, 2, 2, 1, 0]  # across a side post, light from the left

    # Side posts, from the top bar down to the base.
    for y in range(NOTCH_H, gy + gh):
        for i, s in enumerate(post):
            g[y, i] = s
            g[y, W - NOTCH + i] = s
    # Post caps at the top (rounded ends under the corner notches).
    for i in range(NOTCH):
        g[NOTCH_H, i] = min(4, post[i] + 1)
        g[NOTCH_H, W - NOTCH + i] = min(4, post[i] + 1)
    # Molded rings: three grooves near the top and near the bottom, one in the middle.
    for ring_y in (18, 21, 24, 82, 136, 139, 142):
        for x0 in (0, W - NOTCH):
            for i, s in enumerate(post):
                g[ring_y, x0 + i] = 0 if i in (0, NOTCH - 1) else max(0, s - 2)
                g[ring_y + 1, x0 + i] = min(4, s + 1)

    # Top bar: a lid rounded top to bottom.
    bar = [3, 4, 3, 2, 2, 2, 2, 1, 1, 0]
    for y, s in enumerate(bar):
        for x in range(NOTCH, W - NOTCH):
            g[y, x] = s
    for y in range(1, NOTCH_H - 1):  # ends of the lid
        g[y, NOTCH] = min(4, bar[y] + 1)
        g[y, W - NOTCH - 1] = max(0, bar[y] - 1)
    # Raised grip in the middle of the lid, with ribs near its ends.
    grip = np.zeros((6, 72), dtype=bool)
    grip[:, :] = True
    grip[0, 0] = grip[0, -1] = grip[-1, 0] = grip[-1, -1] = False
    gg = px.emboss(grip, light=3, top=4, shadow=0, base=3)
    for rx in (4, 6, 8, 63, 65, 67):
        for yy in range(1, 5):
            gg[yy, rx] = 1
    px.paste(g, gg, (W - 72) // 2, 2)

    # Base: a front plate (full width) on a foot (between the notches).
    plate = {154: 0, 155: 4, 156: 3, 164: 1, 165: 0}
    for y in range(gy + gh, H - NOTCH_H):
        s = plate.get(y, 2)
        for x in range(W):
            g[y, x] = s
    for y in range(155, 165):  # plate ends
        g[y, 0] = 3
        g[y, W - 1] = 1
    foot = {166: 0, 167: 1, 168: 3, 169: 4, 174: 1, 175: 0}
    for y in range(H - NOTCH_H, H):
        s = foot.get(y, 2)
        for x in range(NOTCH, W - NOTCH):
            g[y, x] = s
    for y in range(167, 175):  # foot ends
        g[y, NOTCH] = 3
        g[y, W - NOTCH - 1] = 1
    # Rib grooves on the foot, like a molded stand.
    for x0 in (20, 24, 28, W - 21, W - 25, W - 29):
        for y in range(170, 174):
            g[y, x0] = 1
            g[y, x0 + 1] = 3

    # MIERENHOOP in raised letters on the plate.
    word = "MIERENHOOP"
    tw = len(word) * 6 - 1
    x = (W - tw) // 2
    ty = 157
    for ch in word:
        rows = FONT[ch]
        for yy, row in enumerate(rows):
            for xx, c in enumerate(row):
                if c != "#":
                    continue
                g[ty + yy, x + xx] = 4
                # Shadow below and to the right, where it isn't another letter pixel.
                for dx, dy in ((1, 1), (0, 1)):
                    sx, sy = x + xx + dx, ty + yy + dy
                    below = rows[yy + dy][xx + dx] if yy + dy < 7 and xx + dx < 5 else "."
                    if below != "#" and g[sy, sx] == 2:
                        g[sy, sx] = 1
        x += 6
    return g


# --- scenery -----------------------------------------------------------------

def _mask(w, h):
    return np.zeros((h, w), dtype=bool)


def _ellipse(m, cx, cy, rx, ry):
    h, w = m.shape
    for y in range(h):
        for x in range(w):
            if ((x + 0.5 - cx) / rx) ** 2 + ((y + 0.5 - cy) / ry) ** 2 <= 1.0:
                m[y, x] = True


def _layer(g, mask, **kw):
    """Embosses a shape and draws it over what's already there."""
    e = px.emboss(mask, **kw)
    g[e >= 0] = e[e >= 0]
    return e


def scenery():
    g = px.blank(SCN_W, SCN_H)
    ground = SCN_H - 1  # bottom row stands on the soil line

    # Far hill on the right (behind the oak), rising from the middle.
    hill = _mask(SCN_W, SCN_H)
    for x in range(SCN_W):
        t = (x - 120) / 112.0
        top = ground - (int(round(12 * np.sin(np.clip(t, 0, 1) * np.pi * 0.85))) if t > 0 else 0)
        top -= 2 + int(round(1.5 * np.sin(x / 9.0)))  # gentle roll everywhere
        hill[top:, x] = True
    _layer(g, hill, light=3, top=3, shadow=1, base=1)

    # Big oak on the hill.
    oak = _mask(SCN_W, SCN_H)
    for cx, cy, rx, ry in ((196, 16, 15, 9), (184, 20, 9, 7), (209, 20, 9, 7), (196, 9, 9, 6),
                           (188, 12, 7, 5), (204, 12, 7, 5)):
        _ellipse(oak, cx, cy, rx, ry)
    trunk = _mask(SCN_W, SCN_H)
    trunk[24:40, 194:199] = True
    trunk[38:40, 192:201] = True
    _layer(g, trunk, light=2, top=2, shadow=0, base=1)
    leaves = _layer(g, oak, light=3, top=4, shadow=1, base=2)
    # Leaf clumps: a few pressed curves inside the canopy.
    for x0, y0 in ((186, 15), (197, 12), (205, 17), (192, 21), (200, 7)):
        px.groove(g, [(x0, y0), (x0 + 1, y0 + 1), (x0 + 2, y0 + 1), (x0 + 3, y0)])
    # Branch out to the right with a tire swing.
    for x, y in px.line(204, 24, 213, 24):
        g[y, x] = 1
    for y in range(25, 33):
        g[y, 212] = 0
    tire = _mask(SCN_W, SCN_H)
    _ellipse(tire, 212.5, 35.5, 2.6, 3.1)
    hole = _mask(SCN_W, SCN_H)
    _ellipse(hole, 212.5, 35.5, 1.1, 1.6)
    tire &= ~hole
    _layer(g, tire, light=2, top=3, shadow=0, base=1)

    # Gambrel-roof barn, seen from the gable end: a steep lower roof, a
    # shallow upper roof, a hay door in the gable and a big X door below.
    bx, bw = 26, 32
    barn = _mask(SCN_W, SCN_H)
    eave = ground - 12
    barn[eave:ground + 1, bx:bx + bw] = True
    insets = [-1, 0, 1, 2, 3, 6, 9, 12, 15]  # per row above the eave
    for i, inset in enumerate(insets):
        barn[eave - 1 - i, bx + inset:bx + bw - inset] = True
    _layer(g, barn)
    knee = eave - 5
    roof = g[eave - 10:eave, bx - 1:bx + bw + 1]  # roof a shade lighter than the walls
    roof[roof == 2] = 3
    for x in range(bx + insets[5], bx + bw - insets[5]):
        if g[knee - 1, x] == 3:
            g[knee - 1, x] = 2  # knee line, where the steep and shallow slopes meet
    for x in range(bx, bx + bw):  # trim under the roof
        g[eave, x] = 1
    # Hay door in the gable.
    hx = bx + bw // 2 - 3
    g[knee - 2:knee + 4, hx:hx + 6] = 1
    g[knee - 1:knee + 3, hx + 1:hx + 5] = 2
    g[knee - 1:knee + 3, hx + 3] = 1
    # Big door with one X across it, in a frame.
    dw, dh = 14, 9
    dx0, dy0 = bx + (bw - dw) // 2, ground - dh + 1
    g[dy0:ground + 1, dx0:dx0 + dw] = 1
    g[dy0 + 1:ground + 1, dx0 + 1:dx0 + dw - 1] = 2
    for x, y in px.line(dx0 + 1, dy0 + 1, dx0 + dw - 2, ground):
        g[y, x] = 3
    for x, y in px.line(dx0 + dw - 2, dy0 + 1, dx0 + 1, ground):
        g[y, x] = 3
    # Board lines on the walls beside the door.
    for x in list(range(bx + 3, dx0 - 1, 3)) + list(range(dx0 + dw + 2, bx + bw - 1, 3)):
        for y in range(eave + 2, ground):
            if g[y, x] == 2:
                g[y, x] = 1

    # Round silo beside the barn, with a dome and a rooster weathervane.
    sx, sw = bx + bw + 4, 10
    silo = _mask(SCN_W, SCN_H)
    silo[ground - 24:ground + 1, sx:sx + sw] = True
    _ellipse(silo, sx + sw / 2.0, ground - 24, sw / 2.0, 4)
    e = px.emboss(silo, light=3, top=4, shadow=1, base=2)
    # Round body: brighter on the left third.
    for y in range(ground - 23, ground + 1):
        e[y, sx + 1:sx + 4] = np.where(e[y, sx + 1:sx + 4] == 2, 3, e[y, sx + 1:sx + 4])
    g[e >= 0] = e[e >= 0]
    for y in range(ground - 21, ground, 4):  # hoops
        for x in range(sx, sx + sw):
            g[y, x] = 1
    vane = ground - 30
    for y in range(vane + 1, ground - 27):
        g[y, sx + 5] = 0
    for (x, y) in ((sx + 4, vane), (sx + 5, vane), (sx + 6, vane), (sx + 3, vane + 1),
                   (sx + 7, vane - 1), (sx + 7, vane - 2), (sx + 8, vane - 1), (sx + 3, vane - 1)):
        g[y, x] = 0  # tiny rooster: body, tail, head and comb
    for x in range(sx + 2, sx + 9):
        g[vane + 2, x] = 1  # the arrow

    # Split-rail fence across the front, stopping at the buildings and the oak.
    for x in range(0, SCN_W):
        if bx - 2 <= x <= sx + sw + 1 or 182 <= x <= 210:
            continue
        for ry in (ground - 4, ground - 2):
            if g[ry, x] in (-1, 1, 3) or g[ry, x] == 2:
                g[ry, x] = 3 if ry == ground - 4 else 2
        if x % 9 == 4:
            for y in range(ground - 6, ground + 1):
                g[y, x] = 4 if y == ground - 6 else 3
            g[ground - 5:ground + 1, x + 1] = 1

    # Two haystacks and a little tractor.
    for cx in (96, 106):
        hay = _mask(SCN_W, SCN_H)
        _ellipse(hay, cx, ground + 1, 5, 7)
        _layer(g, hay)
        px.groove(g, [(cx - 3, ground - 3), (cx - 2, ground - 4), (cx - 1, ground - 4), (cx, ground - 4),
                      (cx + 1, ground - 4), (cx + 2, ground - 3)])
    # Little tractor facing right: big back wheel, small front wheel, low hood,
    # seat and steering wheel over the back wheel, exhaust stack on the hood.
    tx = 120
    tr = _mask(SCN_W, SCN_H)
    tr[ground - 6:ground - 2, tx + 4:tx + 17] = True  # hood and frame
    tr[ground - 7, tx + 6:tx + 16] = True
    tr[ground - 11:ground - 6, tx + 1:tx + 4] = True  # seat back
    tr[ground - 7:ground - 5, tx + 1:tx + 7] = True  # fender
    _layer(g, tr)
    for x, y in px.line(tx + 6, ground - 8, tx + 8, ground - 11):  # steering column
        g[y, x] = 0
    for x in range(tx + 7, tx + 11):
        g[ground - 11, x] = 1
    for y in range(ground - 12, ground - 7):  # exhaust
        g[y, tx + 14] = 0
    for x in range(tx + 8, tx + 16, 2):  # grille slots on the hood
        g[ground - 5, x] = 1
    for cx, cy, r, rr in ((tx + 4.0, ground - 3.5, 4.5, 1.4), (tx + 15.0, ground - 1.5, 2.2, 0.7)):
        wheel = _mask(SCN_W, SCN_H)
        _ellipse(wheel, cx, cy, r, r)
        _layer(g, wheel, light=2, top=2, shadow=0, base=1)
        hub = _mask(SCN_W, SCN_H)
        _ellipse(hub, cx, cy, rr, rr)
        g[hub] = 3

    # A few clouds of grass along the ground line in front of everything.
    for x in range(SCN_W):
        if (x * 7) % 11 < 3 and g[ground - 1, x] >= 0:
            g[ground - 1, x] = 3
    return g


def main(root):
    for rel, fn in (("art/frame/frame.png", frame), ("art/frame/scenery.png", scenery)):
        if px.skip(root, rel):
            print("skip (hand edited):", rel)
            continue
        out = os.path.join(root, rel)
        px.save_shades(fn(), out)
        print("wrote", out)


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else ".")
