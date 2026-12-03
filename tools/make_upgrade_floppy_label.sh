#!/usr/bin/env bash
# Draws the paper label of the young entrepreneur's boot floppy (parts/floppy.tres): "Win95 UPG
# 1/13" in black marker over two ruled lines. Needs ImageMagick 7.
# Usage: make_upgrade_floppy_label.sh Godot/materials/textures/upgrade_floppy_label.png
set -euo pipefail

[ $# -eq 1 ] || { echo "usage: $0 <out.png>" >&2; exit 2; }

font="$(cd "$(dirname "$0")/fonts" && pwd)/caveat_brush_regular.ttf"
ink='#18181e'
rule='#a9bcd9'

# 136 x 48 matches the label's print on props/floppy_disk.tscn.
magick -size 136x48 xc:'#f4f1e6' \
  -fill "$rule" -draw 'rectangle 3,24 132,24' -draw 'rectangle 3,45 132,45' \
  -font "$font" -fill "$ink" \
  -pointsize 26 -annotate -4x-4+5+22 'Win95 UPG' \
  -pointsize 25 -annotate -2x-2+66+44 '1/13' \
  -strip -depth 8 -define png:color-type=2 "$1"
