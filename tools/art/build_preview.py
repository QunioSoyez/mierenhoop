"""Review mockups for Mierenhoop art (art/SPEC.md §1 "Reviews").

    python tools/art/build_preview.py <output root> <preview folder>

Reads the art from <output root>/art and writes PNGs of the whole farm at 2x,
3x and 4x (frame green), plus a sheet of every frame color, into the preview
folder. The soil, tunnels and mounds are a fixed sample drawn the way the game
draws them now, just so the frame and scenery are seen in place.
"""
import os
import sys

import numpy as np
from PIL import Image

import pixel as px

W, H = 256, 176
SOIL_AT = (12, 58)
SOIL_W, SOIL_H = 232, 96


def _grain(x, y):
    h = ((x * 73856093) ^ (y * 19349663)) & 0xFFFFFFFF
    h = ((h ^ (h >> 13)) * 1274126177) & 0xFFFFFFFF
    return h ^ (h >> 16)


def _sample_open():
    """A few tunnels and chambers, roughly like a young farm."""
    m = np.zeros((SOIL_H, SOIL_W), dtype=bool)

    def blob(cx, cy, rx, ry):
        ys, xs = np.ogrid[:SOIL_H, :SOIL_W]
        m[((xs + 0.5 - cx) / rx) ** 2 + ((ys + 0.5 - cy) / ry) ** 2 <= 1.0] = True

    def path(pts, r=2.0):
        for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
            n = int(max(abs(x1 - x0), abs(y1 - y0))) + 1
            for i in range(n + 1):
                t = i / n
                blob(x0 + (x1 - x0) * t, y0 + (y1 - y0) * t, r, r)

    path([(60, -2), (62, 10), (70, 22), (74, 36), (90, 44), (110, 46)])
    path([(74, 36), (64, 50), (58, 64)])
    path([(150, -2), (146, 12), (152, 26), (168, 30)])
    blob(120, 47, 10, 4.5)  # queen
    blob(56, 68, 10, 4.5)  # brood
    blob(176, 32, 10, 4.5)  # food
    return m


def farm_image(frame_ramp, frame_g, scenery_g):
    img = np.zeros((H, W, 4), dtype=np.uint8)
    # Sky: lighter near the horizon.
    for y in range(10, 58):
        col = px.rgb(px.HEX["sky"])
        img[y, 12:244] = (*col, 255)
    # Scenery, tinted with the frame color.
    sc = px.tint(scenery_g, frame_ramp)
    a = sc[..., 3] > 0
    img[10:58, 12:244][a] = sc[a]
    # Mounds over the scenery.
    mounds = [px.rgb(px.HEX[k]) for k in ("mound_0", "mound_1", "mound_2")]
    for cx, half, hgt in ((61, 16, 7), (150, 12, 5), (95, 6, 2)):
        for x in range(cx - half, cx + half + 1):
            h = int(round(hgt * (1 - abs(x - cx) / (half + 1))))
            for k in range(h):
                img[57 - k, 12 + x] = (*mounds[_grain(x, k + 1000) % 3], 255)
    # Soil.
    opn = _sample_open()
    soil = [px.rgb(px.HEX[f"soil_{i}"]) for i in range(4)]
    tun = [px.rgb(px.HEX[k]) for k in ("open_0", "open_1")]
    for y in range(SOIL_H):
        for x in range(SOIL_W):
            pal = tun if opn[y, x] else soil
            img[SOIL_AT[1] + y, SOIL_AT[0] + x] = (*pal[_grain(x, y) % len(pal)], 255)
    # Frame on top.
    fr = px.tint(frame_g, frame_ramp)
    a = fr[..., 3] > 0
    img[a] = fr[a]
    return img


def _load_shades(path):
    arr = np.array(Image.open(path).convert("RGBA"))
    g = np.full(arr.shape[:2], -1, dtype=int)
    for i, v in enumerate(px.GRAYS):
        g[(arr[..., 3] > 0) & (arr[..., 0] == v)] = i
    return g


def _up(img, k):
    return np.repeat(np.repeat(img, k, axis=0), k, axis=1)


def _on_desk(img):
    """Puts the farm on a dark checked 'desktop' so the see-through corners show."""
    h, w = img.shape[:2]
    bg = np.zeros((h, w, 4), dtype=np.uint8)
    ys, xs = np.mgrid[:h, :w]
    chk = ((xs // 16 + ys // 16) % 2).astype(bool)
    bg[...] = (40, 44, 52, 255)
    bg[chk] = (52, 56, 64, 255)
    a = img[..., 3] > 0
    bg[a] = img[a]
    return bg


def main(root, out):
    os.makedirs(out, exist_ok=True)
    frame_g = _load_shades(os.path.join(root, "art/frame/frame.png"))
    scenery_g = _load_shades(os.path.join(root, "art/frame/scenery.png"))
    ramps = px.all_ramps()["frame"]
    green = farm_image(ramps["green"], frame_g, scenery_g)
    for k, name in ((2, "small"), (3, "medium"), (4, "large")):
        Image.fromarray(_on_desk(_up(green, k)), "RGBA").save(
            os.path.join(out, f"farm_{name}_{k}x.png"))
    # Every frame color at 2x, plus the gray original, in a grid.
    tiles = [("gray", px.to_gray_rgba(frame_g))]
    for name, r in ramps.items():
        tiles.append((name, farm_image(r, frame_g, scenery_g)))
    cols, k, pad = 4, 2, 8
    rows = (len(tiles) + cols - 1) // cols
    sheet = np.full((rows * (H * k + pad) + pad, cols * (W * k + pad) + pad, 4), (30, 30, 34, 255), np.uint8)
    for i, (name, t) in enumerate(tiles):
        r, c = divmod(i, cols)
        y, x = pad + r * (H * k + pad), pad + c * (W * k + pad)
        sheet[y:y + H * k, x:x + W * k] = _on_desk(_up(t, k))
    Image.fromarray(sheet, "RGBA").save(os.path.join(out, "frame_colors_2x.png"))
    # Ramp swatches.
    names = list(ramps) + list(px.all_ramps()["ants"])
    all_r = list(ramps.values()) + list(px.all_ramps()["ants"].values())
    sw = np.zeros((len(all_r) * 20, 5 * 20, 4), np.uint8)
    for i, rr in enumerate(all_r):
        for j, hx in enumerate(rr):
            sw[i * 20:(i + 1) * 20, j * 20:(j + 1) * 20] = (*px.rgb(hx), 255)
    Image.fromarray(sw, "RGBA").save(os.path.join(out, "ramps.png"))
    print("previews in", out, "(ramp rows:", ", ".join(names) + ")")


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
