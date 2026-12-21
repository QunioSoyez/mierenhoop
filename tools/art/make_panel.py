"""The control panel (art/SPEC.md §9).

    python tools/art/make_panel.py <output root>

Writes to <root>/art/panel/:
- panel.png: the empty panel twice, PANEL_W x PANEL_H each: opening on the
  farm's right, then on its left (they differ in the corners and the seam).
  Plastic in the five grays; the card, its lines and the empty bars in fixed
  colors, so they never tint.
- buttons.png: rows of BTN_H. Speeds 1X 2X 5X 10X (SPEED_W wide), the same
  pressed, Feed, Clean (HALF_W wide: off, lit, off pressed, lit pressed), then
  Auto-care (WIDE_W wide: off, on) and Auto-care off but held down.
- font.png: FONT_ORDER in white, 5x7 cells, each letter at its cell's left.
  Code colors it when drawing.
"""
import os
import sys

import numpy as np

import make_buttons as mb
import pixel as px

PANEL_W, PANEL_H = 124, 154
CARD = (6, 5, 112, 106)  # x, y, w, h
TEXT_X, TEXT_R = 9, 114  # first and last text column on the card
LINES = (48, 80)  # rows of the two divider lines
BAR_X, BAR_W, BAR_H = 35, 60, 7  # outline included
BAR_ROWS = (51, 61)  # Food, Dirt

BTN_H = 11
SPEEDS = (1, 2, 5, 10)
SPEED_W = (25, 26, 26, 29)
HALF_W, WIDE_W = 55, 112

CELL_W, CELL_H = 5, 7
FONT_ORDER = "ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789/"
FONT = {  # 4x7; I and 1 are 3 wide, M T V W Y are 5
    "A": ".##.|#..#|#..#|####|#..#|#..#|#..#", "B": "###.|#..#|#..#|###.|#..#|#..#|###.",
    "C": ".##.|#..#|#...|#...|#...|#..#|.##.", "D": "###.|#..#|#..#|#..#|#..#|#..#|###.",
    "E": "####|#...|#...|###.|#...|#...|####", "F": "####|#...|#...|###.|#...|#...|#...",
    "G": ".##.|#..#|#...|#.##|#..#|#..#|.###", "H": "#..#|#..#|#..#|####|#..#|#..#|#..#",
    "I": "###|.#.|.#.|.#.|.#.|.#.|###", "J": "...#|...#|...#|...#|...#|#..#|.##.",
    "K": "#..#|#..#|#.#.|##..|#.#.|#..#|#..#", "L": "#...|#...|#...|#...|#...|#...|####",
    "M": "#...#|##.##|#.#.#|#.#.#|#...#|#...#|#...#", "N": "#..#|##.#|##.#|#.##|#.##|#..#|#..#",
    "O": ".##.|#..#|#..#|#..#|#..#|#..#|.##.", "P": "###.|#..#|#..#|###.|#...|#...|#...",
    "Q": ".##.|#..#|#..#|#..#|#..#|.##.|..##", "R": "###.|#..#|#..#|###.|#.#.|#..#|#..#",
    "S": ".###|#...|#...|.##.|...#|...#|###.", "T": "#####|..#..|..#..|..#..|..#..|..#..|..#..",
    "U": "#..#|#..#|#..#|#..#|#..#|#..#|.##.", "V": "#...#|#...#|#...#|#...#|.#.#.|.#.#.|..#..",
    "W": "#...#|#...#|#...#|#.#.#|#.#.#|##.##|#...#", "X": "#..#|#..#|.##.|.##.|.##.|#..#|#..#",
    "Y": "#...#|#...#|.#.#.|..#..|..#..|..#..|..#..", "Z": "####|...#|..#.|..#.|.#..|#...|####",
    "0": ".##.|#..#|#..#|#..#|#..#|#..#|.##.", "1": ".#.|##.|.#.|.#.|.#.|.#.|###",
    "2": ".##.|#..#|...#|..#.|.#..|#...|####", "3": "###.|...#|...#|.##.|...#|...#|###.",
    "4": "#..#|#..#|#..#|####|...#|...#|...#", "5": "####|#...|###.|...#|...#|#..#|.##.",
    "6": ".##.|#...|#...|###.|#..#|#..#|.##.", "7": "####|...#|...#|..#.|..#.|.#..|.#..",
    "8": ".##.|#..#|#..#|.##.|#..#|#..#|.##.", "9": ".##.|#..#|#..#|.###|...#|...#|.##.",
    "/": "...#|...#|..#.|..#.|.#..|#...|#...",
}
SPACE = 2  # width of a space; like any letter, 1 more px follows it


def _glyph(ch):
    return FONT[ch].split("|") if ch != " " else ["." * SPACE] * CELL_H


def text_w(s):
    return sum(len(_glyph(c)[0]) + 1 for c in s) - 1


def _text(g, x, y, s, shade):
    for ch in s:
        rows = _glyph(ch)
        for yy, row in enumerate(rows):
            for xx, c in enumerate(row):
                if c == "#":
                    g[y + yy, x + xx] = shade
        x += len(rows[0]) + 1


