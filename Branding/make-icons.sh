#!/usr/bin/env bash
# Re-renders the app icon from icon.svg and installs it in the asset catalog.
# Needs: rsvg-convert (librsvg) and ImageMagick's `convert`.
set -euo pipefail
cd "$(dirname "$0")"

tmp="$(mktemp -t jackdaw-icon.XXXXXX).png"
rsvg-convert -w 1024 -h 1024 icon.svg -o "$tmp"
# App Store / iOS icons must not contain an alpha channel.
convert "$tmp" -alpha off -strip icon-1024.png
rm -f "$tmp"

dest="../App/Resources/Assets.xcassets/AppIcon.appiconset"
mkdir -p "$dest"
cp icon-1024.png "$dest/AppIcon.png"

rsvg-convert -w 512 -h 512 mark.svg -o mark-512.png
echo "Rendered icon-1024.png, mark-512.png and updated $dest"
