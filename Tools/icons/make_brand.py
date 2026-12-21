#!/usr/bin/env python3
"""Draws Cidrio's logo as SVG and renders every icon, the banner and the
social preview with Chromium (Playwright).

    python3 Tools/icons/make_brand.py

Writes:
  Branding/*.svg, Branding/banner.png, Branding/social-preview.png
  App/Resources/Assets.xcassets/AppIcon*.appiconset and IconPreview-*.imageset

The mark is a "C" ring with bubbles rising from its opening: C for Cider, the
fizz for the drink, and the bubble leaving the ring for a remote. It is original
artwork and uses no SF Symbols.
"""
import json
import math
from pathlib import Path

from PIL import Image
from playwright.sync_api import sync_playwright

ROOT = Path(__file__).resolve().parents[2]
BRAND = ROOT / "Branding"
ASSETS = ROOT / "App/Resources/Assets.xcassets"

# name -> palette. ring = (light, mid, deep), bubble = (light, deep), bg = (top, bottom)
PALETTES = {
    "light": dict(bg=("#FFFFFF", "#DCEBFF"), ring=("#7CC4FF", "#1A82FF", "#0B4FD6"),
                  bubble=("#FFD27A", "#FF8F1F"), small=("#7CC4FF", "#1A82FF"), glow=None, glow_op=0),
    "dark": dict(bg=("#0B1530", "#03060E"), ring=("#9AD3FF", "#3A93FF", "#1459E0"),
                 bubble=("#FFD98A", "#FF9A2E"), small=("#9AD3FF", "#3A93FF"), glow="#0A84FF", glow_op=0.55),
    "christmas": dict(bg=("#14503A", "#06251B"), ring=("#FFB0B8", "#FF4D5E", "#A5122B"),
                      bubble=("#FFFFFF", "#CFE3FF"), small=("#FFB0B8", "#FF4D5E"), glow="#FF4D5E", glow_op=0.4, specks=True),
    "beach": dict(bg=("#7FDDE6", "#FFE9BD"), ring=("#A4F6F2", "#00A9B5", "#04667A"),
                  bubble=("#FFC9A8", "#FF7F5C"), small=("#A4F6F2", "#00A9B5"), glow="#FFFFFF", glow_op=0.35),
    "future": dict(bg=("#1C0B3D", "#05020F"), ring=("#FFB0F0", "#FF3DCB", "#7A1796"),
                   bubble=("#B8FFFF", "#2CD9FF"), small=("#FFB0F0", "#FF3DCB"), glow="#FF3DCB", glow_op=0.5, neon=True),
    "graphite": dict(bg=("#F4F4F6", "#D2D3D9"), ring=("#B8B8BE", "#58585D", "#1C1C1E"),
                     bubble=("#FFFFFF", "#C9C9CF"), small=("#B8B8BE", "#58585D"), glow="#8E8E93", glow_op=0.3),
    "sunset": dict(bg=("#3B1D6E", "#FF8A4C"), ring=("#FFEBC4", "#FF6A5C", "#B3185A"),
                   bubble=("#FFF6DD", "#FFC27A"), small=("#FFEBC4", "#FF6A5C"), glow="#FFB36B", glow_op=0.45),
}

# Geometry of the mark on a 1024 canvas.
CX, CY, R, W = 466, 512, 232, 118
# Visual centre of the mark: the ring plus the bubbles, so the logo sits centred.
VBX, VBY = CX + 100 - 420, CY - 320
GAP = 38  # degrees either side of the opening, which faces right


