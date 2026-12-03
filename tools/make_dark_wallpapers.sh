#!/usr/bin/env bash
# Draws darker versions of the stock Win95 wallpapers that customers use, so that the white names
# of the desktop icons stay readable. Needs ImageMagick 7. Run from the repo root.
# Usage: tools/make_dark_wallpapers.sh
set -euo pipefail

W=Godot/win95/wallpapers
C=Godot/customers

# <stock wallpaper> <out> <magick operators...>
make() {
  local in=$1 out=$2
  shift 2
  [ -f "$in" ] || { echo "$0: no wallpaper at $in" >&2; exit 1; }
  mkdir -p "$(dirname "$out")"
  magick "$in" "$@" -strip -define png:color-type=2 "$out"
}

make "$W/houndstooth.png" "$C/attractive_guy/dark_houndstooth.png" -modulate 40
make "$W/gold_weave.png" "$C/top_hat_man/dark_gold_weave.png" -modulate 40
# A brightness cut brings out stray colours in the clouds' palette, so map the grey to two blues.
make "$W/clouds.png" "$C/skater_bro/dark_clouds.png" -colorspace gray -auto-level +level-colors '#1c4a86','#6a86b0'
