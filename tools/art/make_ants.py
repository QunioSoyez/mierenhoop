"""Ant sprites for Mierenhoop (art/SPEC.md §4), in the five grays (tinted).

    python tools/art/make_ants.py <output root>

Writes <root>/art/ants/<ant>_side.png and <ant>_diag.png (one row per
animation, frames left to right, square frames) and <root>/art/ants/ants.json.

Each frame is drawn below as text, one string per pixel row:
'.' = see-through, '0'-'4' = gray shade 0 (darkest) to 4 (lightest).
`side` faces right with legs down; `diag` faces up-right with legs down-right
(SPEC §4.2). The code turns and mirrors these for the other six directions.
"""
import json
import os
import sys

import numpy as np

import pixel as px

# --- worker: 6x3 body in an 8x8 frame ------------------------------------------
# Side view: gaster (rear) cols 1-3 rows 3-5, waist col 4, thorax col 5, head
# col 6, antenna up-forward, feet on row 6. Mouth (where carried things go) is
# col 7 row 3 with the head raised (carry).

_W_FEET = {  # side view, row 6: which columns have a foot
    "stand": [3, 5, 7], "a": [3, 5, 7], "pass1": [4, 6], "b": [2, 5, 6], "pass2": [4, 7],
}


def _w_side(head="mid", antenna="up", feet="stand", leg=None, jaw=False):
    """Builds one side-view worker frame from parts."""
    g = [list("........") for _ in range(8)]

    def put(x, y, s):
        g[y][x] = s

    # gaster, waist, thorax
    put(1, 3, "3"); put(2, 3, "3"); put(3, 3, "2")
    put(1, 4, "2"); put(2, 4, "2"); put(3, 4, "1")
    put(2, 5, "0"); put(3, 5, "0")
    put(4, 4, "0")
    put(5, 3, "1"); put(5, 4, "0")
    # head: mid (rows 3-4), up (rows 2-3, carrying), down (rows 4-5, digging)
    hy = {"mid": 3, "up": 2, "down": 4}[head]
    put(6, hy, "3"); put(6, hy + 1, "1")
    # antenna from the top of the head
    ax, ay = {"up": (7, hy - 1), "fwd": (7, hy), "low": (7, hy + 1), "back": (6, hy - 1)}[antenna]
    if 0 <= ay < 8:
        put(ax, ay, "0")
    if jaw:  # open jaws: a dark pixel under the mouth
        put(7, hy + 1, "0")
    for x in _W_FEET[feet]:
        put(x, 6, "0")
    if leg:  # a raised front leg (cleaning)
        put(leg[0], leg[1], "0")
    return ["".join(r) for r in g]


WORKER_SIDE = {
    "idle": [_w_side()],
    "walk": [_w_side(feet=f) for f in ("a", "pass1", "b", "pass2")],
    "carry": [_w_side(head="up", antenna="back", feet=f, jaw=True) for f in ("a", "pass1", "b", "pass2")],
    "dig": [_w_side(head="down", antenna="up", jaw=True), _w_side(head="down", antenna="fwd")],
    "work": [_w_side(), _w_side(head="down", antenna="fwd")],
    "greet": [_w_side(antenna="fwd"), _w_side(antenna="up")],
    "clean": [_w_side(), _w_side(antenna="low", feet="pass1", leg=(7, 5)),
              _w_side(antenna="low", feet="pass1", leg=(7, 4)), _w_side(antenna="fwd", feet="pass1", leg=(7, 5))],
}

# Diagonal view (up-right): gaster bottom-left, head top-right, legs down-right.
_D_BODY = [(3, 3, "1"), (2, 4, "2"), (3, 4, "0"), (1, 5, "3"), (2, 5, "2"), (3, 5, "0"),
           (1, 6, "2"), (2, 6, "0")]
# head pixels, antenna spots and jaw spot for each head position
_D_HEAD = {
    "mid": ([(5, 2, "3"), (4, 3, "3"), (5, 3, "1")],
            {"up": (6, 1), "fwd": (6, 2), "low": (6, 3), "back": (5, 1)}, (6, 3)),
    "up": ([(5, 1, "3"), (4, 2, "3"), (5, 2, "1"), (4, 3, "1")],
           {"up": (6, 0), "fwd": (6, 1), "low": (6, 2), "back": (5, 0)}, (6, 2)),
    "down": ([(6, 3, "3"), (5, 4, "3"), (6, 4, "1"), (4, 3, "1")],
             {"up": (7, 2), "fwd": (7, 3), "low": (7, 4), "back": (6, 2)}, (7, 4)),
}
_D_FEET = {
    "stand": [(6, 3), (5, 5), (3, 6)],
    "a": [(6, 3), (5, 5), (3, 6)],
    "pass1": [(6, 4), (4, 6)],
    "b": [(6, 2), (6, 5), (4, 6)],
    "pass2": [(5, 5), (3, 6)],
}


