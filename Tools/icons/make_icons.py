#!/usr/bin/env python3
"""Draws Plasma's alternate app icons and their in-app previews.

    python3 Tools/icons/make_icons.py

Writes App/Resources/Assets.xcassets/AppIcon-<Name>.appiconset (1024 px, what
the home screen uses) and IconPreview-<Name>.imageset (256 px, what the
Settings > App Icon screen shows). Needs numpy and Pillow.
"""
import json
import math
import random
from pathlib import Path

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[2]
ASSETS = ROOT / "App/Resources/Assets.xcassets"
N = 1024
CX = CY = N / 2
R = 270  # same orb size as the standard icon


def rgb(h):
    h = h.lstrip("#")
    return np.array([int(h[i:i + 2], 16) for i in (0, 2, 4)], dtype=np.float32)


def vertical(top, bottom):
    t = np.linspace(0, 1, N, dtype=np.float32)[:, None, None]
    img = rgb(top) * (1 - t) + rgb(bottom) * t
    return np.repeat(img, N, axis=1)


def blur(mask, radius):
    return np.asarray(Image.fromarray((mask * 255).astype(np.uint8)).filter(
        ImageFilter.GaussianBlur(radius)), dtype=np.float32) / 255


def over(base, colour, alpha):
    a = alpha[..., None]
    return base * (1 - a) + (rgb(colour) if isinstance(colour, str) else colour) * a


yy, xx = np.mgrid[0:N, 0:N].astype(np.float32)
dist = np.hypot(xx - CX, yy - CY)
orb_mask = np.clip(R - dist + 0.5, 0, 1)


def orb(img, light, mid, dark, glow, glow_strength=0.55):
    # Glow around the orb.
    halo = np.clip(1 - (dist - R) / 330, 0, 1) ** 2.2 * (dist >= R * 0.9)
    img = over(img, glow, blur(halo, 28) * glow_strength)
    # Sphere shading, lit from the upper left.
    lx, ly = CX - 82, CY - 117
    t = np.clip(np.hypot(xx - lx, yy - ly) / (R * 1.75), 0, 1)[..., None]
    low, high = rgb(light), rgb(mid)
    shade = np.where(t < 0.5, low + (high - low) * (t / 0.5), high + (rgb(dark) - high) * ((t - 0.5) / 0.5))
    img = img * (1 - orb_mask[..., None]) + shade * orb_mask[..., None]
    # Soft highlight.
    hl = Image.new("L", (N, N), 0)
    ImageDraw.Draw(hl).ellipse((CX - 82 - 110, CY - 117 - 70, CX - 82 + 110, CY - 117 + 70), fill=255)
    hl = np.asarray(hl.filter(ImageFilter.GaussianBlur(34)), dtype=np.float32) / 255
    return over(img, "#FFFFFF", hl * 0.8 * orb_mask)


def snow_cap(img):
    top = CY - R * 0.40
    edge = top + 26 * np.sin(xx / 46) + 14 * np.sin(xx / 19 + 1)
    cap = (yy < edge) * orb_mask
    cap = blur(cap, 1.2)
    img = over(img, "#EAF3FF", cap * 0.96)
    shade = blur(((yy > edge - 26) & (yy < edge)) * orb_mask, 10)
    return over(img, "#9DB7DA", shade * cap * 0.5)


def specks(img, count, seed):
    rnd = random.Random(seed)
    layer = Image.new("L", (N, N), 0)
    d = ImageDraw.Draw(layer)
    placed = 0
    while placed < count:
        x, y, r = rnd.uniform(40, N - 40), rnd.uniform(40, N - 40), rnd.uniform(3, 10)
        if math.hypot(x - CX, y - CY) < R + 50:
            continue
        d.ellipse((x - r, y - r, x + r, y + r), fill=int(rnd.uniform(120, 230)))
        placed += 1
    return over(img, "#FFFFFF", np.asarray(layer.filter(ImageFilter.GaussianBlur(0.8)), dtype=np.float32) / 255)


