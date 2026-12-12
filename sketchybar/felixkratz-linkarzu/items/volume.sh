#!/bin/bash

# Filename: ~/github/dotfiles-latest/sketchybar/felixkratz/items/volume.sh

# The slider lives in volume_icon's popup, under the bar, so showing it doesn't
# push the other items. plugins/volume.sh opens the popup for 2 seconds on each
# volume change, a left click on the speaker toggles it, a right click adds the
# output devices under it.
volume_slider=(
  script="$PLUGIN_DIR/volume.sh"
  updates=on
  label.drawing=off
  icon.drawing=off
  padding_left=10
  padding_right=10
  slider.width=100
  slider.highlight_color=$BLUE
  slider.background.height=5
  slider.background.corner_radius=3
  slider.background.color=$BACKGROUND_2
  slider.knob=􀀁
  slider.knob.drawing=on
)

volume_icon=(
  click_script="$PLUGIN_DIR/volume_click.sh"
  # Margin inside the speaker/battery/wifi/brew box, before the speaker. With brew's
  # padding_right it leaves the same space on both sides (the speaker glyph has
  # about 2pt of its own on the left, the 88 about 1pt on the right).
  padding_left=5
  icon=$VOLUME_100
  icon.width=0
  icon.align=left
  icon.color=$WHITE
  label.width=20
  label.align=left
  popup.align=center
  popup.height=30
)

status_bracket=(
  background.color=$BACKGROUND_1
  background.border_color=$BACKGROUND_2
)

# Check if the current audio output is AirPods
CONNECTED_OUTPUT=$(SwitchAudioSource -t output -c)
if [[ "$CONNECTED_OUTPUT" == *"AirPods"* ]]; then
  volume_icon[2]="icon=$AIRPODS"
elif [[ "$CONNECTED_OUTPUT" == *"External"* ]]; then
  volume_icon[2]="icon=$HEADPHONES"
else
  volume_icon[2]="icon=$VOLUME_100"
fi

sketchybar --add item volume_icon right \
  --set volume_icon "${volume_icon[@]}" \
  \
  --add slider volume popup.volume_icon \
  --set volume "${volume_slider[@]}" \
  --subscribe volume volume_change \
  mouse.clicked

sketchybar --add bracket status brew github.bell wifi volume_icon \
  --set status "${status_bracket[@]}"
