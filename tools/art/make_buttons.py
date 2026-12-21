"""Feed, Clean and INFO buttons for the base (art/SPEC.md §5.2, §5.4).

    python tools/art/make_buttons.py <output root>

Writes <root>/art/frame/buttons.png: 2 rows (Feed, Clean) x 4 frames (off,
lit, off pressed, lit pressed), each BTN_W x BTN_H. The plastic is in the five
grays (tinted with the frame color); the lit lamp is in the fixed lamp colors
(SPEC §3.3), so it never tints. An unlit lamp is gray and tints.
Also writes <root>/art/frame/info_button.png: INFO, which opens the control
panel (no lamp), 2 frames (up, pressed), each INFO_W x BTN_H.

Each button is a cap sitting in a molded recess. The lamp is at the outer end
(Feed's on the left, Clean's on the right), away from MIERENHOOP. Pressed:
the cap's shading flips (shadow at the top) and its face moves down 1 px.
"""
import os
import sys

import numpy as np

import pixel as px

BTN_W, BTN_H = 32, 9
# Where each button sits on the 256x176 frame (top-left). The plate's face is
# rows 155-164; row 155 is its highlight, so buttons start at 156.
FEED_AT = (17, 156)
CLEAN_AT = (256 - 17 - BTN_W, 156)
INFO_W = 26
INFO_AT = (169, 156)  # between MIERENHOOP and Clean

LETTERS = {  # 3x5 capitals
    "F": ["###", "#..", "##.", "#..", "#.."],
    "E": ["###", "#..", "##.", "#..", "###"],
    "D": ["##.", "#.#", "#.#", "#.#", "##."],
    "C": [".##", "#..", "#..", "#..", ".##"],
    "L": ["#..", "#..", "#..", "#..", "###"],
    "A": [".#.", "#.#", "###", "#.#", "#.#"],
    "N": ["#..#", "##.#", "#.##", "#..#", "#..#"],  # 4 wide; a 3-wide N reads as H
    "I": ["###", ".#.", ".#.", ".#.", "###"],
    "O": ["###", "#.#", "#.#", "#.#", "###"],
}
LAMP = [".##.", "####", "####", ".##."]
OFF_LAMP = [[-1, 1, 1, -1], [1, 3, 1, 1], [1, 1, 1, 0], [-1, 1, 0, -1]]
# Lit: yellow, with the lower-right edge in the darker glow color.
LIT_LAMP = [[None, "lamp", "lamp", None], ["lamp", "lamp", "lamp", "lamp_glow"],
            ["lamp", "lamp", "lamp", "lamp_glow"], [None, "lamp_glow", "lamp_glow", None]]


def _word_w(word):
    return sum(len(LETTERS[c][0]) + 1 for c in word) - 1


def _write(g, x, y, word):
    for ch in word:
        for yy, row in enumerate(LETTERS[ch]):
            for xx, c in enumerate(row):
                if c == "#":
                    g[y + yy, x + xx] = 4
        x += len(LETTERS[ch][0]) + 1


def _cap(w, pressed):
    """An empty button, w wide, as a shade grid: the cap in its recess."""
    g = px.blank(w, BTN_H)
    # Recess: dark top and left (shadow inside the hole), light bottom and right.
    for x in range(1, w - 1):
        g[0, x] = 0
        g[BTN_H - 1, x] = 3
    for y in range(1, BTN_H - 1):
        g[y, 0] = 0
        g[y, w - 1] = 3
    # Cap: all but the outer ring.
    t, b = 1, BTN_H - 2
    l, r = 1, w - 2
    for y in range(t, b + 1):
        for x in range(l, r + 1):
            g[y, x] = 2
    top, left, low = (1, 1, 2) if pressed else (4, 3, 1)
    for x in range(l, r + 1):
        g[t, x] = top
        g[b, x] = low
    for y in range(t + 1, b):
        g[y, l] = left
        g[y, r] = low
    # Rounded cap corners: show the recess there.
    g[t, l] = 0
    g[t, r] = 0 if not pressed else 1
    g[b, l] = 0 if pressed else 1
    g[b, r] = 3 if not pressed else 2
    return g


def button(word, lamp_left, lit, pressed):
    """One frame as an RGBA array (grays + lamp colors)."""
    g = _cap(BTN_W, pressed)
    t, l, r = 1, 1, BTN_W - 2
    dy = 1 if pressed else 0
    # Lamp (4x4) at the outer end, word centered in the rest.
    lamp_x = l + 2 if lamp_left else r - 1 - 4
    lamp_y = t + 1 + dy
    if lamp_left:
        span = (lamp_x + 4 + 1, r - 1)
    else:
        span = (l + 1, lamp_x - 1)
    ww = _word_w(word)
    wx = span[0] + (span[1] - span[0] + 1 - ww) // 2
    _write(g, wx, t + 1 + dy, word)
    if not lit:
        for yy in range(4):
            for xx in range(4):
                if OFF_LAMP[yy][xx] >= 0:
                    g[lamp_y + yy, lamp_x + xx] = OFF_LAMP[yy][xx]
    else:
        # Dark socket corners, so the yellow lamp has an edge on a yellow or white frame.
        for xx, yy in ((0, 0), (3, 0), (0, 3), (3, 3)):
            g[lamp_y + yy, lamp_x + xx] = 0
    out = px.to_gray_rgba(g)
    if lit:
        for yy in range(4):
            for xx in range(4):
                n = LIT_LAMP[yy][xx]
                if n:
                    out[lamp_y + yy, lamp_x + xx] = (*px.rgb(px.HEX[n]), 255)
    return out


def sheet():
    rows = []
    for word, lamp_left in (("FEED", True), ("CLEAN", False)):
        frames = [button(word, lamp_left, lit, pressed)
                  for pressed in (False, True) for lit in (False, True)]
        rows.append(np.concatenate(frames, axis=1))
    return np.concatenate(rows, axis=0)


def info_sheet():
    frames = []
    for pressed in (False, True):
        g = _cap(INFO_W, pressed)
        _write(g, (INFO_W - _word_w("INFO")) // 2, 3 if pressed else 2, "INFO")
        frames.append(px.to_gray_rgba(g))
    return np.concatenate(frames, axis=1)


def main(root):
    for rel, make in (("art/frame/buttons.png", sheet), ("art/frame/info_button.png", info_sheet)):
        if px.skip(root, rel):
            print("skip (hand edited):", rel)
            continue
        out = os.path.join(root, rel)
        px.save_rgba(make(), out)
        print("wrote", out)


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else ".")
