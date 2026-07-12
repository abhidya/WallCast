#!/usr/bin/env python3
"""Generate the WallCast AppIcon set.

Draws the icon procedurally (no binary art sources): an indigo gradient
squircle in the macOS Big Sur style, carrying the standard "cast" glyph —
a screen outline whose bottom-left corner opens into broadcast arcs — with
a play triangle centered in the screen.

Writes every macOS slot (16–512 @1x/@2x) plus the opaque full-bleed
1024 px iOS marketing icon, and rewrites Contents.json to match.

Usage:  python3 WallCast/scripts/generate_appicon.py
Requires: Pillow
"""

import json
import os

from PIL import Image, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
ICONSET = os.path.normpath(
    os.path.join(HERE, "..", "WallCast", "Assets.xcassets", "AppIcon.appiconset")
)

SS = 4  # supersampling factor; all geometry below is in 1024-pt space
CANVAS = 1024

# Apple's Big Sur icon grid: 824 pt squircle centered on a 1024 pt canvas.
INSET = 100
CORNER_RADIUS = 185

GRADIENT_TOP = (94, 92, 230)     # systemIndigo
GRADIENT_BOTTOM = (40, 35, 110)  # deep indigo

# Cast glyph geometry (1024-pt space).
SCREEN = (292, 330, 772, 650)    # left, top, right, bottom
SCREEN_RADIUS = 34
SCREEN_STROKE = 44
NOTCH = 190                      # square cut out of the bottom-left corner
ARC_RADII = (100, 170)
ARC_STROKE = 38
DOT_RADIUS = 44
PLAY = [(488, 408), (488, 572), (640, 490)]


def s(v):
    return v * SS


def gradient_canvas(size):
    img = Image.new("RGBA", (size, size))
    draw = ImageDraw.Draw(img)
    for y in range(size):
        t = y / (size - 1)
        color = tuple(
            round(GRADIENT_TOP[i] + (GRADIENT_BOTTOM[i] - GRADIENT_TOP[i]) * t)
            for i in range(3)
        )
        draw.line([(0, y), (size, y)], fill=color + (255,))
    return img


def squircle_mask(size):
    mask = Image.new("L", (size, size), 0)
    ImageDraw.Draw(mask).rounded_rectangle(
        [s(INSET), s(INSET), s(CANVAS - INSET), s(CANVAS - INSET)],
        radius=s(CORNER_RADIUS),
        fill=255,
    )
    return mask


def glyph_mask(size):
    mask = Image.new("L", (size, size), 0)
    draw = ImageDraw.Draw(mask)
    left, top, right, bottom = (s(v) for v in SCREEN)

    draw.rounded_rectangle(
        [left, top, right, bottom],
        radius=s(SCREEN_RADIUS),
        outline=255,
        width=s(SCREEN_STROKE),
    )
    # Open the bottom-left corner so the broadcast arcs can live there.
    draw.rectangle(
        [left - s(SCREEN_STROKE), bottom - s(NOTCH), left + s(NOTCH), bottom + s(SCREEN_STROKE)],
        fill=0,
    )
    # Broadcast arcs + dot centered on the opened corner, opening up-right.
    for radius in ARC_RADII:
        r = s(radius)
        draw.arc([left - r, bottom - r, left + r, bottom + r], start=270, end=360,
                 fill=255, width=s(ARC_STROKE))
    d = s(DOT_RADIUS)
    draw.ellipse([left - d, bottom - d, left + d, bottom + d], fill=255)

    draw.polygon([(s(x), s(y)) for x, y in PLAY], fill=255)
    return mask


def render_mac_icon():
    size = CANVAS * SS
    art = Image.new("RGBA", (size, size), (0, 0, 0, 0))

    squircle = squircle_mask(size)
    shadow = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    shadow.paste((0, 0, 0, 110), (0, s(12)), squircle)
    art = Image.alpha_composite(art, shadow.filter(ImageFilter.GaussianBlur(s(10))))

    body = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    body.paste(gradient_canvas(size), (0, 0), squircle)
    art = Image.alpha_composite(art, body)

    art.paste((255, 255, 255, 255), (0, 0), glyph_mask(size))
    return art.resize((CANVAS, CANVAS), Image.LANCZOS)


def render_ios_marketing():
    """Full-bleed, opaque, square — App Store marketing rules."""
    size = CANVAS * SS
    art = gradient_canvas(size)
    art.paste((255, 255, 255, 255), (0, 0), glyph_mask(size))
    return art.resize((CANVAS, CANVAS), Image.LANCZOS).convert("RGB")


def main():
    mac = render_mac_icon()
    entries = []
    for base in (16, 32, 128, 256, 512):
        for scale in (1, 2):
            px = base * scale
            name = f"icon_{base}x{base}" + ("@2x" if scale == 2 else "") + ".png"
            mac.resize((px, px), Image.LANCZOS).save(os.path.join(ICONSET, name))
            entries.append({
                "filename": name,
                "idiom": "mac",
                "scale": f"{scale}x",
                "size": f"{base}x{base}",
            })

    ios_name = "icon_ios_1024.png"
    render_ios_marketing().save(os.path.join(ICONSET, ios_name))
    entries.insert(0, {
        "filename": ios_name,
        "idiom": "universal",
        "platform": "ios",
        "size": "1024x1024",
    })

    with open(os.path.join(ICONSET, "Contents.json"), "w") as f:
        json.dump({"images": entries, "info": {"author": "xcode", "version": 1}}, f, indent=2)
        f.write("\n")
    print(f"Wrote {len(entries)} images to {ICONSET}")


if __name__ == "__main__":
    main()
