#!/bin/bash
# Captures the menu and every window, light and dark, from a Debug build
# running on the demo claude-swap (made-up accounts; nothing real changes).
#
# Windows are drawn by the app itself (-AnelliSnapshot), so they need no
# Screen Recording permission. The open menu can only be captured with
# screencapture, which needs Screen Recording for the terminal; if that is
# not allowed, the menu shots are skipped with a warning.
# Only Anelli's own windows are captured, never the rest of the screen.
#
# Usage: scripts/screenshots.sh <path to Anelli.app> <output folder>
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

quit_running_copies() {
  pkill -f "$binary" || true
  for _ in $(seq 1 40); do
    pgrep -f "$binary" >/dev/null || return 0
    sleep 0.25
  done
}

# snapshot <file name> <launch arguments…>
# The app opens the window, draws it into the file and quits.
snapshot() {
  local name="$1"
  shift
  quit_running_copies
  rm -f "$out/$name.png"
  open -n "$app" --args "$@" -AnelliSnapshot "$PWD/$out/$name.png"
  sleep 0.5
  osascript -e "tell application id \"$bundle\" to activate" >/dev/null 2>&1 || true
  for _ in $(seq 1 60); do
    [ -s "$out/$name.png" ] && ! pgrep -f "$binary" >/dev/null && break
    sleep 0.25
  done
  if [ -s "$out/$name.png" ]; then
    echo "$out/$name.png"
  else
    echo "No snapshot for $name" >&2
    return 1
  fi
}

# menu <file name> <launch arguments…>
# Layer 101 is an open menu.
menu() {
  local name="$1"
  shift
  quit_running_copies
  open -n "$app" --args "$@" -AnelliOpenMenu YES
  local pid="" window=""
  for _ in $(seq 1 40); do
    pid=$(pgrep -nf "$binary" || true)
    [ -n "$pid" ] && window=$("$tool" "$pid" 101 || true)
    [ -n "$window" ] && break
    sleep 0.25
  done
  sleep 0.8
  if [ -n "$window" ] && screencapture -x -o -l"$window" "$out/$name.png" 2>/dev/null; then
    echo "$out/$name.png"
  else
    echo "Skipped $name: screencapture could not capture the menu (check Screen Recording in System Settings)" >&2
  fi
  quit_running_copies
}

for appearance in light dark; do
  scenario=standard
  [ "$appearance" = dark ] && scenario=nearLimit
  menu "menu-$appearance" -AnelliDemo "$scenario" -AnelliAppearance "$appearance"
  for tab in general menuBar accounts autoSwitch; do
    snapshot "settings-$tab-$appearance" -AnelliDemo standard -AnelliAppearance "$appearance" -AnelliOpenSettings "$tab"
  done
  snapshot "add-account-$appearance" -AnelliDemo empty -AnelliAppearance "$appearance" -AnelliOpenSettings addAccount
  snapshot "setup-$appearance" -AnelliDemo empty -AnelliAppearance "$appearance" -AnelliOpenSetup YES
done
