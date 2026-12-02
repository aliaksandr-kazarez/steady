#!/usr/bin/env python3
"""Draws the Steady app icon and writes every iOS and Android size.

The mark: a thin glucose line that swings, then settles into a flat line
inside a soft target band, ending in a "now" dot. Black ground, white ink,
one blue tint, matching the steady_ui tokens (background #000000,
labelPrimary #F5F5F7, tint #0A84FF).

Usage (from the repo root, needs Pillow):
    python3 tools/app_icon/generate_icons.py            # write into app/
    python3 tools/app_icon/generate_icons.py --preview out.png

Everything is drawn in a 1024 unit design space and supersampled, so the
output is deterministic for a given Pillow version.
"""

import argparse
import json
import math
import os

from PIL import Image, ImageChops, ImageDraw, ImageFilter

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
IOS_SET = os.path.join(
    ROOT, "app", "ios", "Runner", "Assets.xcassets", "AppIcon.appiconset"
)
ANDROID_RES = os.path.join(ROOT, "app", "android", "app", "src", "main", "res")

# Tokens from steady_ui (dark theme).
BLACK = (0, 0, 0)
INK = (245, 245, 247)
TINT = (10, 132, 255)

# Design space is 1024 x 1024. The band is the target range.
BAND_TOP = 424
BAND_BOTTOM = 584
LINE_Y = 504  # where the line settles: middle of the band
STROKE = 34
DOT_R = 38
HALO_R = 92

SS = 4  # supersampling factor


def curve_points(x0=150, x1=830, n=1600):
    """A damped swing that settles on LINE_Y: rises above the band once,
    dips once, then goes flat."""
    pts = []
    for i in range(n + 1):
        t = i / n
        amp = 250 * math.exp(-3.4 * t)
        y = LINE_Y - amp * math.sin(2 * math.pi * 1.55 * t) * (1 - t) ** 0.6
        # Ease in from a point slightly below the line so the start is soft.
        y += 40 * (1 - t) ** 6
        pts.append((x0 + (x1 - x0) * t, y))
    return pts


def _scaled(points, s, dx=0.0, dy=0.0, scale=1.0, cx=512, cy=512):
    return [
        ((cx + (x - cx) * scale + dx) * s, (cy + (y - cy) * scale + dy) * s)
        for x, y in points
    ]


def draw_line_layer(size, scale=1.0, color=INK, halo=True):
    """Curve and now dot on transparent, `scale` shrinks around the centre."""
    s = size * SS / 1024
    img = Image.new("RGBA", (size * SS, size * SS), (0, 0, 0, 0))
    pts = _scaled(curve_points(), s, scale=scale)
    end = pts[-1]

    if halo:
        glow = Image.new("RGBA", img.size, (0, 0, 0, 0))
        g = ImageDraw.Draw(glow)
        r = HALO_R * s * scale
        g.ellipse(
            (end[0] - r, end[1] - r, end[0] + r, end[1] + r),
            fill=TINT + (110,),
        )
        glow = glow.filter(ImageFilter.GaussianBlur(28 * s * scale))
        img = Image.alpha_composite(img, glow)

    d = ImageDraw.Draw(img)
    w = STROKE * s * scale
    # Stamp round dabs along the path: an even, round-capped stroke
    # without the seams a wide polyline gets on tight bends.
    r0 = w / 2
    for x, y in pts:
        d.ellipse((x - r0, y - r0, x + r0, y + r0), fill=color + (255,))
    r = DOT_R * s * scale
    ring = r + 14 * s * scale
    # A thin black ring separates the dot from the line, like the chart's
    # now dot sitting on the curve.
    d.ellipse(
        (end[0] - ring, end[1] - ring, end[0] + ring, end[1] + ring),
        fill=(0, 0, 0, 0),
    )
    d.ellipse((end[0] - r, end[1] - r, end[0] + r, end[1] + r), fill=color + (255,))
    return img


def draw_background(size, scale=1.0, band=True):
    """Black ground, a soft tint glow low in the frame, the target band."""
    S = size * SS
    s = S / 1024
    img = Image.new("RGBA", (S, S), BLACK + (255,))

    glow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    g = ImageDraw.Draw(glow)
    cx, cy, r = 560 * s, 800 * s, 480 * s
    g.ellipse((cx - r, cy - r * 0.7, cx + r, cy + r * 0.7), fill=TINT + (48,))
    glow = glow.filter(ImageFilter.GaussianBlur(170 * s))
    img = Image.alpha_composite(img, glow)

    if band:
        layer = Image.new("RGBA", (S, S), (0, 0, 0, 0))
        b = ImageDraw.Draw(layer)
        top = (512 + (BAND_TOP - 512) * scale) * s
        bottom = (512 + (BAND_BOTTOM - 512) * scale) * s
        b.rectangle((0, top, S, bottom), fill=TINT + (46,))
        hair = max(1, round(3 * s * scale))
        b.rectangle((0, top, S, top + hair), fill=TINT + (110,))
        b.rectangle((0, bottom - hair, S, bottom), fill=TINT + (110,))
        img = Image.alpha_composite(img, layer)
    return img


def _down(img, size):
    return img.resize((size, size), Image.LANCZOS)


def full_icon(size):
    """The square iOS icon (iOS applies its own mask)."""
    bg = draw_background(size)
    fg = draw_line_layer(size)
    return _down(Image.alpha_composite(bg, fg), size).convert("RGB")


