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

# Dead (worker): on its back, legs curled up, sideways only. Its lowest row is
# the feet row, so the game places it like a standing ant.
WORKER_DEAD = [
    "........",
    "........",
    "........",
    "...0.0..",
    "..0010.0",
    ".2210110",
    "..33.3..",
    "........",
]

# Animation order (rows) and speeds, SPEC §4.3: name -> fps.
WORKER_ANIMS = [("idle", 0), ("walk", 8), ("carry", 8), ("dig", 6), ("work", 4), ("greet", 6),
                ("clean", 6), ("dead", 0)]
WORKER_SIDE["dead"] = [WORKER_DEAD]

# --- queen: 11x5 body in a 14x14 frame, wingless, darker shades -----------------
# Side view: long banded gaster cols 1-6 rows 5-9, waist col 7, thorax cols 8-9,
# head cols 10-11, elbowed antenna. Legs: knee row 9, feet row 10.
_Q_LEGS = {
    "stand": [(8, 9), (7, 10), (9, 9), (9, 10), (10, 9), (11, 10)],
    "a": [(8, 9), (7, 10), (9, 9), (10, 10), (10, 9), (12, 10)],
    "pass1": [(8, 9), (8, 10), (9, 9), (9, 10), (10, 9), (11, 10)],
    "b": [(8, 9), (6, 10), (9, 9), (8, 10), (10, 9), (11, 10)],
    "pass2": [(8, 9), (7, 10), (9, 9), (9, 10), (10, 9), (10, 10)],
}


def _q_side(head="mid", antenna="up", feet="stand", leg=None):
    g = [list("." * 14) for _ in range(14)]

    def put(x, y, c):
        g[y][x] = c

    for x in range(2, 6):
        put(x, 5, "2")
    put(3, 5, "3")
    for x in range(1, 7):
        put(x, 6, "2")
        put(x, 7, "1")
        put(x, 8, "1")
    put(1, 6, "1")
    for x in range(2, 6):
        put(x, 9, "0")
    for x in (3, 5):  # segment bands
        put(x, 8, "0")
    put(6, 8, "0")
    put(7, 7, "0")  # waist
    put(8, 6, "2"); put(9, 6, "1"); put(8, 7, "1"); put(9, 7, "0"); put(8, 8, "0")
    hy = {"mid": 6, "down": 7}[head]
    put(10, hy, "2"); put(11, hy, "1"); put(10, hy + 1, "1"); put(11, hy + 1, "0")
    for x, y in {"up": [(12, hy - 1), (13, hy - 2)], "fwd": [(12, hy - 1), (13, hy)],
                 "low": [(12, hy), (13, hy + 1)]}[antenna]:
        put(x, y, "0")
    for x, y in _Q_LEGS[feet]:
        if g[y][x] == ".":
            put(x, y, "0")
    if leg:
        for x, y in leg:
            put(x, y, "0")
    return ["".join(r) for r in g]


QUEEN_SIDE = {
    "idle": [_q_side()],
    "walk": [_q_side(feet=f) for f in ("a", "pass1", "b", "pass2")],
    "work": [_q_side(), _q_side(head="down", antenna="fwd")],
    "greet": [_q_side(antenna="fwd"), _q_side(antenna="up")],
    "clean": [_q_side(), _q_side(antenna="low", feet="pass1", leg=[(12, 9)]),
              _q_side(antenna="low", feet="pass1", leg=[(12, 8)]),
              _q_side(antenna="fwd", feet="pass1", leg=[(12, 9)])],
}
QUEEN_ANIMS = [("idle", 0), ("walk", 8), ("work", 4), ("greet", 6), ("clean", 6)]