def waves(img):
    bands = np.zeros((N, N), dtype=np.float32)
    for k, (y0, amp, alpha) in enumerate([(CY + 70, 16, 0.42), (CY + 140, 14, 0.3)]):
        wave = y0 + amp * np.sin(xx / 38 + k * 1.7)
        bands = np.maximum(bands, ((yy > wave) & (yy < wave + 22)) * alpha)
    return over(img, "#FFFFFF", blur(bands * orb_mask, 1.2))


def ring(img, colour_back, colour_front):
    def layer(start, end, colour):
        big = Image.new("L", (N * 2, N * 2), 0)
        w, h = 470 * 2, 140 * 2
        ImageDraw.Draw(big).arc((N - w, N - h, N + w, N + h), start, end, fill=255, width=34)
        big = big.rotate(-20, resample=Image.BICUBIC, center=(N, N))
        return np.asarray(big.resize((N, N), Image.LANCZOS), dtype=np.float32) / 255, colour
    back, c1 = layer(180, 360, colour_back)
    front, c2 = layer(0, 180, colour_front)
    return back, c1, front, c2


ICONS = {
    "Christmas": dict(bg=("#14503A", "#06251B"), orb=("#FF9AA6", "#FF4D5E", "#A5122B"), glow="#FF4D5E", extras=("cap", "specks")),
    "Beach": dict(bg=("#7FDDE6", "#FFE9BD"), orb=("#9AF3F0", "#00A9B5", "#04667A"), glow="#FFFFFF", extras=("waves",), glow_strength=0.35),
    "Future": dict(bg=("#1C0B3D", "#05020F"), orb=("#FFA6EE", "#FF3DCB", "#7A1796"), glow="#FF3DCB", extras=("ring",)),
    "Graphite": dict(bg=("#F4F4F6", "#D2D3D9"), orb=("#B4B4BA", "#58585D", "#1C1C1E"), glow="#8E8E93", glow_strength=0.35),
    "Sunset": dict(bg=("#3B1D6E", "#FF8A4C"), orb=("#FFE6B8", "#FF6A5C", "#B3185A"), glow="#FFB36B"),
}


def draw(spec):
    img = vertical(*spec["bg"])
    extras = spec.get("extras", ())
    if "specks" in extras:
        img = specks(img, 70, 7)
    ring_parts = None
    if "ring" in extras:
        ring_parts = ring(img, "#2B9FD0", "#7BF0FF")
        img = over(img, ring_parts[1], ring_parts[0] * 0.9)
    img = orb(img, *spec["orb"], spec["glow"], spec.get("glow_strength", 0.55))
    if "cap" in extras:
        img = snow_cap(img)
    if "waves" in extras:
        img = waves(img)
    if ring_parts:
        img = over(img, ring_parts[3], ring_parts[2])
    return Image.fromarray(np.clip(img, 0, 255).astype(np.uint8), "RGB")


def write(folder, filename, image, contents):
    folder.mkdir(parents=True, exist_ok=True)
    image.save(folder / filename, optimize=True)
    (folder / "Contents.json").write_text(json.dumps(contents, indent=2) + "\n")


def main():
    info = {"author": "xcode", "version": 1}
    for name, spec in ICONS.items():
        image = draw(spec)
        write(ASSETS / f"AppIcon-{name}.appiconset", f"AppIcon-{name}.png", image, {
            "images": [{"filename": f"AppIcon-{name}.png", "idiom": "universal", "platform": "ios", "size": "1024x1024"}],
            "info": info,
        })
        write(ASSETS / f"IconPreview-{name}.imageset", f"IconPreview-{name}.png", image.resize((256, 256), Image.LANCZOS), {
            "images": [{"filename": f"IconPreview-{name}.png", "idiom": "universal"}],
            "info": info,
        })
    standard = Image.open(ASSETS / "AppIcon.appiconset/AppIcon.png").convert("RGB").resize((256, 256), Image.LANCZOS)
    write(ASSETS / "IconPreview-Plasma.imageset", "IconPreview-Plasma.png", standard, {
        "images": [{"filename": "IconPreview-Plasma.png", "idiom": "universal"}],
        "info": info,
    })


if __name__ == "__main__":
    main()
