#!/bin/bash
# Films the demo from the app's own views and turns it into docs/demo.gif. Needs ffmpeg.
set -euo pipefail
cd "$(dirname "$0")/.."

film="$(mktemp -d)"
trap 'rm -rf "$film"' EXIT

ETCETERA_FILM="$film" swift test --filter FilmTests
# The last frame is listed twice because ffmpeg ignores the final duration.
last="$(grep '^file' "$film/frames.txt" | tail -1)"
printf '\n%s\n' "$last" >> "$film/frames.txt"
ffmpeg -v error -y -f concat -i "$film/frames.txt" -vsync vfr \
    -vf "split[a][b];[a]palettegen=max_colors=96:stats_mode=diff[p];[b][p]paletteuse=dither=none:diff_mode=rectangle" \
    docs/demo.gif
echo "Made docs/demo.gif ($(du -h docs/demo.gif | cut -f1 | tr -d ' '))"
