#!/bin/bash
# Uses the real app as its owner does, on the Mac that built it, and keeps pictures of what failed.
set -euo pipefail
cd "$(dirname "$0")/.."
export PATH="$HOME/xcodegen/bin:$PATH"
mkdir -p out/failures
xcodegen generate --quiet
arch=$(uname -m)
# On the Intel builder the service that draws icons stops answering, and with it every menu and window
# the tests look at. It starts again by itself.
sudo -n killall iconservicesagent iconservicesd 2>/dev/null || true
xcodebuild test -project Cram.xcodeproj -scheme CramUITests -derivedDataPath build-tests \
  -resultBundlePath out/tests.xcresult -destination "platform=macOS,arch=$arch" ARCHS="$arch" \
  -test-timeouts-enabled YES -default-test-execution-time-allowance 120 -maximum-test-execution-time-allowance 120 \
  > out/failures/log.txt 2>&1 &
pid=$!
( sleep 720; kill "$pid" 2>/dev/null ) &
watch=$!
# What the app is doing while the tests run tells why one of them hangs.
( n=0; while [ $n -lt 8 ] && sleep 30; do
    pid=$(pgrep -x Cram | head -1) || continue
    n=$((n + 1))
    sudo -n sample "$pid" 2 -file "out/failures/sample-$n.txt" > "out/failures/sample-$n.log" 2>&1 || true
    ps -o pid,%cpu,rss,etime,command -p "$pid" >> "out/failures/sample-$n.log" || true
    [ $n != 2 ] || sudo -n sample iconservicesagent 1 -file out/failures/icons.txt > /dev/null 2>&1 || true
    [ $n != 2 ] || ps -Aro pid,%cpu,etime,comm | head -25 > out/failures/processes.txt || true
  done ) &
listen=$!
passed=yes; wait "$pid" || passed=no
kill "$watch" "$listen" 2>/dev/null || true
grep -E "error:|Test Case .*(passed|failed)|Executed [0-9]+ tests|TEST (FAILED|SUCCEEDED)" out/failures/log.txt | sort -u || tail -40 out/failures/log.txt
[ "$passed" = yes ] || xcrun xcresulttool export attachments --path out/tests.xcresult --output-path out/failures || true
[ "$passed" = yes ]
