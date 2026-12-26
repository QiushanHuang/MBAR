#!/bin/bash
# Requires Xcode's Swift toolchain and ImageMagick 7.
set -euo pipefail
cd "$(dirname "$0")/.."
case "${1:-}" in
  en|zh) suffix="-$1" ;;
  "") suffix="" ;;
  *) echo "Usage: $0 [en|zh]" >&2; exit 1 ;;
esac
d=".build/shelf-tour$suffix"
mkdir -p "$d"
swiftc -parse-as-library Sources/MBARCore/ShelfAppearance.swift scripts/render-shelf-tour.swift -o "$d/render"
"$d/render" "$d/frames" "${1:-}"
# A fixed palette per scene pair avoids shimmer in the still portions of the sky.
for i in 0 1 2 3; do
  first=$(printf '%03d' $((i * 64)))
  magick "$d/frames/$first.png" -alpha off -colorspace sRGB +dither -colors 127 -unique-colors "$d/map$i.png"
done
for i in 0 1 2 3; do
  magick "$d/map$i.png" "$d/map$(((i+1)%4)).png" +append "$d/pair$i.png"
  frames=()
  for ((f=i*64; f<(i+1)*64; f++)); do
    frames+=("$(printf '%s/frames/%03d.png' "$d" "$f")")
  done
  magick -delay 4 -loop 0 "${frames[@]}" -alpha off +dither -remap "$d/pair$i.png" \
    -layers OptimizeFrame -layers OptimizeTransparency -strip "$d/part$i.gif"
done
magick "$d"/part{0,1,2,3}.gif -loop 0 -strip "$d/tour.gif"
cp "$d/tour.gif" "docs/images/shelf-tour$suffix.gif"
cp "$d/frames/000.png" "docs/images/shelf-tour$suffix.png"