def rounded(img, radius_frac=0.2237):
    size = img.size[0]
    S = size * SS
    mask = Image.new("L", (S, S), 0)
    ImageDraw.Draw(mask).rounded_rectangle(
        (0, 0, S - 1, S - 1), radius=S * radius_frac, fill=255
    )
    mask = mask.resize((size, size), Image.LANCZOS)
    out = img.convert("RGBA")
    out.putalpha(ImageChops.multiply(out.getchannel("A"), mask))
    return out


def circled(img):
    size = img.size[0]
    S = size * SS
    mask = Image.new("L", (S, S), 0)
    ImageDraw.Draw(mask).ellipse((0, 0, S - 1, S - 1), fill=255)
    mask = mask.resize((size, size), Image.LANCZOS)
    out = img.convert("RGBA")
    out.putalpha(mask)
    return out


# Android adaptive icons are 108dp with a 72dp visible area and a 66dp
# safe zone. The mark is drawn for a 1024 square, so shrink it to fit.
ADAPTIVE_SCALE = 66 / 108 * 1.06


def write_ios():
    with open(os.path.join(IOS_SET, "Contents.json")) as f:
        contents = json.load(f)
    cache = {}
    for image in contents["images"]:
        name = image.get("filename")
        if not name:
            continue
        pts = float(image["size"].split("x")[0])
        px = round(pts * float(image["scale"].rstrip("x")))
        if px not in cache:
            cache[px] = full_icon(px)
        cache[px].save(os.path.join(IOS_SET, name), optimize=True)


DENSITIES = {"mdpi": 1, "hdpi": 1.5, "xhdpi": 2, "xxhdpi": 3, "xxxhdpi": 4}


def write_android():
    for name, d in DENSITIES.items():
        folder = os.path.join(ANDROID_RES, "mipmap-" + name)
        os.makedirs(folder, exist_ok=True)
        legacy = round(48 * d)
        # Legacy icons (only used where adaptive icons are not): the
        # adaptive layers composed and masked, as a launcher would.
        full = round(108 * d)
        composed = Image.alpha_composite(
            draw_background(full, scale=ADAPTIVE_SCALE),
            draw_line_layer(full, scale=ADAPTIVE_SCALE),
        )
        composed = _down(composed, full)
        inset = round((full - full * 72 / 108) / 2)
        visible = composed.crop((inset, inset, full - inset, full - inset))
        visible = visible.resize((legacy, legacy), Image.LANCZOS)
        rounded(visible, 0.18).save(
            os.path.join(folder, "ic_launcher.png"), optimize=True
        )
        circled(visible).save(
            os.path.join(folder, "ic_launcher_round.png"), optimize=True
        )

        _down(draw_background(full, scale=ADAPTIVE_SCALE), full).convert(
            "RGB"
        ).save(os.path.join(folder, "ic_launcher_background.png"), optimize=True)
        _down(draw_line_layer(full, scale=ADAPTIVE_SCALE), full).save(
            os.path.join(folder, "ic_launcher_foreground.png"), optimize=True
        )
        _down(
            draw_line_layer(full, scale=ADAPTIVE_SCALE, color=(255, 255, 255), halo=False),
            full,
        ).save(os.path.join(folder, "ic_launcher_monochrome.png"), optimize=True)

    anydpi = os.path.join(ANDROID_RES, "mipmap-anydpi-v26")
    os.makedirs(anydpi, exist_ok=True)
    xml = """<?xml version="1.0" encoding="utf-8"?>
<!-- Generated by tools/app_icon/generate_icons.py -->
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@mipmap/ic_launcher_background" />
    <foreground android:drawable="@mipmap/ic_launcher_foreground" />
    <monochrome android:drawable="@mipmap/ic_launcher_monochrome" />
</adaptive-icon>
"""
    for name in ("ic_launcher.xml", "ic_launcher_round.xml"):
        with open(os.path.join(anydpi, name), "w") as f:
            f.write(xml)


def preview(path):
    """A sheet with the iOS icon at several sizes and Android masks."""
    W, H = 1500, 760
    sheet = Image.new("RGB", (W, H), (28, 28, 30))
    big = rounded(full_icon(520))
    sheet.paste(big, (60, 120), big)
    x = 640
    for px in (180, 120, 87, 60, 40):
        ic = rounded(full_icon(px))
        sheet.paste(ic, (x, 120 + (180 - px)), ic)
        x += px + 36
    # Android: circle and squircle-ish masks over the composed adaptive icon.
    full = 432
    composed = _down(
        Image.alpha_composite(
            draw_background(full, scale=ADAPTIVE_SCALE),
            draw_line_layer(full, scale=ADAPTIVE_SCALE),
        ),
        full,
    )
    inset = round((full - full * 72 / 108) / 2)
    vis = composed.crop((inset, inset, full - inset, full - inset)).resize(
        (240, 240), Image.LANCZOS
    )
    sheet.paste(circled(vis), (640, 400), circled(vis))
    sheet.paste(rounded(vis, 0.3), (920, 400), rounded(vis, 0.3))
    mono = _down(
        draw_line_layer(full, scale=ADAPTIVE_SCALE, color=(255, 255, 255), halo=False),
        full,
    ).crop((inset, inset, full - inset, full - inset)).resize((240, 240), Image.LANCZOS)
    tile = Image.new("RGBA", (240, 240), (0, 0, 0, 0))
    ImageDraw.Draw(tile).ellipse((0, 0, 239, 239), fill=(60, 64, 72, 255))
    tile = Image.alpha_composite(tile, mono)
    sheet.paste(tile, (1200, 400), circled(tile))
    sheet.save(path)


def main():
    p = argparse.ArgumentParser()
    p.add_argument("--preview", help="write a preview sheet instead")
    args = p.parse_args()
    if args.preview:
        preview(args.preview)
        return
    write_ios()
    write_android()


if __name__ == "__main__":
    main()
