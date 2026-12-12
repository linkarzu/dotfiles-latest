#!/bin/bash

#Filename: ~/github/dotfiles-latest/sketchybar/felixkratz/items/front_app.sh

front_app=(
  # The app icon and the logo and mic glyphs leave ITEM_GAP between them. On the
  # left that's from the zoom number under the logo, wider than the logo.
  padding_left=1
  padding_right=0
  icon.padding_left=15
  icon.padding_right=0
  label.padding_left=0
  # Only shows with 2+ windows, ITEM_GAP to the mic like the app icon without it
  label.padding_right=$((ITEM_GAP - 2))
  label.y_offset=-7
  # The window count, under the app icon
  label.font="$STACKED_FONT"
  icon.background.drawing=on
  display=active
  script="$PLUGIN_DIR/front_app.sh"
  click_script="open -a 'Mission Control'"
)

sketchybar --add event front_app_windows_changed \
  --add item front_app left \
  --set front_app "${front_app[@]}" \
  --subscribe front_app front_app_switched front_app_windows_changed
