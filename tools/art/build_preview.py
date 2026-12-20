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


def soil_color(opn, x, y):
    """The look rule view/farm_view.gd uses for one soil cell (SPEC §6):
    sand with a few dark specks; tunnel cells next to soil get the darker
    wall-edge color; a bit under half of the sand cells beside a tunnel get
    the darker speck color, so walls look crumbly and ragged. The sim's cells don't change."""
    h = _grain(x, y)

    def is_open(cx, cy):
        return 0 <= cx < SOIL_W and 0 <= cy < SOIL_H and opn[cy, cx]

    beside = [(x + 1, y), (x - 1, y), (x, y + 1), (x, y - 1)]
    if opn[y, x]:
        if any(0 <= cx < SOIL_W and 0 <= cy < SOIL_H and not opn[cy, cx] for cx, cy in beside):
            return px.HEX["wall"]
        return px.HEX["open_0" if h % 2 else "open_1"]
    if any(is_open(cx, cy) for cx, cy in beside) and (h >> 3) % 100 < 45:
        return px.HEX["soil_speck"]
    if h % 100 < 4:
        return px.HEX["soil_speck"]
    return px.HEX["soil_%d" % ((h >> 7) % 4)]


def _items():
    arr = np.array(Image.open(_items.path).convert("RGBA"))
    return {n: arr[:, i * 4:(i + 1) * 4] for i, n in enumerate(
        ["pellet", "crumb", "scrap", "egg", "larva", "larva_fed"])}


def _put(img, it, x, y):
    h, w = it.shape[:2]
    for yy in range(h):
        for xx in range(w):
            if it[yy, xx, 3] > 0:
                img[y + yy, x + xx] = it[yy, xx]


def farm_image(frame_ramp, frame_g, scenery_g, items=None):
    img = np.zeros((H, W, 4), dtype=np.uint8)
    img[10:58, 12:244] = (*px.rgb(px.HEX["sky"]), 255)
    sc = px.tint(scenery_g, frame_ramp)
    a = sc[..., 3] > 0
    img[10:58, 12:244][a] = sc[a]
    # Mounds: the top grain of each column a shade lighter.
    for cx, half, hgt in ((61, 16, 7), (150, 12, 5), (95, 6, 2)):
        for x in range(cx - half, cx + half + 1):
            h = int(round(hgt * (1 - abs(x - cx) / (half + 1))))
            for k in range(h):
                name = "mound_2" if k == h - 1 else ("mound_0", "mound_1")[_grain(x, k + 1000) % 2]
                img[57 - k, 12 + x] = (*px.rgb(px.HEX[name]), 255)
    opn = _sample_open()
    for y in range(SOIL_H):
        for x in range(SOIL_W):
            img[SOIL_AT[1] + y, SOIL_AT[0] + x] = (*px.rgb(soil_color(opn, x, y)), 255)
    if items is not None:
        sx, sy = SOIL_AT
        # A food pile on the surface: rows 11, 9, 7... wide, the right end of
        # each row and a few others in shadow.
        left, row = 34, 0
        while left > 0:
            half = 5 - row
            for dx in range(-half, half + 1):
                if left <= 0:
                    break
                shade = dx == half or (row == 0 and _grain(dx, 7) % 3 == 0)
                img[sy - 1 - row, sx + 200 + dx] = (*px.rgb(px.HEX["crumb_sh" if shade else "crumb"]), 255)
                left -= 1
            row += 1
        # Stored crumbs on the food chamber floor.
        for i, x in enumerate(range(168, 185)):
            col = None
            for y in range(SOIL_H - 1, -1, -1):
                if opn[y, x] and y > 30:
                    col = y
                    break
            if col is not None and i % 5 != 2:
                img[sy + col, sx + x] = (*px.rgb(px.HEX["crumb_sh" if _grain(x, col) % 3 == 0 else "crumb"]), 255)
        # Eggs and larvae in the brood chamber, scraps in the waste corner,
        # a carried pellet near an entrance.
        for i, x in enumerate((49, 52, 55)):
            _put(img, items["egg"], sx + x, sy + 70)
        _put(img, items["larva"], sx + 58, sy + 70)
        _put(img, items["larva_fed"], sx + 62, sy + 70)
        _put(img, items["larva"], sx + 51, sy + 68)
        for x in (220, 223, 227):
            _put(img, items["scrap"], sx + x, sy - 1)
        _put(img, items["pellet"], sx + 61, sy + 8)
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
    _items.path = os.path.join(root, "art/items/items.png")
    items = _items() if os.path.exists(_items.path) else None
    green = farm_image(ramps["green"], frame_g, scenery_g, items)
    for k, name in ((2, "small"), (3, "medium"), (4, "large")):
        Image.fromarray(_on_desk(_up(green, k)), "RGBA").save(
            os.path.join(out, f"farm_{name}_{k}x.png"))
    # Close-up of the soil at Large (4x), where the grain matters most.
    Image.fromarray(_up(green[58:130, 40:200], 4), "RGBA").save(os.path.join(out, "soil_closeup_4x.png"))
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
