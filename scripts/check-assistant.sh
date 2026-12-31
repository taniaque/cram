#!/bin/bash
# Speaks with Cram as an assistant does. Usage: check-assistant.sh Cram.app
set -euo pipefail
app=$1
version='"_meta":{"io.modelcontextprotocol/protocolVersion":"2026-07-28","io.modelcontextprotocol/clientInfo":{"name":"Build check","version":"1"},"io.modelcontextprotocol/clientCapabilities":{}}'
# Asks for everybody in Cram, once in the older way of speaking and once in the newer one.
older() { printf '%s\n' '{"jsonrpc":"2.0","id":0,"method":"initialize","params":{"protocolVersion":"2025-11-25","capabilities":{},"clientInfo":{"name":"Build check","version":"1"}}}' \
  '{"jsonrpc":"2.0","method":"notifications/initialized"}' '{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"find_people","arguments":{}}}' \
  | "$app/Contents/MacOS/Cram" --assistant "$@"; }
newer() { printf '%s\n' '{"jsonrpc":"2.0","id":"a","method":"server/discover","params":{'"$version"'}}' \
  '{"jsonrpc":"2.0","id":"b","method":"tools/call","params":{"name":"find_people","arguments":{},'"$version"'}}' \
  | "$app/Contents/MacOS/Cram" --assistant "$@"; }
quit() { osascript -e 'tell application id "io.github.taniaque.cram" to quit' || true; for _ in $(seq 1 20); do pgrep -x Cram >/dev/null || return 0; sleep 0.5; done; pkill -9 -x Cram || true; }
expect() { echo "$2"; grep -qF -- "$1" <<< "$2" || { echo "error: the assistant should have heard “$1”"; exit 1; }; }

quit
echo "assistant: turned off, so nothing opens"
expect 'Assistants are turned off' "$(older)"
if pgrep -x Cram >/dev/null; then echo "error: Cram opened although assistants are turned off"; exit 1; fi

echo "assistant: Cram is closed, so it is opened, and it has the last word"
expect 'Assistants are turned off' "$(newer -assistants.on YES)"
pgrep -x Cram >/dev/null || { echo "error: Cram did not stay open"; exit 1; }
quit

echo "assistant: turned on, first without and then with the owner's yes"
open "$app" --args -assistants.on YES
sleep 3
expect 'The owner has not allowed Build check yet' "$(older -assistants.on YES)"
quit
open "$app" --args -assistants.on YES -assistants.allowed '("Build check")'
sleep 3
expect 'There is nobody in Cram yet.' "$(older -assistants.on YES)"
expect 'There is nobody in Cram yet.' "$(newer -assistants.on YES)"
quit
echo "assistant: every answer was right"
