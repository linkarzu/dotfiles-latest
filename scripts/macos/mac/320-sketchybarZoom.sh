#!/usr/bin/env bash

# Filename: ~/github/dotfiles-latest/scripts/macos/mac/320-sketchybarZoom.sh
#
# Sketchybar zoom from the QAT (w+t): shows the current zoom, asks for a new
# one (115 makes the bar and every item 15% bigger), saves it, reloads
# sketchybar and moves yabai's windows by how much the bar's height changed.
# The zoom is one value for all displays, see
# ~/github/dotfiles-latest/sketchybar/felixkratz-linkarzu/zoom.sh

set -euo pipefail

source "$HOME/github/dotfiles-latest/sketchybar/felixkratz-linkarzu/zoom.sh"
unset -f sketchybar

current="$SKETCHYBAR_ZOOM"
bar_height() { sketchybar_zoom_scale "$SKETCHYBAR_BAR_HEIGHT" "$1" 0; }

printf 'Sketchybar zoom: %s%% (bar %spt tall)\n\n' "$current" "$(bar_height "$current")"

while true; do
  read -r -p "New zoom in % (${SKETCHYBAR_ZOOM_MIN}-${SKETCHYBAR_ZOOM_MAX}, enter keeps ${current}): " answer
  answer="${answer%\%}"
  answer="${answer// /}"
  if [[ -z "$answer" ]]; then
    echo "Kept ${current}%."
    sleep 1
    exit 0
  fi
  if [[ "$answer" =~ ^[0-9]+$ ]] && ((10#$answer >= SKETCHYBAR_ZOOM_MIN && 10#$answer <= SKETCHYBAR_ZOOM_MAX)); then
    new=$((10#$answer))
    break
  fi
  echo "Type a whole number from ${SKETCHYBAR_ZOOM_MIN} to ${SKETCHYBAR_ZOOM_MAX}, like 115."
done

if ((new == current)); then
  echo "Already ${current}%."
  sleep 1
  exit 0
fi

old_extra="$(sketchybar_zoom_extra "$current")"
new_extra="$(sketchybar_zoom_extra "$new")"

mkdir -p "$(dirname "$SKETCHYBAR_ZOOM_FILE")"
printf '%s\n' "$new" >"$SKETCHYBAR_ZOOM_FILE"

sketchybar --reload
echo "Sketchybar: ${current}% -> ${new}% (bar $(bar_height "$new")pt tall)"

# yabairc adds the zoom's extra height to its per-display top padding when yabai
# starts. Here the running yabai gets only the difference, so a yabai restart
# lands on the same padding.
if command -v yabai >/dev/null 2>&1 && top="$(yabai -m config top_padding 2>/dev/null)"; then
  new_top=$((top + new_extra - old_extra))
  ((new_top < 0)) && new_top=0
  yabai -m config top_padding "$new_top"
  echo "yabai top padding: ${top} -> ${new_top}"
fi

sleep 1.5
