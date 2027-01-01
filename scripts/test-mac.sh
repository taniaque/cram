#!/bin/bash
# Uses the real app as its owner does, on the Mac that built it, and keeps pictures of what failed.
set -euo pipefail
cd "$(dirname "$0")/.."
export PATH="$HOME/xcodegen/bin:$PATH"
mkdir -p out/failures
xcodegen generate --quiet
arch=$(uname -m)
xcodebuild test -project Allies.xcodeproj -scheme AlliesUITests -derivedDataPath build-tests \
  -resultBundlePath out/tests.xcresult -destination "platform=macOS,arch=$arch" ARCHS="$arch" \
  -test-timeouts-enabled YES -default-test-execution-time-allowance 120 -maximum-test-execution-time-allowance 120 \
  > out/failures/log.txt 2>&1 &
pid=$!
( sleep 1500; kill "$pid" 2>/dev/null ) &
watch=$!
# What the app is doing while the tests run tells why one of them hangs.
( n=0; while [ $n -lt 8 ] && sleep 30; do
    pid=$(pgrep -x Allies | head -1) || continue
    n=$((n + 1))
    sudo -n sample "$pid" 2 -file "out/failures/sample-$n.txt" > "out/failures/sample-$n.log" 2>&1 || true
    ps -o pid,%cpu,rss,etime,command -p "$pid" >> "out/failures/sample-$n.log" || true
  done ) &
listen=$!
passed=yes; wait "$pid" || passed=no
kill "$watch" "$listen" 2>/dev/null || true
grep -E "error:|Test Case .*(passed|failed)|Executed [0-9]+ tests|TEST (FAILED|SUCCEEDED)" out/failures/log.txt | sort -u || tail -40 out/failures/log.txt
[ "$passed" = yes ] || xcrun xcresulttool export attachments --path out/tests.xcresult --output-path out/failures || true
[ "$passed" = yes ]
