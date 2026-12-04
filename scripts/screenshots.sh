#!/bin/bash
# Captures the menu and every Settings tab, light and dark, from a Debug build
# running on the demo claude-swap (made-up accounts; nothing real changes).
# Only Anelli's own windows are captured, never the rest of the screen.
#
# Usage: scripts/screenshots.sh <path to Anelli.app> <output folder>
# Needs Screen Recording permission for the terminal that runs it.
set -euo pipefail

app="${1:?usage: scripts/screenshots.sh <Anelli.app> <output folder>}"
out="${2:?usage: scripts/screenshots.sh <Anelli.app> <output folder>}"
binary="$app/Contents/MacOS/Anelli"
bundle=$(/usr/libexec/PlistBuddy -c "Print :CFBundleIdentifier" "$app/Contents/Info.plist")
tool="build/tools/window-id"

mkdir -p "$out" "$(dirname "$tool")"
if [ ! -x "$tool" ] || [ scripts/tools/window-id.swift -nt "$tool" ]; then
  swiftc -O scripts/tools/window-id.swift -o "$tool"
fi

# capture <file name> <window layer> <launch arguments…>
# Layer 101 is an open menu; layer 0 is a normal window.
capture() {
  local name="$1" layer="$2"
  shift 2
  pkill -f "$binary" || true
  for _ in $(seq 1 40); do
    pgrep -f "$binary" >/dev/null || break
    sleep 0.25
  done
  open -n "$app" --args "$@"
  local pid="" window=""
  for _ in $(seq 1 40); do
    pid=$(pgrep -nf "$binary" || true)
    [ -n "$pid" ] && break
    sleep 0.25
  done
  for _ in $(seq 1 40); do
    window=$("$tool" "$pid" "$layer" || true)
    [ -n "$window" ] && break
    sleep 0.25
  done
  if [ -z "$window" ]; then
    echo "No window for $name" >&2
    kill "$pid" 2>/dev/null || true
    return 1
  fi
  if [ "$layer" = 0 ]; then
    osascript -e "tell application id \"$bundle\" to activate" >/dev/null 2>&1 || true
  fi
  sleep 0.8
  screencapture -x -o -l"$window" "$out/$name.png"
  kill "$pid" 2>/dev/null || true
  echo "$out/$name.png"
}

for appearance in light dark; do
  scenario=standard
  [ "$appearance" = dark ] && scenario=nearLimit
  capture "menu-$appearance" 101 -AnelliDemo "$scenario" -AnelliAppearance "$appearance" -AnelliOpenMenu YES
  for tab in general menuBar accounts autoSwitch; do
    capture "settings-$tab-$appearance" 0 -AnelliDemo standard -AnelliAppearance "$appearance" -AnelliOpenSettings "$tab"
  done
  capture "add-account-$appearance" 0 -AnelliDemo empty -AnelliAppearance "$appearance" -AnelliOpenSettings addAccount
done
