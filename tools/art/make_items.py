"""Small items for Mierenhoop (art/SPEC.md §6), in fixed colors (never tinted).

    python tools/art/make_items.py <output root>

Writes <root>/art/items/items.png: one row of 4x4 frames, each item drawn from
the frame's top-left. Order (ITEMS) is what view/farm_view.gd expects.
"""
import os
import sys

import numpy as np

import pixel as px

FRAME = 4
# name -> rows of color names ('.' = see-through), from the top-left.
ITEMS = [
    ("pellet", [["mound_2", "mound_0"], ["mound_0", "mound_1"]]),
    ("crumb", [["crumb"]]),
    ("scrap", [["scrap"]]),
    ("egg", [["egg", "egg_sh"]]),
    ("larva", [["larva", "larva", "larva_sh"], ["larva_sh", "larva_sh", "."]]),
    ("larva_fed", [["larva", "larva_gut", "larva_sh"], ["larva_sh", "larva_sh", "."]]),
]
NAMES = [n for n, _ in ITEMS]


def sheet():
    img = np.zeros((FRAME, FRAME * len(ITEMS), 4), dtype=np.uint8)
    for i, (_, rows) in enumerate(ITEMS):
        for y, row in enumerate(rows):
            for x, c in enumerate(row):
                if c != ".":
                    img[y, i * FRAME + x] = (*px.rgb(px.HEX[c]), 255)
    return img


def main(root):
    rel = "art/items/items.png"
    if px.skip(root, rel):
        print("skip (hand edited):", rel)
        return
    out = os.path.join(root, rel)
    px.save_rgba(sheet(), out)
    print("wrote", out)


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else ".")
