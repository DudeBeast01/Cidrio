# Plasma Remote brand

Simple on purpose: one blue orb.

| Token | Value |
|---|---|
| Accent (light) | `#007AFF` |
| Accent (dark) | `#0A84FF` |

- `icon-light.svg`: the light icon, a blue orb on a white-to-pale-blue field.
- `icon-dark.svg`: the dark icon, a brighter orb with a glow on deep navy.
- `make-icons.sh` renders both into the asset catalog (`AppIcon.png` and `AppIcon-Dark.png`, 1024², no alpha). iOS switches between them with the system appearance.
- The Home Screen name is **Plasma**; the project name is **Plasma Remote**.
- The accent lives in `App/Resources/Assets.xcassets/AccentColor.colorset`, so the whole app follows it.

All artwork is original. Don't use SF Symbols in the icon or logo (Apple's licence).