def _color(name):
    return (*px.rgb(px.HEX[name]), 255)


def panel(side):
    """The empty panel, for side "right" or "left" of the farm."""
    g = np.full((PANEL_H, PANEL_W), 2)
    g[0], g[1], g[-1], g[-2] = 4, 3, 0, 1
    x, y, w, h = CARD
    # The card sits in a recess: dark all round, light on the lower right.
    g[y - 1:y + h + 1, x - 1:x + w + 1] = 0
    g[y + h, x:x + w + 1] = 3
    g[y:y + h + 1, x + w] = 3
    # Long sides: light at the left, dark at the right, dark along the seam.
    # The two corners away from the farm are rounded.
    if side == "right":
        g[1:-1, 0], g[1:-1, 1], g[1:-1, -1], g[1:-1, -2] = 0, 1, 0, 1
        corners = ((0, -1), (0, -2), (1, -1), (-1, -1), (-1, -2), (-2, -1))
    else:
        g[1:-1, 0], g[1:-1, -1], g[1:-1, -2] = 3, 0, 1
        corners = ((0, 0), (0, 1), (1, 0), (-1, 0), (-1, 1), (-2, 0))
    for yy, xx in corners:
        g[yy, xx] = -1
    out = px.to_gray_rgba(g)
    card, shade, ink = _color("larva"), _color("larva_sh"), _color("wall")
    out[y:y + h, x:x + w] = card
    out[y, x:x + w] = shade
    for row in LINES:
        out[row, TEXT_X:TEXT_R + 1] = shade
    for row in BAR_ROWS:  # no corner pixels, so the outline looks rounded
        bar = out[row:row + BAR_H, BAR_X:BAR_X + BAR_W]
        bar[0, 1:-1] = bar[-1, 1:-1] = bar[1:-1, 0] = bar[1:-1, -1] = ink
        bar[1:-1, 1:-1] = shade
    return out


def button(w, word, pressed, lit=None):
    """One button. Dark lettering on a light face, or light on dark when
    pressed. lit None = no lamp."""
    g = px.blank(w, BTN_H)
    g[:, 1:-1] = 0
    g[1:-1, :] = 0
    if pressed:
        g[-1, 1:-1] = 3  # the face stays all dark
    else:
        g[1:-1, 1:-1] = 3
        g[1, 1:-1] = 4
        g[-2, 1:-1] = 2
    lamp_w = 0 if lit is None else 8
    x = (w - text_w(word) - lamp_w) // 2
    _text(g, x + lamp_w, 2, word, 4 if pressed else 0)
    if lit is None:
        return px.to_gray_rgba(g)
    # Lamp: 4x4 in a dark socket, so it has an edge in every frame color.
    y = 3
    g[y - 1:y + 5, x:x + 4] = 0
    g[y:y + 4, x - 1:x + 5] = 0
    if not lit:
        for yy, row in enumerate(mb.OFF_LAMP):
            for xx, s in enumerate(row):
                if s >= 0:
                    g[y + yy, x + xx] = max(1, s)
    out = px.to_gray_rgba(g)
    if lit:
        for yy, row in enumerate(mb.LIT_LAMP):
            for xx, name in enumerate(row):
                if name:
                    out[y + yy, x + xx] = _color(name)
    return out


def buttons():
    rows = [[button(w, f"{n}X", pressed) for n, w in zip(SPEEDS, SPEED_W)] for pressed in (False, True)]
    for word in ("FEED", "CLEAN"):
        rows.append([button(HALF_W, word, pressed, lit) for pressed in (False, True) for lit in (False, True)])
    rows.append([button(WIDE_W, "AUTO CARE OFF", False, False), button(WIDE_W, "AUTO CARE ON", True, True)])
    rows.append([button(WIDE_W, "AUTO CARE OFF", True, False)])
    out = np.zeros((BTN_H * len(rows), WIDE_W * 2, 4), np.uint8)
    for i, row in enumerate(rows):
        strip = np.concatenate(row, axis=1)
        out[i * BTN_H:(i + 1) * BTN_H, :strip.shape[1]] = strip
    return out


def font():
    out = np.zeros((CELL_H, CELL_W * len(FONT_ORDER), 4), np.uint8)
    for i, ch in enumerate(FONT_ORDER):
        for yy, row in enumerate(_glyph(ch)):
            for xx, c in enumerate(row):
                if c == "#":
                    out[yy, i * CELL_W + xx] = 255
    return out


def main(root):
    for name, make in (("panel", lambda: np.concatenate([panel("right"), panel("left")], axis=1)),
                       ("buttons", buttons), ("font", font)):
        rel = f"art/panel/{name}.png"
        if px.skip(root, rel):
            print("skip (hand edited):", rel)
            continue
        out = os.path.join(root, rel)
        px.save_rgba(make(), out)
        print("wrote", out)


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else ".")
