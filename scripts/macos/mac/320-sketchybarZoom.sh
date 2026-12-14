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
  delta=$((new_extra - old_extra))
  # yabairc gives some spaces their own top padding (the other displays'), and
  # those don't follow the global one. Read them all before and after.
  spaces=()
  while IFS= read -r space; do spaces+=("$space"); done < <(yabai -m query --spaces | jq '.[].index')
  before=()
  for space in "${spaces[@]}"; do before+=("$(yabai -m config --space "$space" top_padding)"); done

  new_top=$((top + delta))
  ((new_top < 0)) && new_top=0
  yabai -m config top_padding "$new_top"
  echo "yabai top padding: ${top} -> ${new_top}"

  # A space whose padding didn't follow has its own. Move it too when it clears
  # the bar (yabairc's 42 at 100%, 10 on the MacBook screen where the notch is
  # already kept clear); the ones under the bar (9) stay.
  old_bar_bottom=$((SKETCHYBAR_BAR_HEIGHT + SKETCHYBAR_BAR_Y_OFFSET + old_extra))
  space_sizes=()
  while IFS= read -r size; do space_sizes+=("$size"); done < <(
    yabai -m query --displays |
      jq -r '[.[] | {size: "\(.frame.w | floor)x\(.frame.h | floor)", spaces}]
        | map(. as $d | $d.spaces[] | {space: ., size: $d.size})
        | sort_by(.space) | .[].size'
  )
  for i in "${!spaces[@]}"; do
    space="${spaces[$i]}"
    was="${before[$i]}"
    now="$(yabai -m config --space "$space" top_padding)"
    reserve="$(sketchybar_display_top_reserve "${space_sizes[$i]:-}")"
    if ((now == was && was >= old_bar_bottom - reserve)); then
      yabai -m config --space "$space" top_padding "$((was + delta))"
      echo "yabai space ${space} top padding: ${was} -> $((was + delta))"
    fi
  done
fi

sleep 1.5
