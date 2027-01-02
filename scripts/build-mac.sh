#!/bin/bash
# Builds Allies.app, packs it as out/Allies.zip, and photographs its screens in light and dark mode.
set -euo pipefail
cd "$(dirname "$0")/.."
export PATH="$HOME/xcodegen/bin:$PATH"
# Stops a command that does not end by itself after so many seconds, since one that waits for the screen can hang.
limit() { perl -e 'alarm shift; exec @ARGV' "$@"; }
stage() { echo "$(date +%T) $*"; }
command -v xcodegen >/dev/null || brew install --quiet xcodegen
rm -rf build out && mkdir -p out/screenshots
xcodegen generate --quiet
xcodebuild -version
stage building
limit 780 xcodebuild -project Allies.xcodeproj -scheme Allies -configuration Release -derivedDataPath build \
  -destination 'generic/platform=macOS' ARCHS=arm64 -quiet build
app=build/Build/Products/Release/Allies.app
codesign --verify --deep --strict "$app"
# The app its owner uses is closed to other programs: no debugger rights, and the hardened runtime is on.
# Only its picture helper may go online, and that one may do nothing else.
rights() { codesign -d --entitlements - --xml "$1" 2>/dev/null | grep -o 'com\.apple\.security\.[a-z.-]*' | sort | tr '\n' ' '; }
closed() { # program, the rights it is meant to have
  signature=$(codesign -d --verbose=2 "$1" 2>&1)
  [ "$(rights "$1")" = "$2" ] && grep -q 'flags=.*runtime' <<< "$signature" \
    || { echo "error: $1 is not closed as it should be: $(rights "$1")"; echo "$signature"; exit 1; }
}
closed "$app" "com.apple.security.app-sandbox com.apple.security.files.user-selected.read-write com.apple.security.personal-information.addressbook "
closed "$app/Contents/XPCServices/AlliesPictures.xpc" "com.apple.security.app-sandbox com.apple.security.network.client "
for program in "$app/Contents/MacOS/Allies" "$app/Contents/XPCServices/AlliesPictures.xpc/Contents/MacOS/AlliesPictures"; do
  [ "$(lipo -archs "$program")" = arm64 ] || { echo "error: $program is not for Apple silicon only"; exit 1; }
done
ditto -c -k --keepParent "$app" out/Allies.zip

# The app shows one screen after the other and prints "window <number> <name>"; each is photographed as it stands.
# If it has not finished after two and a half minutes, note what it was doing and stop it.
photograph() { # folder, and what to show
  folder=$1; shift
  mkdir -p "$folder"; rm -f build/lines; mkfifo build/lines
  while read -r word number name; do
    echo "$word $number $name"
    [ "$word" != window ] || limit 15 screencapture -x -o -l"$number" "$folder/$name.png" || true
  done < build/lines > build/photographs.log 2>&1 &
  reader=$!
  "$app/Contents/MacOS/Allies" -AppleShowScrollBars WhenScrolling "$@" > build/lines 2>&1 &
  pid=$!
  ( sleep 150; limit 40 sudo -n sample "$pid" 3 -file "$folder/hang.txt" >/dev/null 2>&1; kill -9 "$pid" 2>/dev/null ) &
  watch=$!
  finished=yes; wait "$pid" || finished=no
  kill "$watch" 2>/dev/null || true
  wait "$reader" || true
  cat build/photographs.log
  ls -l "$folder"
}
# The pages for the App Store are only needed once. Nothing depends on them, so they cannot end the build.
if [ "$(sw_vers -productVersion | cut -d. -f1)" = 26 ]; then
  stage "photographing for the App Store"
  photograph out/screenshots/store --snapshots --store
  [ "$finished" = yes ] || echo "warning: not every picture for the App Store was taken"
fi
stage photographing
photograph out/screenshots --snapshots

# Start it once as its owner would, take a picture of the screen, and see that it quits when asked.
stage opening
limit 60 open "$app" || true
sleep 8
limit 15 screencapture -x out/screenshots/real-screen.png || true
limit 30 osascript -e 'tell application id "io.github.taniaque.allies" to quit' || true
quits=no
for _ in $(seq 1 20); do pgrep -x Allies >/dev/null || { quits=yes; break; }; sleep 0.5; done
limit 170 scripts/check-assistant.sh "$app"
stage done
[ "$quits" = yes ] || { limit 40 sudo -n sample Allies 3 -file out/screenshots/hang-quit.txt >/dev/null 2>&1 || true; pkill -9 -x Allies || true; }
echo "pictures finished: $finished, quits when asked: $quits"
[ "$finished" = yes ] && [ "$quits" = yes ]
