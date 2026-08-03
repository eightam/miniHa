#!/usr/bin/env python3
"""Flatten transparency out of the primary app icon.

App Store Connect rejects uploads whose large (1024x1024) app icon carries an
alpha channel:

    Invalid large app icon. The large app icon in the asset catalog in
    "MiniHA.app" can't be transparent or contain an alpha channel.

Icon exports often bake the rounded-corner mask into the PNG, which leaves
transparent corners plus an anti-aliased fringe. Simply dropping the alpha
channel would turn those corners black. Instead this script extends the
nearest opaque colour into the transparent region, composites the original
pixels over that background, and writes an 8-bit RGB PNG with no alpha.

iOS masks the corners itself, so the reconstructed corners are never visible.

Only the default (light) icon needs this — the dark and tinted variants are
meant to keep their transparency.

Usage:
    python3 tools/flatten-app-icon.py [image.png ...]

With no arguments it processes the default MiniHA icons in place.
"""

from __future__ import annotations

import sys
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage

REPO_ROOT = Path(__file__).resolve().parent.parent
ICON_SET = REPO_ROOT / "MiniHA/Assets.xcassets/AppIcon.appiconset"
RIM_INSET = 24  # pixels of border ignored when sampling the fill colour
DEFAULT_TARGETS = [
    ICON_SET / "MiniHA-iOS-Default-1024@1x.png",
    ICON_SET / "MiniHA-iOS-Default-1024@1x 1.png",
]


def flatten(path: Path) -> bool:
    image = Image.open(path)
    if "A" not in image.getbands():
        print(f"{path.name}: already opaque, nothing to do")
        return False

    rgba = np.asarray(image.convert("RGBA"), dtype=np.float64)
    rgb, alpha = rgba[..., :3], rgba[..., 3:] / 255.0

    opaque = alpha[..., 0] >= 1.0
    if not opaque.any():
        raise SystemExit(f"{path.name}: fully transparent, refusing to flatten")

    # Sample the fill colour from just inside the artwork rather than from the
    # very edge: these icons carry a bright bevel highlight along the border,
    # and extending that outwards would leave visibly pale corners.
    interior = ndimage.binary_erosion(opaque, iterations=RIM_INSET)
    if not interior.any():
        interior = opaque

    # Nearest interior pixel for every pixel, used as the fill background.
    _, (rows, cols) = ndimage.distance_transform_edt(~interior, return_indices=True)
    background = rgb[rows, cols]

    flattened = rgb * alpha + background * (1.0 - alpha)
    out = Image.fromarray(np.rint(flattened).clip(0, 255).astype(np.uint8), "RGB")
    out.save(path, format="PNG", optimize=True)

    print(f"{path.name}: flattened to opaque 8-bit RGB ({path.stat().st_size} bytes)")
    return True


def main(argv: list[str]) -> int:
    targets = [Path(a) for a in argv] or DEFAULT_TARGETS
    for target in targets:
        if not target.exists():
            raise SystemExit(f"missing icon: {target}")
        flatten(target)
    return 0


if __name__ == "__main__":
    raise SystemExit(main(sys.argv[1:]))
