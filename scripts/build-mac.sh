#!/bin/bash
# Builds Cram.app, saves screenshots in light and dark mode, and packs the app as out/Cram.zip.
set -euo pipefail
cd "$(dirname "$0")/.."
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
# Stop the app if it has not finished by itself after two minutes.
"$app/Contents/MacOS/Cram" --snapshots > out/snapshots.log 2>&1 &
pid=$!
( sleep 120; kill "$pid" 2>/dev/null ) &
wait "$pid" || true
cat out/snapshots.log
folder=$(sed -n 's/^snapshots: //p' out/snapshots.log)
cp "$folder"/*.png out/screenshots/
ls -l out/screenshots
ditto -c -k --keepParent "$app" out/Cram.zip
