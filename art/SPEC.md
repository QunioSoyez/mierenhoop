# Mierenhoop — Art Spec

> Last updated: December 20, 2026 (v0.3, Phase 4 step 1a: control panel art, §9, and the INFO button, §5.2).
> Design: `mierenhoop-design.md` §4 (what you see) and §5 (how the farm works), in the folder above the repo.
> All sizes are in **art pixels**. The farm is drawn at **256×176** and shown at exactly **2× (Small), 3× (Medium) or 4× (Large)**. One soil cell = one art pixel.
> Items marked **(Claude's call)** weren't discussed. Correct any of them.

---

## 1. Decisions (Michael, Dec 19, 2026)

| Topic | Decision |
| --- | --- |
| Sizes | Look test option B: 4 px grain on Large, workers 6×3 (24 px long on Large) |
| Color | Art is drawn in **5 gray shades**. A shader swaps each gray for the matching shade of the chosen color (a **shade map**), so shadows stay rich. Anything that isn't pure gray is drawn as it is |
| Directions | **8 directions.** Two views are drawn (sideways, and diagonal up-right); the other six come from exact 90° turns and mirroring in code |
| Scenery | **Classic farm**, our own layout and buildings (§5). Not a copy of the "Ant Farm" photo |
| Reviews | Each step is shown first as a **PNG mockup at 2×, 3× and 4×**, then goes into the app and is checked on Michael's PC |
| Making the art | Claude makes it by script (`tools\art\`); Michael reviews and may touch it up |

---

## 2. Rules for every image

- **PNG, transparent background.** Every pixel is fully see-through or fully solid (alpha 0 or 255). No soft edges or anti-aliasing.
- **Colors only from `art\palette.gpl`** (§3). LibreSprite and Aseprite can both load it.
- **Gray = tinted.** A pixel is tinted only if it is exactly one of the 5 grays in §3.1. Every other color (soil, sky, eggs, wings, button lamps) is drawn as it is.
- **One row per animation**, frames left to right, no gaps. Every frame on a sheet is the same size.
- **Square ant frames with an even size**, so a 90° turn around the middle lands exactly on pixels (§4.2).
- **No rotation in the art except exact 90° turns.** Godot setting "Nearest" filter and 2D pixel snap are already on (`project.godot`).

---

## 3. Palette

### 3.1 The 5 grays (tinted)
| Shade | Gray | Used for |
| --- | --- | --- |
| 0 | `#202020` | Darkest: deep shadow, outlines on the frame, ant joints |
| 1 | `#505050` | Shadow |
| 2 | `#808080` | Main color (the chosen color sits here) |
| 3 | `#b0b0b0` | Light |
| 4 | `#e0e0e0` | Highlight, shine on plastic |

The shader reads a pixel's gray level (0-4) and swaps in shade 0-4 of the **ramp** it's given. One ramp colors the frame and scenery; another colors the whole colony (queen and drones too). Pure white and black are not in the ramp, so they never tint.

### 3.2 Ramps (5 shades each)
Each preset is one base color (shade 2). The other four shades are worked out from it by one formula: darker shades shift a little toward cool/purple, lighter shades a little toward warm/yellow, the way pixel artists usually shade. The app uses the same formula for a custom hex frame color (`from_base()` in `view\shades.gd`), so change both together. The script writes all preset ramps to `art\ramps.json` so they can be fixed by hand if one looks off. **(Claude's call)**

| Frame colors (design §6) | Base | | Ant colors (design §4) | Base |
| --- | --- | --- | --- | --- |
| Green (start) | `#2f9a4e` | | Reddish brown (start) | `#7a3018` |
| Red | `#c8352c` | | Black | `#3a3434` |
| Blue | `#2f6fc4` | | Red | `#b42a1c` |
| Yellow | `#e8c22a` | | Gold | `#c08a1e` |
| Purple | `#7a46b0` | | Blue | `#2a4a9a` |
| Black | `#3a3a3e` | | Purple | `#5e2e8a` |
| White | `#d8d8d4` | | | |

All of them are in the menu; a name here must match `FRAME_COLORS` / `ANT_COLORS` in `main\farm_actions.gd`.

### 3.3 Fixed colors (never tinted)
| Group | Colors |
| --- | --- |
| Soil | `#d9b77c` `#d4b075` `#dfbf86` `#cfaa6e`, speck `#b08a55` |
| Tunnels | open `#6b4a2b` `#664628`, wall edge `#57391f` |
| Mounds and pellets | `#c9a066` `#c39a60` `#cea76d` |
| Sky | `#bfe3f2`, near the horizon `#d6eef7` |
| Food | crumb `#f0d060`, crumb shadow `#c8a040`, scrap `#5c5a2a` |
| Young | egg `#ffffff`, egg shadow `#e2dccc`, larva `#f2e6c4`, larva shadow `#d8c89c`, fed gut `#8a5a30` |
| Drone wings | `#dfe8ef`, edge `#b4c4d2` |
| Button lamps | lit `#ffd84a`, lit glow `#ffb020` (unlit lamps are gray, so they tint) |
| Control panel | card = larva, its shade and lines = larva shadow, ink = tunnel wall edge (§9) |

---

## 4. Ants

### 4.1 Sizes (from `tuning.cfg`)
| Ant | Body | Frame | On screen (Small / Medium / Large) |
| --- | --- | --- | --- |
| Worker | 6×3 | 8×8 | 12 / 18 / 24 px long |
| Queen | 11×5 | 14×14 | 22 / 33 / 44 px long |
| Drone | 7×3 + wings | 10×10 | 14 / 21 / 28 px long |

The frame is bigger than the body to leave room for antennae, legs, wings and a 90° turn. The ant's position (`Ant.pos`) is the **middle of the frame**. At 6×3 there's room for: a 2-3 px abdomen, 1 px waist, 1-2 px thorax and head, 1 px antennae and 1 px legs. Body parts are separated by shade, not outlines.

### 4.2 Directions
Two views are drawn for every animation (except **dead** and **fly**, sideways only):
- **`_side`**: facing right, legs down.
- **`_diag`**: facing up-right (45°), legs down-right.

Code makes the rest (**Claude's call** on which turn each uses, so legs stay on the floor side where it matters most):

| Facing | From |
| --- | --- |
| Right | side |
| Left | side, mirrored |
| Up | side, turned 90° left |
| Down | side, turned 90° right |
| Up-right | diag |
| Up-left | diag, mirrored |
| Down-right | diag, turned 90° right |
| Down-left | diag, turned 90° right, mirrored |

The direction comes from the way the ant moved, split into 8 slices; a standing ant keeps the last one. On the surface, sideways ants stand on the soil line (`feet` row in §4.5).

**Steadier facing (decided Dec 19, 2026; view only, `tuning.cfg` `[view]`):** the heading is the ant's movement averaged over `turn_smooth_seconds` (0.15 s of farm time), so a stair-step route reads as a diagonal. It turns to a new facing only after heading that way for `turn_seconds` (0.3 s). Measured in Claude's workspace (seed 7, a 4-hour colony, one minute at 1x): quick back-and-forth turns dropped from 3.4 to 1.1 per ant-minute.

**How the views are made:** worker and drone diagonals are drawn by hand. The queen's diagonals are her side frames turned 45° by `tools\art\rotsprite.py` (a RotSprite-style turn), which keeps her 14×14 frames consistent; at the worker's 8×8 it lost too much, so the worker isn't made that way.

### 4.3 Animations
| Anim | Frames | Speed | Worker | Queen | Drone | Notes |
| --- | --- | --- | --- | --- | --- | --- |
| idle | 1 | — | ✓ | ✓ | ✓ | Resting, waiting |
| walk | 4 | 8 fps at normal speed | ✓ | ✓ | ✓ | Legs swap; speeds up or slows with how fast it's really moving |
| carry | 4 | as walk | ✓ | | | Head raised, jaws open. The carried thing is drawn by code at the `mouth` point (§4.4), so one sheet covers pellets, crumbs, eggs, larvae, scraps and bodies |
| dig | 2 | 6 fps | ✓ | | | Head down, jaws biting. Also used for refilling (packing soil) |
| work | 2 | 4 fps | ✓ | ✓ | ✓ | Head dips: picking up, putting down, eating, feeding |
| greet | 2 | 6 fps | ✓ | ✓ | ✓ | Antennae forward, tapping (step 5) |
| clean | 4 | 6 fps | ✓ | ✓ | ✓ | Front leg wipes the antennae (step 5) |
| fly | 2 | 12 fps | | | ✓ | Wings up, wings down. Sideways only |
| dead | 1 | — | ✓ | | ✓ | On its back, legs up. Sideways only. Used for bodies, lying or carried. Its lowest row is the `feet` row, so it's placed like a standing ant |

Queen: idle, walk, work, greet, clean (no carry or dig; she never does those jobs). Drone: idle, walk, work, greet, clean, fly, dead. Walk, carry and fly frames follow distance moved (the fps is at the ant's normal speed: `worker_speed`, `queen_speed`, `fly_speed`), so legs keep pace at any farm speed or when trouble slows the colony. The other animations run on real time.

Drone wings use the fixed wing colors (§3.3), so they never take the ant tint. Queen and drones are drawn mostly in the ramp's darker shades (decided Dec 19, 2026), so they read darker than workers in any ant color. The queen is wingless.

### 4.4 Which animation an ant shows (from `sim\ant.gd` and the jobs)
Checked in this order:
1. A drone in the air (`flying`; stages `climbing`, `looping`, `landing`): **fly**, facing left or right by its movement.
1a. Greeting (`act` is `greeting`, step 5): **greet**. It comes before walking because a greeting ant still has a route left; its job and `stage` are only paused.
2. Walking (`is_walking()`): **carry** if it holds anything (`carrying > 0` or `load != ""`), else **walk**.
3. Standing, by `stage`: `biting`, `filling` → **dig** · `taking`, `picking`, `putting`, `dropping`, `storing`, `feeding`, `eating` → **work** · cleaning (`act` is `cleaning`, step 5; only while resting) → **clean**.
4. Anything else: **idle** (first carry frame if it's holding something).

An animation an ant doesn't have falls back: dig to work, anything else to idle.

Each ant starts its animations at a random frame, so a crowd doesn't move in step.

### 4.5 `art\ants\ants.json`
Written by `tools\art\make_ants.py` with the sheets. Points are in art pixels from the frame's top-left; the code turns and mirrors them with the frame.
```json
{
  "worker": {
    "frame": 8, "feet": 6, "mouth": [7, 3], "mouth_diag": [6, 1],
    "anims": { "idle": [1, 0], "walk": [4, 8], "carry": [4, 8], "dig": [2, 6],
               "work": [2, 4], "greet": [2, 6], "clean": [4, 6], "dead": [1, 0] },
    "diag": ["idle", "walk", "carry", "dig", "work", "greet", "clean"]
  },
  "queen": { "frame": 14, "feet": 10, "mouth": [12, 7], "mouth_diag": [11, 3], "...": "..." },
  "drone": { "frame": 10, "feet": 7, "mouth": [8, 4], "mouth_diag": [7, 3], "...": "..." }
}
```
- `anims` = `[frames, fps]` in the side sheet's row order (fps 0 = one still frame). `diag` lists the diagonal sheet's rows, in order (fly and dead are side only).
- `mouth` is with the head raised (carry); `mouth_diag` is the same point in the diagonal view. A carried thing is drawn with its bottom row on the mouth pixel, reaching forward (toward the ant when it faces left, hanging below when it faces down). A carried body is the dead sprite.
- Files: `worker_side.png`, `worker_diag.png`, `queen_side.png`, `queen_diag.png`, `drone_side.png`, `drone_diag.png`.

---

## 5. Frame and scenery

### 5.1 Layout (design §4)
| Part | Rows | Notes |
| --- | --- | --- |
| Top bar | 0-9 | A molded lid with a raised grip in the middle |
| Sky and scenery | 10-57 | 48 rows inside the glass |
| Soil | 58-153 | 96 rows |
| Base | 154-175 | 22 rows: Feed button, MIERENHOOP, INFO button, Clean button |
| Sides | 12 px each | Ribbed posts with molded rings |

The see-through corners (12×10) stay, so the window's click shape doesn't change. No side pegs (they'd stick out past the window).

### 5.2 Files
| File | Size | What |
| --- | --- | --- |
| `art\frame\frame.png` | 256×176 | The whole frame in grays. Glass area and corners see-through |
| `art\frame\scenery.png` | 232×48 | The scenery cut-out in grays, standing on the soil line. Sky see-through |
| `art\frame\buttons.png` | 2 rows (Feed, Clean) × 4 frames (off, lit, off pressed, lit pressed), 32×9 each | Gray buttons with a lamp; lit = the lamp glows yellow (fixed lamp colors, dark socket corners). Pressed: shading flipped, face 1 px lower. Feed at (17, 156), Clean at (207, 156) |
| `art\frame\info_button.png` | 2 frames (up, pressed), 26×9 each | INFO, opens the control panel (§9). The same molded button without a lamp, at (169, 156). Pressed in while the panel is open |

The sky is plain fixed colors drawn by code (a slightly lighter band near the horizon).

### 5.3 Scenery: our own classic farm **(Claude's call on the layout)**
Molded in the frame's plastic, like a real ant farm, so it takes the frame color. Left to right:
- a **gambrel-roof barn** (the bent "Dutch" roof) with a hay door and an X door, a **separate round silo** with a dome cap and a rooster weathervane
- a **split-rail fence** running across
- two **haystacks** and a small **tractor**
- a **big oak** on a rolling hill at the right, with a tire swing

Kept clearly different from the photo, which has a house on the left, a windmill and a silo built into the barn. Tallest point about 30 rows, so drones (which loop 20-45 rows up) fly over the top. Mounds pile in front of the scenery and can hide its lower part.

### 5.4 Base lettering
"MIERENHOOP" in raised capitals (5×7 font, 1 px gaps, about 59 px wide), centered, shade 4 face with a shade 1 shadow under it, like molded letters. Feed on the left and Clean on the right, 32×9 each (rows 156-164, so the plate's highlight row 155 shows above them), with 3×5 lettering (N is 4 wide; a 3-wide N reads as H) and a round 4×4 lamp at the outer end: (o) FEED, CLEAN (o). Lamp steady when lit, no blink. Made by `tools\art\make_buttons.py`; mockups by `build_buttons_preview.py`. Known weak spot: the lit lamp is hard to see on the yellow frame (left as it is; judged in the play-test).

---

## 6. Soil, tunnels and small things

- **Soil, tunnels and mounds are drawn by code, cell by cell** (they change as ants dig), from the fixed colors in §3.3, using a fixed pattern per cell so the grain never flickers.
- **Ragged walls:** purely a look. Open cells next to soil get the wall-edge color, and some soil cells next to a tunnel get a darker speck, picked by the same fixed pattern. The sim's cells don't change.
- **Chambers** are the same as tunnels (rounded hollows), with a slightly darker floor row.

`art\items\items.png`, one frame each (**Claude's call** on sizes, design says 1-3 px):

| Item | Size | Look |
| --- | --- | --- |
| Soil pellet | 2×2 | Mound colors |
| Crumb | 1×1 (2×1 on a pile's top) | Yellow, with a shadow pixel on piles |
| Scrap | 1×1 | Dark olive |
| Egg | 2×1 | White with an egg-shadow pixel |
| Larva (unfed / fed) | 3×2 | Cream grub; fed has a brown gut dot |

Food piles, stored crumbs and bodies keep their current code-drawn shapes, using these colors and the **dead** sprite.

---

## 7. Folders and scripts

```
mierenhoop-app\
├─ art\
│  ├─ SPEC.md            ← this file
│  ├─ palette.gpl        ← all colors (load in LibreSprite/Aseprite)
│  ├─ ramps.json         ← preset ramps (generated, fixable by hand)
│  ├─ hand_edited.txt    ← files Michael has touched; the scripts never overwrite these
│  ├─ _source\           ← working files; has a .gdignore so Godot skips it
│  ├─ frame\  ants\  items\  panel\  ui\
│  └─ shade_map.gdshader ← the tint shader
└─ tools\art\            ← Python 3 + Pillow + numpy, as in Duizendpoot
   ├─ pixel.py           ← palette, ramps, image helpers
   ├─ make_frame.py  make_ants.py  make_items.py
   ├─ make_buttons.py    ← Feed, Clean and INFO
   ├─ make_panel.py      ← the control panel (§9)
   ├─ rotsprite.py       ← 45° turn for the queen's diagonal frames
   ├─ build_preview.py   ← the 2×/3×/4× PNG mockups for review
   ├─ build_ants_preview.py ← ant close-ups, animated GIFs and a small farm scene
   └─ build_art.py       ← runs them all
```

- Run from the repo root: `python tools/art/build_art.py <output folder>`. Output to a folder **outside** the repo (e.g. `..\working\art-preview`) to review; output to `.` to write `art\` for real.
- **Touching up a sprite:** edit the PNG in LibreSprite with `palette.gpl` loaded, keep the same size and frame count, and add its path to `art\hand_edited.txt`. The scripts skip anything listed there (Duizendpoot's lesson: a rerun overwrote a hand-edited file).
- After new PNGs: `--import` once (it makes a `.import` file beside each PNG; those go in git).

---

## 8. Answered in step 4 (Dec 20, 2026)
- **Diagonal view at 6×3:** works; Michael approved the worker, queen and drone sheets, so 8 directions stay.
- **A drone's landing glide through a tall mound** (carried over from Phase 2 Round 7): it happens on most landings near a mound, but the drone is drawn in front of the mound, just as ants walking on the surface are, so it reads as flying past the pile, not through it. No change needed unless it looks wrong on Michael's PC.

---

## 9. Control panel (Phase 4 step 1a)
Design §6.1. Made by `tools\art\make_panel.py`, which has every number below. The panel is **124×154**, flush against the farm's side post (frame rows 11-164). Positions are from the panel's top-left.

| File | Size | What |
| --- | --- | --- |
| `art\panel\panel.png` | 2 × 124×154 | The empty panel: opening on the farm's right, then on its left. Card, divider lines and empty bars are in it; text, bar fill and buttons go on top |
| `art\panel\buttons.png` | 224×66, rows of 11 | See below |
| `art\panel\font.png` | 37 cells of 5×7 | `A-Z`, `0-9`, `/` in white, each at its cell's left |

**Button rows:** 0 = 1X 2X 5X 10X (25, 26, 26 and 29 wide) · 1 = the same, pressed · 2 = Feed, 3 = Clean (55 wide: off, lit, off pressed, lit pressed, as in `art\frame\buttons.png`) · 4 = Auto-care (112 wide: off, on) · 5 = Auto-care off, held down. Dark lettering on a light face; pressed is light on dark. The chosen speed and Auto-care ON use the pressed look.

**Where they go:** speeds at y 114 from x 6, 2 px apart · Feed (6, 127) · Clean (63, 127) · Auto-care (6, 140).

**Font:** letters are 4 wide, except I and 1 (3) and M, T, V, W, Y (5). 1 px between letters; a space is 2 px plus the usual 1. The shade-map shader ignores draw colors, so draw text **without** that material and color it there: ink `#57391f`, or red `#b42a1c` for alerts.

**Card:** (6, 5), 112×106. Text runs from x 9 to 114 (numbers right-aligned); the second column starts at x 65, and the first column's numbers end at x 58.

| Row (y) | Contents |
| --- | --- |
| 9, 19 | Farm age, Colony |
| 29, 39 | Workers and Drones, Eggs and Larvae |
| 51, 61 | Food and Dead, each with a bar |
| 71 | Status line, centered on the card |
| 83, 92, 101 | Digging and Cleaning, Nursing and Eating, Foraging and Resting |

**Bars:** the outline is 60×7 at x 35; the inside is 58×5 from (36, y + 1). Stored food `#c8a040`, food on piles `#f0d060`, dead `#5c5a2a`, or red once dirty. The mark is 3 ink dots on inside rows 1, 3 and 5.