# --- drone: 7x3 body + wings in a 10x10 frame, darker shades ---------------------
# 'w' and 'e' are the fixed wing colors (never tinted, SPEC §3.3).
_DR_FEET = {"stand": [5, 7, 8], "a": [4, 6, 8], "pass1": [5, 7], "b": [4, 7, 8], "pass2": [6, 8]}
_DR_WINGS = {
    "fold": [(x, 3, "w") for x in range(1, 6)] + [(x, 2, "e") for x in range(1, 5)] + [(0, 3, "e")],
    "up": [(5, 3, "w"), (4, 2, "w"), (5, 2, "w"), (3, 1, "w"), (4, 1, "w"), (2, 0, "w"), (3, 0, "w"),
           (6, 3, "e"), (6, 2, "e"), (5, 1, "e"), (4, 0, "e")],
    "down": [(x, 3, "w") for x in range(0, 5)] + [(1, 2, "w"), (2, 2, "w"), (0, 2, "e"),
                                                   (3, 2, "e"), (0, 4, "e")],
}


def _d_side(head="mid", antenna="up", feet="stand", wings="fold", leg=None):
    g = [list("." * 10) for _ in range(10)]

    def put(x, y, c):
        g[y][x] = c

    put(1, 4, "2"); put(2, 4, "2"); put(3, 4, "1")
    put(1, 5, "1"); put(2, 5, "1"); put(3, 5, "0")
    put(2, 6, "0"); put(3, 6, "0")
    put(4, 5, "0")
    put(5, 4, "2"); put(6, 4, "1"); put(5, 5, "1"); put(6, 5, "0")
    hy = {"mid": 4, "down": 5}[head]
    put(7, hy, "1"); put(7, hy + 1, "0")
    ax, ay = {"up": (8, hy - 1), "fwd": (8, hy), "low": (8, hy + 1)}[antenna]
    put(ax, ay, "0")
    put(5, 6, "0"); put(6, 6, "0")
    for x in _DR_FEET[feet]:
        put(x, 7, "0")
    for x, y, c in _DR_WINGS[wings]:
        if g[y][x] == ".":
            put(x, y, c)
    if leg:
        put(leg[0], leg[1], "0")
    return ["".join(r) for r in g]


# Diagonal drone: the worker's diagonal body moved one pixel down-right, a
# bigger thorax, and folded wings along its back (up-left side).
_DD_BODY = [(4, 4, "2"), (5, 4, "1"), (3, 5, "2"), (4, 5, "0"), (2, 6, "1"), (3, 6, "1"),
            (2, 7, "0"), (3, 7, "0"), (1, 6, "2")]
_DD_HEAD = {
    "mid": ([(6, 3, "1"), (6, 4, "0")], {"up": (7, 2), "fwd": (7, 3), "low": (7, 4)}),
    "down": ([(7, 4, "1"), (7, 5, "0"), (6, 4, "0")], {"up": (8, 3), "fwd": (8, 4), "low": (8, 5)}),
}
_DD_WINGS = [(3, 4, "w"), (2, 5, "w"), (1, 5, "w"), (0, 6, "w"), (3, 3, "e"), (2, 4, "e"), (0, 5, "e")]
_DD_FEET = {
    "stand": [(7, 5), (6, 6), (4, 8)],
    "a": [(7, 5), (6, 7), (4, 8)],
    "pass1": [(7, 6), (5, 8)],
    "b": [(7, 4), (7, 6), (5, 8)],
    "pass2": [(6, 7), (4, 8)],
}


def _d_diag(head="mid", antenna="up", feet="stand", leg=None):
    g = [list("." * 10) for _ in range(10)]
    hp, ants = _DD_HEAD[head]
    for x, y, c in _DD_BODY + hp:
        g[y][x] = c
    ax, ay = ants[antenna]
    g[ay][ax] = "0"
    for x, y, c in _DD_WINGS:
        if g[y][x] == ".":
            g[y][x] = c
    for x, y in _DD_FEET[feet]:
        if g[y][x] == ".":
            g[y][x] = "0"
    if leg and g[leg[1]][leg[0]] == ".":
        g[leg[1]][leg[0]] = "0"
    return ["".join(r) for r in g]


