# Cidrio Remote brand

The mark is a "C" ring with bubbles rising from its opening: C for Cider, the fizz for the drink, and the bubble leaving the ring for a remote.

| Token | Value |
|---|---|
| Accent (light) | `#007AFF` |
| Accent (dark) | `#0A84FF` |
| Bubble | amber, `#FFD27A` to `#FF8F1F` |

- `logo.svg`: the mark alone, on a transparent background.
- `icon-light.svg` and `icon-dark.svg`: the standard icons. iOS switches between them with the system appearance.
- `banner.png` (1280x320): the README banner.
- `social-preview.png` (1280x640): the GitHub social preview (Settings > General > Social preview).
- The alternate icons (Christmas, Beach, 2099, Graphite, Sunset) use the same mark in other palettes.
- `python3 Tools/icons/make_brand.py` redraws all of it: the SVGs, every icon and in-app preview in the asset catalog, the banner and the social preview. It needs Pillow and Playwright (Chromium).
- The Home Screen name is **Cidrio**; the project name is **Cidrio Remote**.
- The accent lives in `App/Resources/Assets.xcassets/AccentColor.colorset`, so the whole app follows it.

All artwork is original. Don't use SF Symbols in the icon or logo (Apple's licence).
