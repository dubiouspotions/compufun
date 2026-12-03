#!/usr/bin/env bash
# Draws the skater bro's day-7 wallpaper: the Cambion symbol in dark red, centred on blood red, so
# that the white names of the desktop icons stay readable. Needs ImageMagick 7. Run from the repo root.
# Usage: tools/make_cambion_wallpaper.sh
set -euo pipefail

SYMBOL=Godot/corruption/logo_cambion/cambion_symbol.png
OUT=Godot/customers/skater_bro/cambion_blood.png
BLOOD='#6e0808'   # the backdrop; 0703_skater_bro.setup gives the desktop the same colour
DARK='#2a0202'    # the symbol

[ -f "$SYMBOL" ] || { echo "$0: no Cambion symbol at $SYMBOL" >&2; exit 1; }
# The symbol is white on transparent: its alpha is the shape.
magick -size 640x480 "xc:$BLOOD" \
  \( "$SYMBOL" -resize x320 -fill "$DARK" -colorize 100 \) -gravity center -composite \
  -depth 8 -strip -define png:color-type=2 "$OUT"
