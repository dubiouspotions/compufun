#!/usr/bin/env bash
# Renders each module (.mod, .xm, .s3m, .it) in a songs folder to a mono OGG of about 80 kbit/s
# beside it, which the game plays: Godot plays no modules. openmpt123 renders 0.1 s past the song's
# end. The sample rate must match TrackerModule.RENDER_RATE: libopenmpt rounds each tick down to
# whole samples, and CompuTrack's row times follow it.
# Needs openmpt123, ffmpeg and oggenc (brew install libopenmpt ffmpeg vorbis-tools).
# Usage: render_modules.sh [songs folder]
#   default: Godot/compufun_db/tracker/songs (CompuTrack's); the test songs are in Godot/tests/songs
set -euo pipefail

dir="${1:-$(cd "$(dirname "$0")/.." && pwd)/Godot/compufun_db/tracker/songs}"
work="$(mktemp -d)"
cleanup() { rm -f "$work"/*; rmdir "$work"; }
trap cleanup EXIT

shopt -s nullglob nocaseglob
modules=("$dir"/*.mod "$dir"/*.xm "$dir"/*.s3m "$dir"/*.it)
[ ${#modules[@]} -gt 0 ] || { echo "no modules in $dir" >&2; exit 1; }

for module in "${modules[@]}"; do
	name="$(basename "$module")"
	out="${module%.*}.ogg"
	cp "$module" "$work/$name"
	openmpt123 --render --output-type wav --channels 1 --samplerate 44100 --no-float --quiet --force "$work/$name"
	ffmpeg -hide_banner -loglevel error -i "$work/$name.wav" -map_metadata -1 -fflags +bitexact -c:a pcm_s16le -f wav - |
		oggenc --quiet --bitrate 80 -o "$out" -
	echo "$out"
done
