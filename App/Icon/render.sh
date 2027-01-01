#!/bin/bash
# Draws icon.svg at every size the Mac asks for, and icon-small.svg at the smallest two. Needs Chromium: CHROMIUM=/path/to/chromium App/Icon/render.sh
set -euo pipefail
cd "$(dirname "$0")"
set=$(cd ../Sources/Assets.xcassets/AppIcon.appiconset && pwd)
page=$(mktemp -d)
trap 'rm -rf "$page"' EXIT
for size in 16 32 64 128 256 512 1024; do
  drawing=icon.svg; [ "$size" -gt 32 ] || drawing=icon-small.svg
  { echo '<style>*{margin:0}svg{display:block;width:100vw;height:100vh}</style>'; cat "$drawing"; } > "$page/icon.html"
  "${CHROMIUM:-/opt/pw-browsers/chromium}" --headless --no-sandbox --hide-scrollbars --default-background-color=00000000 \
    --force-device-scale-factor=1 --window-size=$size,$size --screenshot="$set/icon-$size.png" "file://$page/icon.html" 2>/dev/null
done