def mark(p, uid, shadow=True):
    """The logo, as SVG elements for a 1024x1024 canvas."""
    a0, a1 = math.radians(GAP), math.radians(360 - GAP)
    sx, sy = CX + R * math.cos(a0), CY + R * math.sin(a0)
    ex, ey = CX + R * math.cos(a1), CY + R * math.sin(a1)
    # The arc runs the long way round, through the left.
    arc = f"M {ex:.1f} {ey:.1f} A {R} {R} 0 1 0 {sx:.1f} {sy:.1f}"
    # Highlight along the upper-left of the ring.
    h0, h1 = math.radians(205), math.radians(285)
    hx0, hy0 = CX + R * math.cos(h0), CY + R * math.sin(h0)
    hx1, hy1 = CX + R * math.cos(h1), CY + R * math.sin(h1)
    shine = f"M {hx0:.1f} {hy0:.1f} A {R} {R} 0 0 1 {hx1:.1f} {hy1:.1f}"
    rl, rm, rd = p["ring"]
    bl, bd = p["bubble"]
    sl, sd = p["small"]
    return f"""
  <defs>
    <linearGradient id="ring{uid}" x1="0.1" y1="0" x2="0.9" y2="1">
      <stop offset="0" stop-color="{rl}"/><stop offset="0.5" stop-color="{rm}"/><stop offset="1" stop-color="{rd}"/>
    </linearGradient>
    <radialGradient id="big{uid}" cx="0.35" cy="0.3" r="0.8">
      <stop offset="0" stop-color="{bl}"/><stop offset="1" stop-color="{bd}"/>
    </radialGradient>
    <radialGradient id="sm{uid}" cx="0.35" cy="0.3" r="0.8">
      <stop offset="0" stop-color="{sl}"/><stop offset="1" stop-color="{sd}"/>
    </radialGradient>
    <filter id="blur{uid}" x="-50%" y="-50%" width="200%" height="200%"><feGaussianBlur stdDeviation="14"/></filter>
    <filter id="drop{uid}" x="-30%" y="-30%" width="160%" height="160%"><feGaussianBlur stdDeviation="22"/></filter>
  </defs>
  {f'<path d="{arc}" fill="none" stroke="#000" stroke-opacity="0.28" stroke-width="{W}" stroke-linecap="round" transform="translate(0 18)" filter="url(#drop{uid})"/>' if shadow else ''}
  <path d="{arc}" fill="none" stroke="url(#ring{uid})" stroke-width="{W}" stroke-linecap="round"/>
  <path d="{shine}" fill="none" stroke="#fff" stroke-opacity="0.55" stroke-width="{W * 0.22:.0f}" stroke-linecap="round" transform="translate(0 0)" filter="url(#blur{uid})"/>
  <circle cx="{CX + 272}" cy="{CY}" r="58" fill="url(#big{uid})"/>
  <ellipse cx="{CX + 254}" cy="{CY - 22}" rx="22" ry="14" fill="#fff" opacity="0.6" transform="rotate(-30 {CX + 254} {CY - 22})"/>
  <circle cx="{CX + 372}" cy="{CY - 112}" r="30" fill="url(#sm{uid})"/>
  <circle cx="{CX + 364}" cy="{CY - 122}" r="9" fill="#fff" opacity="0.55"/>
  <circle cx="{CX + 430}" cy="{CY - 208}" r="17" fill="url(#sm{uid})" opacity="0.9"/>
"""


def background(p, uid):
    top, bottom = p["bg"]
    out = f"""
  <defs><linearGradient id="bg{uid}" x1="0" y1="0" x2="0" y2="1">
    <stop offset="0" stop-color="{top}"/><stop offset="1" stop-color="{bottom}"/></linearGradient>
    <filter id="halo{uid}" x="-60%" y="-60%" width="220%" height="220%"><feGaussianBlur stdDeviation="70"/></filter></defs>
  <rect width="1024" height="1024" fill="url(#bg{uid})"/>"""
    if p.get("glow"):
        out += f'\n  <circle cx="{CX + 40}" cy="{CY}" r="300" fill="{p["glow"]}" opacity="{p["glow_op"]}" filter="url(#halo{uid})"/>'
    if p.get("specks"):
        import random
        rnd = random.Random(7)
        for _ in range(60):
            x, y, r = rnd.uniform(30, 994), rnd.uniform(30, 994), rnd.uniform(3, 9)
            if math.hypot(x - CX, y - CY) < 300:
                continue
            out += f'\n  <circle cx="{x:.0f}" cy="{y:.0f}" r="{r:.1f}" fill="#fff" opacity="{rnd.uniform(0.35, 0.85):.2f}"/>'
    if p.get("neon"):
        out += f'\n  <ellipse cx="{CX + 20}" cy="{CY}" rx="440" ry="150" transform="rotate(-18 {CX + 20} {CY})" fill="none" stroke="#7BF0FF" stroke-width="12" opacity="0.8"/>'
    return out


def icon_svg(name):
    p = PALETTES[name]
    return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1024 1024" width="1024" height="1024">{background(p, name)}{mark(p, name)}\n</svg>\n'


def logo_svg():
    """The mark alone on a transparent background, for docs and the website."""
    p = PALETTES["light"]
    return f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="{VBX} {VBY} 840 640" width="840" height="640">{mark(p, "logo", shadow=False)}\n</svg>\n'


