#!/bin/bash
# Runs the owner's journeys against the real app, keeping pictures of anything that fails.
set -euo pipefail
cd "$(dirname "$0")/.."
export PATH="$HOME/xcodegen/bin:$PATH"
mkdir -p out/screenshots/failures
rm -rf build-tests out/tests.xcresult out/tests.log
xcodegen generate --quiet
arch="$(uname -m)"
echo "Testing CramUITests for $arch"
status=0
# Leave a minute for xcresulttool and startup within the eight-minute limit.
xcodebuild test -project Cram.xcodeproj -scheme CramUITests -configuration Debug \
  -derivedDataPath build-tests -resultBundlePath out/tests.xcresult \
  -destination "platform=macOS,arch=$arch" ARCHS="$arch" ONLY_ACTIVE_ARCH=YES \
  > out/tests.log 2>&1 &
test_pid=$!
( sleep 420; kill "$test_pid" 2>/dev/null; sleep 5; kill -9 "$test_pid" 2>/dev/null || true ) &
watch_pid=$!
wait "$test_pid" || status=$?
kill "$watch_pid" 2>/dev/null || true
wait "$watch_pid" 2>/dev/null || true
# The complete log stays on disk; the screen shows only failures and the summary.
awk '/error:|Test Case .* failed|\*\* TEST (FAILED|EXECUTE FAILED)|^Test Suite .* failed|^[[:space:]]*Executed [0-9]+ tests/ { print }' out/tests.log
if [ "$status" -ne 0 ]; then
  xcrun xcresulttool export attachments --path out/tests.xcresult \
    --output-path out/screenshots/failures &
  export_pid=$!
  ( sleep 20; kill -9 "$export_pid" 2>/dev/null || true ) &
  export_watch_pid=$!
  wait "$export_pid" || true
  kill "$export_watch_pid" 2>/dev/null || true
  wait "$export_watch_pid" 2>/dev/null || true
  echo "UI tests failed ($status). Full log: out/tests.log; pictures: out/screenshots/failures"
else
  echo "UI tests passed. Full log: out/tests.log"
fi
exit "$status"
