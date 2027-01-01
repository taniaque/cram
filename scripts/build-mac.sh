#!/bin/bash
# Builds Cram.app, packs it as out/Cram.zip, and photographs its screens in light and dark mode.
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
limit 780 xcodebuild -project Cram.xcodeproj -scheme Cram -configuration Release -derivedDataPath build \
  -destination 'generic/platform=macOS' ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO \
  -quiet build
app=build/Build/Products/Release/Cram.app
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
closed "$app/Contents/XPCServices/CramPictures.xpc" "com.apple.security.app-sandbox com.apple.security.network.client "
lipo -archs "$app/Contents/MacOS/Cram"
ditto -c -k --keepParent "$app" out/Cram.zip

# The app shows one screen after the other and prints "window <number> <name>"; each is photographed as it stands.
# If it has not finished after two and a half minutes, note what it was doing and stop it.
stage photographing
mkfifo build/lines
while read -r word number name; do
  echo "$word $number $name"
  [ "$word" != window ] || limit 15 screencapture -x -o -l"$number" "out/screenshots/$name.png" || true
done < build/lines > out/snapshots.log 2>&1 &
reader=$!
"$app/Contents/MacOS/Cram" -AppleShowScrollBars WhenScrolling --snapshots > build/lines 2>&1 &
pid=$!
( sleep 150; limit 40 sudo -n sample "$pid" 3 -file out/screenshots/hang.txt >/dev/null 2>&1; kill -9 "$pid" 2>/dev/null ) &
watch=$!
finished=yes; wait "$pid" || finished=no
kill "$watch" 2>/dev/null || true
wait "$reader" || true
cat out/snapshots.log
ls -l out/screenshots

# The App Store pages need finer pictures than this screen can show, so the app draws them itself.
if [ "$(sw_vers -productVersion | cut -d. -f1)" = 26 ] && [ "$(uname -m)" = arm64 ]; then
  stage "drawing store pictures"
  if mkdir -p out/screenshots/store \
    && limit 150 "$app/Contents/MacOS/Cram" -AppleShowScrollBars WhenScrolling --snapshots --store > build/store.txt 2>build/store.err \
    && python3 scripts/unpack-pictures.py build/store.txt out/screenshots/store; then
    :
  else
    echo "warning: the store pictures could not be drawn; here is what it said" >&2; tail -5 build/store.err >&2
  fi
fi

# Start it once as its owner would, take a picture of the screen, and see that it quits when asked.
stage opening
limit 60 open "$app" || true
sleep 8
limit 15 screencapture -x out/screenshots/real-screen.png || true
limit 30 osascript -e 'tell application id "io.github.taniaque.cram" to quit' || true
quits=no
for _ in $(seq 1 20); do pgrep -x Cram >/dev/null || { quits=yes; break; }; sleep 0.5; done
limit 170 scripts/check-assistant.sh "$app"
stage done
[ "$quits" = yes ] || { limit 40 sudo -n sample Cram 3 -file out/screenshots/hang-quit.txt >/dev/null 2>&1 || true; pkill -9 -x Cram || true; }
echo "pictures finished: $finished, quits when asked: $quits"
[ "$finished" = yes ] && [ "$quits" = yes ]
