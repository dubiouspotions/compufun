#!/usr/bin/env bash
# Draws the tile of the retired accountant's Win95 wallpaper: Win95's Pinstripe in its olive and
# grey, but as thin stripes on black, so that the white names of the desktop icons stay readable.
# Needs ImageMagick 7.
# Usage: make_dark_pinstripe.sh Godot/customers/retired_accountant/dark_pinstripe.png
set -euo pipefail

[ $# -eq 1 ] || { echo "usage: $0 <out.png>" >&2; exit 2; }

magick -size 32x32 xc:black \
  -fill '#808000' -draw 'line 0,0 0,31' -draw 'line 8,0 8,31' -draw 'line 16,0 16,31' -draw 'line 24,0 24,31' \
  -fill '#808080' -draw 'line 4,0 4,31' -draw 'line 12,0 12,31' -draw 'line 20,0 20,31' -draw 'line 28,0 28,31' \
  -strip -define png:color-type=2 "$1"