def banner_html(width, height, big):
    """Banner or social preview. `big` is the 1280x640 layout."""
    p = PALETTES["dark"]
    mark_svg = f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="{VBX} {VBY} 840 640">{mark(p, "b", shadow=False)}</svg>'
    size = 440 if big else 230
    title = 150 if big else 88
    tag = 44 if big else 30
    chips = "<div class='chips'>" + "".join(f"<span>{c}</span>" for c in
            ["Synced lyrics", "Up Next queue", "Your library", "Liquid Glass"]) + "</div>" if big else ""
    return f"""<!doctype html><html><head><meta charset="utf-8"><style>
  * {{ box-sizing: border-box; margin: 0; }}
  body {{ width: {width}px; height: {height}px; overflow: hidden; font-family: 'Inter', sans-serif; color: #fff;
    background: radial-gradient(900px 500px at 22% 55%, rgba(10,132,255,.55), rgba(10,132,255,0) 70%),
                radial-gradient(700px 400px at 95% 10%, rgba(255,154,46,.22), rgba(255,154,46,0) 70%),
                linear-gradient(180deg, #0B1530, #03060E);
    display: flex; align-items: center; justify-content: {'flex-start' if big else 'center'}; gap: {70 if big else 44}px; padding: 0 {110 if big else 90}px; }}
  .mark {{ width: {size}px; flex: none; }}
  h1 {{ font-size: {title}px; font-weight: 800; letter-spacing: -0.04em; line-height: 1; }}
  p {{ font-size: {tag}px; font-weight: 500; color: rgba(255,255,255,.72); margin-top: {22 if big else 12}px; letter-spacing: -0.01em; }}
  .chips {{ display: flex; gap: 14px; margin-top: 44px; flex-wrap: wrap; }}
  .chips span {{ font-size: 25px; font-weight: 600; padding: 10px 22px; border-radius: 99px;
    background: rgba(255,255,255,.1); border: 1px solid rgba(255,255,255,.18); }}
</style></head><body>
  <div class="mark">{mark_svg}</div>
  <div><h1>Cidrio</h1><p>An iPhone remote for Cider</p>{chips}</div>
</body></html>"""


def write_assets(name, png_path):
    """Put a rendered icon into the asset catalog."""
    info = {"author": "xcode", "version": 1}
    image = Image.open(png_path).convert("RGB")
    if name in ("light", "dark"):
        folder = ASSETS / "AppIcon.appiconset"
        folder.mkdir(parents=True, exist_ok=True)
        image.save(folder / ("AppIcon.png" if name == "light" else "AppIcon-Dark.png"), optimize=True)
        (folder / "Contents.json").write_text(json.dumps({
            "images": [
                {"filename": "AppIcon.png", "idiom": "universal", "platform": "ios", "size": "1024x1024"},
                {"appearances": [{"appearance": "luminosity", "value": "dark"}], "filename": "AppIcon-Dark.png",
                 "idiom": "universal", "platform": "ios", "size": "1024x1024"},
            ], "info": info}, indent=2) + "\n")
        if name == "light":
            write_preview("Cidrio", image)
        return
    title = name.capitalize()
    folder = ASSETS / f"AppIcon-{title}.appiconset"
    folder.mkdir(parents=True, exist_ok=True)
    image.save(folder / f"AppIcon-{title}.png", optimize=True)
    (folder / "Contents.json").write_text(json.dumps({
        "images": [{"filename": f"AppIcon-{title}.png", "idiom": "universal", "platform": "ios", "size": "1024x1024"}],
        "info": info}, indent=2) + "\n")
    write_preview(title, image)


def write_preview(title, image):
    info = {"author": "xcode", "version": 1}
    folder = ASSETS / f"IconPreview-{title}.imageset"
    folder.mkdir(parents=True, exist_ok=True)
    image.resize((256, 256), Image.LANCZOS).save(folder / f"IconPreview-{title}.png", optimize=True)
    (folder / "Contents.json").write_text(json.dumps({
        "images": [{"filename": f"IconPreview-{title}.png", "idiom": "universal"}], "info": info}, indent=2) + "\n")


def main():
    BRAND.mkdir(exist_ok=True)
    tmp = Path("/tmp/claude-0/scratch")
    tmp.mkdir(parents=True, exist_ok=True)
    (BRAND / "logo.svg").write_text(logo_svg())
    with sync_playwright() as pw:
        browser = pw.chromium.launch()
        page = browser.new_page(viewport={"width": 1024, "height": 1024}, device_scale_factor=1)
        for name in PALETTES:
            svg = icon_svg(name)
            if name in ("light", "dark"):
                (BRAND / f"icon-{name}.svg").write_text(svg)
            page.set_content(f"<body style='margin:0'>{svg}</body>")
            out = tmp / f"icon-{name}.png"
            page.screenshot(path=str(out), clip={"x": 0, "y": 0, "width": 1024, "height": 1024})
            write_assets(name, out)
        for file, (w, h, big) in {"banner.png": (1280, 320, False), "social-preview.png": (1280, 640, True)}.items():
            page = browser.new_page(viewport={"width": w, "height": h}, device_scale_factor=1)
            page.set_content(banner_html(w, h, big))
            page.wait_for_timeout(300)
            page.screenshot(path=str(BRAND / file))
        browser.close()


if __name__ == "__main__":
    main()