def _w_diag(head="mid", antenna="up", feet="stand", leg=None, jaw=False):
    g = [list("........") for _ in range(8)]
    hp, ants, jw = _D_HEAD[head]
    for x, y, c in _D_BODY + hp:
        g[y][x] = c
    ax, ay = ants[antenna]
    g[ay][ax] = "0"
    if jaw and g[jw[1]][jw[0]] == ".":
        g[jw[1]][jw[0]] = "0"
    for x, y in _D_FEET[feet]:
        if g[y][x] == ".":
            g[y][x] = "0"
    if leg and g[leg[1]][leg[0]] == ".":
        g[leg[1]][leg[0]] = "0"
    return ["".join(r) for r in g]


WORKER_DIAG = {
    "idle": [_w_diag()],
    "walk": [_w_diag(feet=f) for f in ("a", "pass1", "b", "pass2")],
    "carry": [_w_diag(head="up", antenna="back", feet=f, jaw=True) for f in ("a", "pass1", "b", "pass2")],
    "dig": [_w_diag(head="down", antenna="up", jaw=True), _w_diag(head="down", antenna="fwd")],
    "work": [_w_diag(), _w_diag(head="down", antenna="fwd")],
    "greet": [_w_diag(antenna="fwd"), _w_diag(antenna="up")],
    "clean": [_w_diag(), _w_diag(antenna="low", feet="pass2", leg=(7, 3)),
              _w_diag(antenna="low", feet="pass2", leg=(6, 2)), _w_diag(antenna="fwd", feet="pass2", leg=(7, 3))],
}

# Animation order (rows) and speeds, SPEC §4.3: name -> fps.
WORKER_ANIMS = [("idle", 0), ("walk", 8), ("carry", 8), ("dig", 6), ("work", 4), ("greet", 6), ("clean", 6)]

ANTS = {
    "worker": {"frame": 8, "feet": 6, "mouth": [7, 3], "mouth_diag": [6, 1], "anims": WORKER_ANIMS,
               "side": WORKER_SIDE, "diag": WORKER_DIAG},
}


def to_grid(rows):
    return np.array([[-1 if c == "." else int(c) for c in r] for r in rows], dtype=int)


def sheet(ant, view):
    """Shade grid of one sheet: one row per animation, frames left to right."""
    a = ANTS[ant]
    n = a["frame"]
    frames = a[view]
    names = [nm for nm, _ in a["anims"] if nm in frames]
    cols = max(len(frames[nm]) for nm in names)
    g = px.blank(cols * n, len(names) * n)
    for r, nm in enumerate(names):
        for c, f in enumerate(frames[nm]):
            px.paste(g, to_grid(f), c * n, r * n)
    return g, names


def json_data():
    out = {}
    for ant, a in ANTS.items():
        anims = {}
        for nm, fps in a["anims"]:
            anims[nm] = [len(a["side"][nm]), fps]
        out[ant] = {"frame": a["frame"], "feet": a["feet"], "mouth": a["mouth"], "mouth_diag": a["mouth_diag"],
                    "anims": anims, "diag": [nm for nm, _ in a["anims"] if nm in a["diag"]]}
    return out


def main(root):
    for ant in ANTS:
        for view in ("side", "diag"):
            rel = f"art/ants/{ant}_{view}.png"
            if px.skip(root, rel):
                print("skip (hand edited):", rel)
                continue
            g, _ = sheet(ant, view)
            px.save_shades(g, os.path.join(root, rel))
            print("wrote", os.path.join(root, rel))
    rel = "art/ants/ants.json"
    if px.skip(root, rel):
        print("skip (hand edited):", rel)
        return
    path = os.path.join(root, rel)
    with open(path, "w", newline="\n") as f:
        json.dump(json_data(), f, indent=2)
        f.write("\n")
    print("wrote", path)


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else ".")
