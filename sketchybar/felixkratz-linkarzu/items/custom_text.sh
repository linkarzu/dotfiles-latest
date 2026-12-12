#!/bin/bash

# Filename: ~/github/dotfiles-latest/sketchybar/felixkratz-linkarzu/items/custom_text.sh
# ~/github/dotfiles-latest/sketchybar/felixkratz-linkarzu/items/custom_text.sh

# Hidden from the bar since 2026-12-12: the streaming monitor shows the live
# scene and how long I've been live. The item stays because its script runs
# the YouTube members reminder, and the scene switcher and 305-bannerOn.sh
# check its icon and label (those keep drawing=on, only the item is hidden).
# updates=on keeps the script running while the item isn't shown.
custom_text=(
  drawing=off
  updates=on
  update_freq=120
  icon.drawing=on
  icon.font="$FONT:Regular:8.0"
  icon.y_offset=5
  icon.padding_left=0
  icon.padding_right=0
  label.drawing=on
  padding_right=3
  label.font="$FONT:Bold:8.0"
  label.y_offset=-5
  label.padding_left=0
  label.padding_right=0
  script="$PLUGIN_DIR/custom_text.sh"
)

sketchybar --add event custom_text_update \
  --add item custom_text right \
  --set custom_text "${custom_text[@]}" \
  --subscribe custom_text custom_text_update
