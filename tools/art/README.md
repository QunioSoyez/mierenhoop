# tools/art — Mierenhoop art scripts (Phase 3)

Python 3 + Pillow + numpy, as in Duizendpoot. See `art/SPEC.md` for what the art must look like.

| Script | What it does |
| --- | --- |
| `pixel.py` | Grays, fixed colors, ramps (one formula from a base color), shading helpers |
| `make_frame.py` | `art/frame/frame.png` (256x176) and `scenery.png` (232x48) in the five grays |
| `build_preview.py` | Review mockups: the whole farm at 2x/3x/4x and every frame color |
| `build_art.py` | Writes `art/palette.gpl`, `art/ramps.json` and runs the scripts above |

From the repo root:

    python tools/art/build_art.py <output root> [preview folder]

- Output to a folder outside the repo (e.g. `..\working\art-preview`) to review; `.` writes `art\` for real.
- Files listed in `art\hand_edited.txt` are never overwritten.
- After new or changed PNGs, run Godot's `--import` once.
