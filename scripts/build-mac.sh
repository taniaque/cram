#!/bin/bash
# Builds Cram.app, packs it as out/Cram.zip, and photographs its screens in light and dark mode.
set -euo pipefail
cd "$(dirname "$0")/.."
export PATH="$HOME/xcodegen/bin:$PATH"
command -v xcodegen >/dev/null || brew install --quiet xcodegen
rm -rf build out && mkdir -p out/screenshots
xcodegen generate --quiet
xcodebuild -version
xcodebuild -project Cram.xcodeproj -scheme Cram -configuration Release -derivedDataPath build \
  -destination 'generic/platform=macOS' ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO \
  -quiet build
app=build/Build/Products/Release/Cram.app
codesign --verify --deep --strict "$app"
lipo -archs "$app/Contents/MacOS/Cram"
ditto -c -k --keepParent "$app" out/Cram.zip

# The app shows one screen after the other and prints "window <number> <name>"; each is photographed as it stands.
# If it has not finished after two and a half minutes, note what it was doing and stop it.
mkfifo build/lines
while read -r word number name; do
  echo "$word $number $name"
  [ "$word" != window ] || screencapture -x -o -l"$number" "out/screenshots/$name.png" || true
done < build/lines > out/snapshots.log 2>&1 &
reader=$!
"$app/Contents/MacOS/Cram" --snapshots -AppleShowScrollBars WhenScrolling > build/lines 2>&1 &
pid=$!
( sleep 150; sample "$pid" 3 -file out/screenshots/hang.txt >/dev/null 2>&1; kill "$pid" 2>/dev/null ) &
watch=$!
finished=yes; wait "$pid" || finished=no
kill "$watch" 2>/dev/null || true
wait "$reader" || true
cat out/snapshots.log
ls -l out/screenshots
swift scripts/screen-modes.swift || true

# Start it once as its owner would, take a picture of the screen, and see that it quits when asked.
open "$app"
sleep 8
screencapture -x out/screenshots/real-screen.png || true
osascript -e 'tell application id "io.github.taniaque.cram" to quit' || true
quits=no
for _ in $(seq 1 20); do pgrep -x Cram >/dev/null || { quits=yes; break; }; sleep 0.5; done
echo "pictures finished: $finished, quits when asked: $quits"
[ "$finished" = yes ] && [ "$quits" = yes ]
