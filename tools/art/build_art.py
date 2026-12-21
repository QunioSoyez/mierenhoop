"""Builds all of Mierenhoop's generated art (art/SPEC.md §7).

    python tools/art/build_art.py <output root> [preview folder]

<output root> = "." writes the repo's art\\ for real; a folder outside the repo
(e.g. ..\\working\\art-preview) is for review. Files listed in
art\\hand_edited.txt are never overwritten. With a preview folder, it also
writes the 2x/3x/4x review mockups there.
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

import build_ants_preview  # noqa: E402
import build_buttons_preview  # noqa: E402
import build_preview  # noqa: E402
import make_ants  # noqa: E402
import make_buttons  # noqa: E402
import make_frame  # noqa: E402
import make_items  # noqa: E402
import make_panel  # noqa: E402
import pixel as px  # noqa: E402


def main(root, preview=None):
    for rel, fn in (("art/palette.gpl", px.write_gpl), ("art/ramps.json", px.write_ramps)):
        if px.skip(root, rel):
            print("skip (hand edited):", rel)
        else:
            fn(os.path.join(root, rel))
            print("wrote", os.path.join(root, rel))
    make_frame.main(root)
    make_buttons.main(root)
    make_items.main(root)
    make_ants.main(root)
    make_panel.main(root)
    if preview:
        build_preview.main(root, preview)
        build_ants_preview.main(root, os.path.join(preview, "ants"))
        build_buttons_preview.main(root, os.path.join(preview, "buttons"))


if __name__ == "__main__":
    if len(sys.argv) < 2:
        sys.exit(__doc__)
    main(sys.argv[1], sys.argv[2] if len(sys.argv) > 2 else None)
