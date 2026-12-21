"""Tray icon: the ant face from images/favicon.ico (outside the repo) with its
white background made see-through -> art/ui/tray_icon.png, 48x48.

Run from the repo root:  python tools/art/make_tray_icon.py [path/to/favicon.ico]
Needs Pillow and numpy. The original isn't changed.
"""
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

SIZE = 48
OUTLINE = np.array([72.0, 20.0, 18.0])  # the face's dark outline
ROOT = Path(__file__).resolve().parents[2]


def main() -> None:
    src = Path(sys.argv[1]) if len(sys.argv) > 1 else ROOT.parent / "images" / "favicon.ico"
    img = Image.open(src).convert("RGB")
    # The white that touches the edge of the picture (not the eyes' white).
    filled = img.copy()
    key = (255, 0, 255)
    for corner in [(0, 0), (img.width - 1, 0), (0, img.height - 1), (img.width - 1, img.height - 1)]:
        ImageDraw.floodfill(filled, corner, key, thresh=40)
    outside = (np.array(filled) == key).all(axis=2)
    rgb = np.array(img).astype(float)
    alpha = np.where(outside, 0.0, 1.0)
    # Blended pixels beside the white: how much outline is in them, as pure outline.
    near = np.array(Image.fromarray((outside * 255).astype("uint8")).filter(ImageFilter.MaxFilter(5))) > 0
    edge = near & ~outside
    share = ((255.0 - rgb) / (255.0 - OUTLINE)).max(axis=2).clip(0.0, 1.0)
    alpha[edge] = share[edge]
    rgb[edge | outside] = OUTLINE
    out = np.dstack([rgb, alpha * 255.0]).round().astype("uint8")
    dst = ROOT / "art" / "ui" / "tray_icon.png"
    dst.parent.mkdir(parents=True, exist_ok=True)
    Image.fromarray(out, "RGBA").resize((SIZE, SIZE), Image.LANCZOS).save(dst)
    print("wrote", dst)


if __name__ == "__main__":
    main()