DRONE_DEAD = [
    "..........",
    "..........",
    "..........",
    "..........",
    "...0..0...",
    "..00100.0.",
    ".2210110..",
    "eww33.3...",
    "..........",
    "..........",
]
DRONE_SIDE = {
    "idle": [_d_side()],
    "walk": [_d_side(feet=f) for f in ("a", "pass1", "b", "pass2")],
    "work": [_d_side(), _d_side(head="down", antenna="fwd")],
    "greet": [_d_side(antenna="fwd"), _d_side(antenna="up")],
    "clean": [_d_side(), _d_side(antenna="low", feet="pass1", leg=(8, 6)),
              _d_side(antenna="low", feet="pass1", leg=(8, 5)),
              _d_side(antenna="fwd", feet="pass1", leg=(8, 6))],
    "fly": [_d_side(wings="up", feet="pass1"), _d_side(wings="down", feet="pass1")],
    "dead": [DRONE_DEAD],
}
DRONE_DIAG = {
    "idle": [_d_diag()],
    "walk": [_d_diag(feet=f) for f in ("a", "pass1", "b", "pass2")],
    "work": [_d_diag(), _d_diag(head="down", antenna="fwd")],
    "greet": [_d_diag(antenna="fwd"), _d_diag(antenna="up")],
    "clean": [_d_diag(), _d_diag(antenna="low", feet="pass2", leg=(8, 3)),
              _d_diag(antenna="low", feet="pass2", leg=(7, 2)),
              _d_diag(antenna="fwd", feet="pass2", leg=(8, 3))],
}
DRONE_ANIMS = [("idle", 0), ("walk", 8), ("work", 4), ("greet", 6), ("clean", 6), ("fly", 12), ("dead", 0)]


def _turned(rows, n, nudge=(0.0, 0.0)):
    """The queen's diagonal frames are her side frames turned 45 degrees
    (tools/art/rotsprite.py): at 14x14 that keeps enough detail."""
    import rotsprite
    g = rotsprite.rotate45(to_grid(rows), ccw=True, nudge=nudge)
    return ["".join("." if v < 0 else str(v) for v in r) for r in g]


# Fixed (never tinted) colors that frames may use, by letter (SPEC §3.3).
FIXED_CODES = {"w": "wing", "e": "wing_edge"}


_CODE = {c: 5 + i for i, c in enumerate(FIXED_CODES)}


def to_grid(rows):
    """Text rows -> grid: -1 see-through, 0-4 grays, 5+ fixed colors."""
    return np.array([[-1 if c == "." else _CODE[c] if c in _CODE else int(c) for c in r]
                     for r in rows], dtype=int)


def to_rgba(g):
    """Grid -> RGBA: grays for 0-4 (tinted in game), fixed colors as they are."""
    out = px.to_gray_rgba(np.where(g < 5, g, -1))
    for c, v in _CODE.items():
        out[g == v] = (*px.rgb(px.HEX[FIXED_CODES[c]]), 255)
    return out


QUEEN_DIAG = {nm: [_turned(f, 14) for f in fr] for nm, fr in QUEEN_SIDE.items()}

ANTS = {
    "worker": {"frame": 8, "feet": 6, "mouth": [7, 3], "mouth_diag": [6, 1], "anims": WORKER_ANIMS,
               "side": WORKER_SIDE, "diag": WORKER_DIAG},
    "queen": {"frame": 14, "feet": 10, "mouth": [12, 7], "mouth_diag": [11, 3], "anims": QUEEN_ANIMS,
              "side": QUEEN_SIDE, "diag": QUEEN_DIAG},
    "drone": {"frame": 10, "feet": 7, "mouth": [8, 4], "mouth_diag": [7, 3], "anims": DRONE_ANIMS,
              "side": DRONE_SIDE, "diag": DRONE_DIAG},
}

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
            anims[nm] = [len(a["side"][nm]), fps]  # [frames, fps]; fps 0 = one still frame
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
            px.save_rgba(to_rgba(g), os.path.join(root, rel))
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
