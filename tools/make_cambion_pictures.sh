#!/usr/bin/env bash
# Draws the day-7 Cambion pictures from the Cambion symbol: the skater bro's wallpaper (dark red,
# centred on blood red, so that the white names of the desktop icons stay readable) and the hat
# guy's me_and_my_hat.bmp (pixel art, white on black). Needs ImageMagick 7. Run from the repo root.
# Usage: tools/make_cambion_pictures.sh
set -euo pipefail

SYMBOL=Godot/corruption/logo_cambion/cambion_symbol.png
WALLPAPER=Godot/customers/skater_bro/cambion_blood.png
BLOOD='#6e0808'   # the backdrop; 0703_skater_bro.setup gives the desktop the same colour
DARK='#2a0202'    # the symbol
PIXEL=Godot/customers/hat_guy/cambion_pixel.png   # the size of people/hat_guy/portrait_happy.png

[ -f "$SYMBOL" ] || { echo "$0: no Cambion symbol at $SYMBOL" >&2; exit 1; }
# The symbol is white on transparent: its alpha is the shape.
magick -size 640x480 "xc:$BLOOD" \
  \( "$SYMBOL" -resize x320 -fill "$DARK" -colorize 100 \) -gravity center -composite \
  -depth 8 -strip -define png:color-type=2 "$WALLPAPER"
mkdir -p "$(dirname "$PIXEL")"
# 2 x 2 screen pixels per art pixel; the threshold keeps only black and white.
magick -size 171x90 xc:black \
  \( "$SYMBOL" -alpha extract -resize x41 -threshold 50% -filter point -resize 200% \) -gravity center -composite \
  -depth 8 -strip -define png:color-type=2 "$PIXEL"
