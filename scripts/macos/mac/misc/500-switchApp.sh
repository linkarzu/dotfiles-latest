#!/usr/bin/env bash

# Filename: ~/github/dotfiles-latest/scripts/macos/mac/misc/500-switchApp.sh
# ~/github/dotfiles-latest/scripts/macos/mac/misc/500-switchApp.sh

APP="$1"
# Optional regex for the window title to focus first, if no window of the app
# matches it the first window of the app gets focused. socialstream passes
# '^Chat$' so the consolidated chat on the mac wins over 'Chat / X' on the
# left anyking screen
TITLE="${2:-}"

# Prints the id of the app window to focus, or null when it has none
window_id() {
  yabai -m query --windows | jq -r --arg app "$APP" --arg title "$TITLE" '
    [.[] | select(.app == $app)] as $windows
    | ([$windows[] | select($title != "" and (.title | test($title)))][0] // $windows[0])
    | .id
  '
}

# Check if there is already a window for the app
ID="$(window_id)"

if [[ -n "$ID" && "$ID" != null ]]; then
  # App window exists → focus it
  yabai -m window --focus "$ID"
else
  # No window → launch and wait until one appears, then focus
  open -a "$APP" >/dev/null 2>&1 || true
  for _ in {1..40}; do
    ID="$(window_id)"
    if [[ -n "$ID" && "$ID" != null ]]; then
      yabai -m window --focus "$ID"
      break
    fi
    sleep 0.2
  done
fi
