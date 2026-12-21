# tools/art — Mierenhoop art scripts (Phase 3)

Python 3 + Pillow + numpy, as in Duizendpoot. See `art/SPEC.md` for what the art must look like.

| Script | What it does |
| --- | --- |
| `pixel.py` | Grays, fixed colors, ramps (one formula from a base color), shading helpers |
| `make_frame.py` | `art/frame/frame.png` (256x176) and `scenery.png` (232x48) in the five grays |
| `make_items.py` | `art/items/items.png`: pellet, crumb, scrap, egg, larva, fed larva (fixed colors, 4x4 frames) |
| `make_buttons.py` | `art/frame/buttons.png`: Feed and Clean, 4 frames each (off, lit, off pressed, lit pressed), 32x9; also their spots on the frame. `art/frame/info_button.png`: INFO, 2 frames, 26x9 |
| `make_panel.py` | `art/panel/`: the control panel's body (`panel.png`, right and left), `buttons.png` and the 4x7 `font.png` (SPEC §9) |
| `build_buttons_preview.py` | Button mockups: the farm with Feed lit at 2x/3x/4x, the base in every state at 6x, every frame color |
| `build_preview.py` | Review mockups: the whole farm at 2x/3x/4x, a soil close-up and every frame color. `soil_color()` mirrors the soil look in `view/farm_view.gd` |
| `build_art.py` | Writes `art/palette.gpl`, `art/ramps.json` and runs the scripts above |

From the repo root:

    python tools/art/build_art.py <output root> [preview folder]

- Output to a folder outside the repo (e.g. `..\working\art-preview`) to review; `.` writes `art\` for real.
- Files listed in `art\hand_edited.txt` are never overwritten.
- After new or changed PNGs, run Godot's `--import` once.
