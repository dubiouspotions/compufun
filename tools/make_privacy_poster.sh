#!/usr/bin/env bash
# Draws the employee notice on the right wall that customers' computers are private: the CompuFun
# logo (Godot/ui/logos/compufun_logo_red.png) on a red band, then the notice in bold red and black on
# white paper. Needs ImageMagick 7.
# The Right view shows the poster about 60 x 75 pixels of the 480 x 270 world buffer, so the key words
# (NOTICE, PRIVATE, MAIL) take the largest type, and a stroke fattens the letters so that the
# nearest-texel sampling keeps them.
# Usage: make_privacy_poster.sh Godot/materials/textures/privacy_poster.png
set -euo pipefail

[ $# -eq 1 ] || { echo "usage: $0 <out.png>" >&2; exit 2; }

root="$(cd "$(dirname "$0")/.." && pwd)"
font="$root/Godot/win95/theme/fonts/liberation_sans_bold.ttf"
logo="$root/Godot/ui/logos/compufun_logo_red.png"
red='#e30000'

# 400 x 480 matches the poster's 0.6 x 0.72 m quad in rooms/shop/shop.tscn.
magick -size 400x480 xc:white \
  -fill "$red" -draw 'rectangle 0,0 399,55' -draw 'rectangle 0,456 399,479' \
  \( "$logo" -resize x44 \) -gravity north -geometry +0+6 -composite \
  \( -background none -fill "$red" -stroke "$red" -strokewidth 2 -font "$font" -size 360x66 -gravity center label:'NOTICE' \) -gravity north -geometry +0+62 -composite \
  \( -background none -fill black -stroke black -strokewidth 2 -font "$font" -size 372x34 -gravity center label:'The contents of' \) -gravity north -geometry +0+132 -composite \
  \( -background none -fill black -stroke black -strokewidth 2 -font "$font" -size 372x34 -gravity center label:"customers' computers are" \) -gravity north -geometry +0+166 -composite \
  \( -background none -fill "$red" -stroke "$red" -strokewidth 3 -font "$font" -size 380x82 -gravity center label:'PRIVATE!' \) -gravity north -geometry +0+204 -composite \
  \( -background none -fill black -stroke black -strokewidth 2 -font "$font" -size 372x34 -gravity center label:'Under no circumstances' \) -gravity north -geometry +0+292 -composite \
  \( -background none -fill black -stroke black -strokewidth 2 -font "$font" -size 372x34 -gravity center label:"read a customer's" \) -gravity north -geometry +0+326 -composite \
  \( -background none -fill "$red" -stroke "$red" -strokewidth 3 -font "$font" -size 300x80 -gravity center label:'MAIL!' \) -gravity north -geometry +0+364 -composite \
  -strip -define png:color-type=2 "$1"
