"""45-degree turn for tiny pixel art (a RotSprite-style method): scale up 8x
with Scale2x three times (keeps edges crisp), turn with nearest-neighbour,
then shrink back by taking the middle sample of each 8x8 block."""
import math
import numpy as np


def scale2x(g):
    h, w = g.shape
    p = np.pad(g, 1, mode="edge")
    out = np.empty((h * 2, w * 2), dtype=g.dtype)
    for y in range(h):
        for x in range(w):
            P = p[y + 1, x + 1]; A = p[y, x + 1]; B = p[y + 1, x + 2]; C = p[y + 1, x]; D = p[y + 2, x + 1]
            e0 = e1 = e2 = e3 = P
            if C == A and C != D and A != B: e0 = A
            if A == B and A != C and B != D: e1 = B
            if D == C and D != B and C != A: e2 = C
            if B == D and B != A and D != C: e3 = D
            out[2 * y, 2 * x] = e0; out[2 * y, 2 * x + 1] = e1
            out[2 * y + 1, 2 * x] = e2; out[2 * y + 1, 2 * x + 1] = e3
    return out


def rotate45(g, ccw=True, nudge=(0.0, 0.0)):
    """g: shade grid (-1 = see-through), square. Returns same size grid turned
    45 degrees (counter-clockwise by default) about its centre."""
    n = g.shape[0]
    big = scale2x(scale2x(scale2x(g)))
    s = 8
    out = np.full_like(g, -1)
    a = math.radians(45 if ccw else -45)
    c, si = math.cos(a), math.sin(a)
    cx = cy = n / 2.0
    for y in range(n):
        for x in range(n):
            # centre of the output pixel, turned back into the source
            px_, py_ = x + 0.5 - cx + nudge[0], y + 0.5 - cy + nudge[1]
            # screen y is down: a CCW turn on screen
            sx = c * px_ - si * py_
            sy = si * px_ + c * py_
            bx, by = int(math.floor((sx + cx) * s)), int(math.floor((sy + cy) * s))
            if 0 <= bx < n * s and 0 <= by < n * s:
                out[y, x] = big[by, bx]
    return out
