#!/bin/bash
# Uses the real app as its owner does, on the Mac that built it, and keeps pictures of what failed.
set -euo pipefail
cd "$(dirname "$0")/.."
export PATH="$HOME/xcodegen/bin:$PATH"
mkdir -p out/failures
xcodegen generate --quiet
arch=$(uname -m)
xcodebuild test -project Cram.xcodeproj -scheme CramUITests -derivedDataPath build-tests \
  -resultBundlePath out/tests.xcresult -destination "platform=macOS,arch=$arch" ARCHS="$arch" \
  > out/failures/log.txt 2>&1 &
pid=$!
( sleep 540; kill "$pid" 2>/dev/null ) &
watch=$!
passed=yes; wait "$pid" || passed=no
kill "$watch" 2>/dev/null || true
grep -E "error:|Test Case .*(passed|failed)|Executed [0-9]+ tests|TEST (FAILED|SUCCEEDED)" out/failures/log.txt | sort -u || tail -40 out/failures/log.txt
[ "$passed" = yes ] || xcrun xcresulttool export attachments --path out/tests.xcresult --output-path out/failures || true
[ "$passed" = yes ]
