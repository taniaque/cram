#!/bin/bash
# Speaks with Allies as Claude does, started the way the file for Claude says. Usage: check-assistant.sh Allies.app
set -euo pipefail
app=/Applications/Allies.app
# On the owner's own Mac this would replace the Allies in Applications and change its settings.
if [ -z "${CI:-}" ]; then
  echo "assistant: checked on GitHub only, because it replaces the Allies in Applications and changes its settings"
  exit 0
fi
rm -rf "$app" && ditto "$1" "$app"
domain=io.github.taniaque.allies
trap 'rm -rf "$app"; defaults delete $domain assistants.on || true; defaults delete $domain assistants.allowed || true' EXIT
failed=0
# The command and its argument as Claude reads them from the file inside the app.
command=()
while IFS= read -r word; do command+=("$word"); done < <(unzip -p "$app/Contents/Resources/Allies.mcpb" manifest.json \
  | python3 -c 'import json, sys; c = json.load(sys.stdin)["server"]["mcp_config"]; print(c["command"], *c["args"], sep="\n")')
echo "assistant: Claude starts ${command[*]}"

version='"_meta":{"io.modelcontextprotocol/protocolVersion":"2026-07-28","io.modelcontextprotocol/clientInfo":{"name":"Build check","version":"1"},"io.modelcontextprotocol/clientCapabilities":{}}'
# One call of a tool, once in the older way of speaking and once in the newer one.
older() { # tool, arguments
  local tool=$1 arguments=$2
  printf '%s\n' '{"jsonrpc":"2.0","id":0,"method":"initialize","params":{"protocolVersion":"2025-11-25","capabilities":{},"clientInfo":{"name":"Build check","version":"1"}}}' \
    '{"jsonrpc":"2.0","method":"notifications/initialized"}' '{"jsonrpc":"2.0","id":1,"method":"tools/call","params":{"name":"'"$tool"'","arguments":'"$arguments"'}}' \
    | "${command[@]}"; }
newer() {
  local tool=$1 arguments=$2
  printf '%s\n' '{"jsonrpc":"2.0","id":"a","method":"server/discover","params":{'"$version"'}}' \
    '{"jsonrpc":"2.0","id":"b","method":"tools/call","params":{"name":"'"$tool"'","arguments":'"$arguments"','"$version"'}}' \
    | "${command[@]}"; }
quit() {
  osascript -e 'with timeout of 15 seconds' -e 'tell application id "io.github.taniaque.allies" to quit' -e 'end timeout' || true
  for _ in $(seq 1 20); do pgrep -x Allies >/dev/null || return 0; sleep 0.5; done
  fault "Allies did not quit"
  sudo -n sample Allies 2 -file out/screenshots/hang-assistant.txt >/dev/null 2>&1 || true
  pkill -9 -x Allies || true
}
# Every fault is noted and the check goes on, so that one run shows them all.
fault() { echo "error: $1"; failed=1; }
expect() { echo "$2"; grep -qF -- "$1" <<< "$2" || fault "the assistant should have heard “$1”"; }

quit
echo "assistant: turned off, so nothing opens"
expect 'Assistants are turned off' "$(older find_people '{}')"
if pgrep -x Allies >/dev/null; then fault "Allies opened although assistants are turned off"; fi

# macOS loads an icon for every question an app puts, and waits for its icon service without end. On
# GitHub's Intel Mac that service answers nobody, so first another program asks it for an icon.
icons() { # no only when there is no answer within 20 seconds (142: stopped by the alarm)
  perl -e 'alarm shift; exec @ARGV' 20 osascript -l JavaScript \
    -e 'ObjC.import("AppKit"); $.NSWorkspace.sharedWorkspace.iconForFile("/Applications/Allies.app").isValid'
  [ $? != 142 ]
}
defaults write $domain assistants.on -bool YES
if icons; then
  echo "assistant: turned on, without the owner's yes; Allies is closed, so it is opened"
  expect 'The owner has not allowed Build check yet' "$(newer find_people '{}')"
  pgrep -x Allies >/dev/null || fault "Allies did not stay open"
  sleep 4
  screencapture -x out/screenshots/real-assistant-asks.png || true
  echo "assistant: the open question does not keep Allies from quitting"
  quit
else
  echo "warning: the icon service of this Mac does not answer, so no app can put a question here; that part is left out"
fi

echo "assistant: turned on and allowed"
defaults write $domain assistants.allowed -array "Build check"
say() { newer "$1" "$2"; }
expect 'There is nobody in Allies yet.' "$(older find_people '{}')"
added=$(say add_person '{"name":"Amina Okello","role":"Director","organisation":"Baobab Growth Fund"}')
expect 'Added Amina Okello: ' "$added"
id=$(grep -oE '[0-9A-F]{8}(-[0-9A-F]{4}){3}-[0-9A-F]{12}' <<< "$added" | head -1 || true)
expect 'is in Allies already' "$(say add_person '{"name":"amina okello"}')"
expect 'Written for Amina Okello.' "$(say write_note '{"person":"'"$id"'","text":"Coffee about the new fund"}')"
expect 'Nobody in Allies has this id' "$(say write_note '{"person":"00000000-0000-0000-0000-000000000000","text":"Coffee"}')"
expect '1 of 1 people' "$(say find_people '{"words":"baobab"}')"

echo "assistant: pictures, from public sites only"
picture() { say suggest_picture '{"person":"'"$id"'","address":"'"$1"'"}'; }
icon=https://raw.githubusercontent.com/taniaque/cram/caf8f01/App/Sources/Assets.xcassets/AppIcon.appiconset/icon-512.png
expect 'The owner sees this picture for Amina Okello' "$(picture "$icon")"
expect 'waits for the owner already' "$(picture "$icon")"
expect 'This address leads to a page' "$(picture https://github.com/taniaque/cram)"
expect 'did not give the picture (404)' "$(picture "$icon.jpg")"
expect 'beginning with https://' "$(picture http://github.com/icon.png)"
expect 'public sites only' "$(picture https://127.0.0.1/icon.png)"
expect 'LinkedIn does not allow' "$(picture https://media.licdn.com/icon.png)"
screencapture -x out/screenshots/real-assistant.png || true
quit
[ "$failed" = 0 ] && echo "assistant: every answer was right"
exit "$failed"
