#!/usr/bin/env bash
# Renders icon-light.svg and icon-dark.svg into the asset catalog.
# Needs rsvg-convert (librsvg) and ImageMagick's `convert`.
set -euo pipefail
cd "$(dirname "$0")"

dest="../App/Resources/Assets.xcassets/AppIcon.appiconset"
mkdir -p "$dest"
for variant in light dark; do
  name=$([ "$variant" = light ] && echo AppIcon.png || echo AppIcon-Dark.png)
  tmp="$(mktemp).png"
  rsvg-convert -w 1024 -h 1024 "icon-$variant.svg" -o "$tmp"
  # iOS icons must not carry an alpha channel.
  convert "$tmp" -alpha off -strip "$dest/$name"
  rm -f "$tmp"
done
echo "Updated $dest"
