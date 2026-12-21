"""Review mockups for the Feed and Clean buttons (art/SPEC.md §5.2).

    python tools/art/build_buttons_preview.py <output root> <preview folder>

Reads art/frame/*.png and art/items/items.png from <output root> and writes:
farm_buttons_{small,medium,large}_{2,3,4}x.png (Feed lit, Clean off, green
frame), base_closeup_6x.png (the base in every state: off/off, lit/lit,
Feed pressed, Clean pressed lit), and buttons_colors_4x.png (the base in every
frame color, Feed lit).
"""
import os
import sys

import numpy as np
from PIL import Image

import build_preview as bp
import make_buttons as mb
import pixel as px

FW = mb.BTN_W


def _frames(root):
    arr = np.array(Image.open(os.path.join(root, "art/frame/buttons.png")).convert("RGBA"))
    out = {}
    for row, name in enumerate(("feed", "clean")):
        for i, st in enumerate(("off", "lit", "off_p", "lit_p")):
            out[name, st] = arr[row * mb.BTN_H:(row + 1) * mb.BTN_H, i * FW:(i + 1) * FW]
    return out


def _tint_rgba(rgba, ramp):
    """Tints the gray pixels of an RGBA image (what the shader does)."""
    out = rgba.copy()
    for i, v in enumerate(px.GRAYS):
        m = (rgba[..., 3] > 0) & (rgba[..., 0] == v) & (rgba[..., 1] == v) & (rgba[..., 2] == v)
        out[m] = (*px.rgb(ramp[i]), 255)
    return out


def _with_buttons(img, frames, ramp, feed, clean):
    img = img.copy()
    for name, st, (x, y) in (("feed", feed, mb.FEED_AT), ("clean", clean, mb.CLEAN_AT)):
        b = _tint_rgba(frames[name, st], ramp)
        a = b[..., 3] > 0
        img[y:y + mb.BTN_H, x:x + FW][a] = b[a]
    return img


def main(root, out):
    os.makedirs(out, exist_ok=True)
    frame_g = bp._load_shades(os.path.join(root, "art/frame/frame.png"))
    scenery_g = bp._load_shades(os.path.join(root, "art/frame/scenery.png"))
    bp._items.path = os.path.join(root, "art/items/items.png")
    items = bp._items() if os.path.exists(bp._items.path) else None
    frames = _frames(root)
    ramps = px.all_ramps()["frame"]
    green = ramps["green"]
    farm = bp.farm_image(green, frame_g, scenery_g, items)
    shown = _with_buttons(farm, frames, green, "lit", "off")
    for k, name in ((2, "small"), (3, "medium"), (4, "large")):
        Image.fromarray(bp._on_desk(bp._up(shown, k)), "RGBA").save(
            os.path.join(out, f"farm_buttons_{name}_{k}x.png"))
    # The base in each state, stacked, at 6x.
    states = [("off", "off"), ("lit", "lit"), ("off_p", "off"), ("lit", "lit_p")]
    strips = [_with_buttons(farm, frames, green, f, c)[150:176] for f, c in states]
    gap = np.full((3, 256, 4), (30, 30, 34, 255), np.uint8)
    stack = np.concatenate(sum([[s, gap] for s in strips], [])[:-1], axis=0)
    Image.fromarray(bp._on_desk(bp._up(stack, 6)), "RGBA").save(os.path.join(out, "base_closeup_6x.png"))
    # Every frame color, Feed lit and Clean off, at 4x.
    strips = []
    for r in ramps.values():
        f = bp.farm_image(r, frame_g, scenery_g, items)
        strips.append(_with_buttons(f, frames, r, "lit", "off")[150:176])
    stack = np.concatenate(sum([[s, gap] for s in strips], [])[:-1], axis=0)
    Image.fromarray(bp._on_desk(bp._up(stack, 4)), "RGBA").save(os.path.join(out, "buttons_colors_4x.png"))
    print("button previews in", out, "(colors:", ", ".join(ramps) + ")")


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
