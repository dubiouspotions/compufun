#!/usr/bin/env bash
# Draws the employee notice in the storage room that customers' computers are private: the CompuFun
# logo (Godot/ui/logos/compufun_logo_red.png) and NOTICE on a red band, then the notice in bold red
# and black capitals on white paper. Needs ImageMagick 7.
# The Storage view shows the poster about 105 x 110 pixels of the 480 x 270 world buffer, so the notice is
# four short lines that each fill the width, and a stroke fattens the letters so that the
# nearest-texel sampling keeps them whole.
# Usage: make_privacy_poster.sh Godot/materials/textures/privacy_poster.png
set -euo pipefail

[ $# -eq 1 ] || { echo "usage: $0 <out.png>" >&2; exit 2; }

root="$(cd "$(dirname "$0")/.." && pwd)"
font="$root/Godot/win95/theme/fonts/liberation_sans_bold.ttf"
logo="$root/Godot/ui/logos/compufun_logo_red.png"
red='#e30000'

# 400 x 480 matches the poster's 0.75 x 0.9 m quad in rooms/shop/shop.tscn.
magick -size 400x480 xc:white \
  -fill "$red" -draw 'rectangle 0,0 399,99' -draw 'rectangle 0,466 399,479' \
  \( "$logo" -resize x38 \) -gravity north -geometry +0+6 -composite \
  \( -background none -fill white -stroke white -strokewidth 3 -font "$font" -size 360x50 -gravity center label:'NOTICE' \) -gravity north -geometry +0+46 -composite \
  \( -background none -fill black -stroke black -strokewidth 4 -font "$font" -size 384x84 -gravity center label:'CUSTOMER PCs' \) -gravity north -geometry +0+106 -composite \
  \( -background none -fill "$red" -stroke "$red" -strokewidth 4 -font "$font" -size 384x84 -gravity center label:'ARE PRIVATE!' \) -gravity north -geometry +0+194 -composite \
  \( -background none -fill black -stroke black -strokewidth 4 -font "$font" -size 384x84 -gravity center label:'NEVER READ' \) -gravity north -geometry +0+288 -composite \
  \( -background none -fill "$red" -stroke "$red" -strokewidth 4 -font "$font" -size 384x84 -gravity center label:'THEIR MAIL!' \) -gravity north -geometry +0+376 -composite \
  -strip -define png:color-type=2 "$1"
