#!/usr/bin/env python3
"""Generate the Android launcher icons for the Vector app.

The icon PNGs are not committed to the repo (they are binary); they are
regenerated at build time — by this script in CI and locally whenever the
mipmap folders are empty. Design: graphite rounded square (#1C1E22, the
app's brand colour) with a champagne-gold (#D4AF37) "V" nib mark.

Usage: python3 tools/generate_icons.py
Requires: Pillow (pip install pillow)
"""

import os
from PIL import Image, ImageDraw

GRAPHITE = (0x1C, 0x1E, 0x22, 255)
GOLD = (0xD4, 0xAF, 0x37, 255)

SIZES = {
    "mipmap-mdpi": 48,
    "mipmap-hdpi": 72,
    "mipmap-xhdpi": 96,
    "mipmap-xxhdpi": 144,
    "mipmap-xxxhdpi": 192,
}

BASE = os.path.join("android", "app", "src", "main", "res")


def draw_icon(size: int) -> Image.Image:
    # Draw at 4x and downscale for smooth edges.
    ss = 4
    big = size * ss
    img = Image.new("RGBA", (big, big), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)

    # Rounded-square background.
    radius = int(big * 0.22)
    d.rounded_rectangle([0, 0, big - 1, big - 1], radius=radius, fill=GRAPHITE)

    # Gold "V" nib mark: two thick diagonal bars meeting at the bottom.
    w = int(big * 0.13)  # stroke width
    pad = int(big * 0.26)
    top_y = int(big * 0.24)
    mid_x = big // 2
    bot_y = int(big * 0.68)
    left = (pad, top_y)
    vertex = (mid_x, bot_y)
    right = (big - pad, top_y)
    d.line([left, vertex, right], fill=GOLD, width=w, joint="curve")
    # Nib dot under the vertex.
    r = int(big * 0.055)
    cx, cy = mid_x, int(big * 0.80)
    d.ellipse([cx - r, cy - r, cx + r, cy + r], fill=GOLD)

    return img.resize((size, size), Image.LANCZOS)


def main() -> None:
    for folder, size in SIZES.items():
        out = os.path.join(BASE, folder, "ic_launcher.png")
        os.makedirs(os.path.dirname(out), exist_ok=True)
        if os.path.exists(out) and os.path.getsize(out) > 0:
            print(f"exists: {out}")
            continue
        draw_icon(size).save(out, "PNG")
        print(f"wrote:  {out} ({size}x{size})")


if __name__ == "__main__":
    main()
