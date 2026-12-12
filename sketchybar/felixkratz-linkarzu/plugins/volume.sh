#!/bin/bash

# Filename: ~/github/dotfiles-latest/sketchybar/felixkratz/plugins/volume.sh

# The slider is in volume_icon's popup (items/volume.sh). A volume change opens
# the popup for 2 seconds. The newest volume_change invocation owns the close,
# comparing percentages could leave it open when overlapping events (e.g. an
# output device switch under load) finished out of order. volume_click.sh
# deletes the token when you open the popup with a click, so it stays open.
TOKEN_FILE="/tmp/sketchybar_volume_slider.token"

volume_change() {
  source "$CONFIG_DIR/icons.sh"
  case $INFO in
  [6-9][0-9] | 100)
    ICON=$VOLUME_100
    ;;
  [3-5][0-9])
    ICON=$VOLUME_66
    ;;
  [1-2][0-9])
    ICON=$VOLUME_33
    ;;
  [1-9])
    ICON=$VOLUME_10
    ;;
  0)
    ICON=$VOLUME_0
    ;;
  *) ICON=$VOLUME_100 ;;
  esac

  # Override icon if AirPods are currently the default output
  CONNECTED_OUTPUT=$(SwitchAudioSource -t output -c)
  if [[ "$CONNECTED_OUTPUT" == *"AirPods"* ]]; then
    ICON=$AIRPODS
  elif [[ "$CONNECTED_OUTPUT" == *"External"* ]]; then
    ICON=$HEADPHONES
  fi

  sketchybar --set volume_icon icon=$ICON \
    --set $NAME slider.percentage=$INFO

  # Opened with a click (no token): only the slider moves, it stays open
  POPUP="$(sketchybar --query volume_icon | jq -r ".popup.drawing")"
  if [ "$POPUP" = "on" ] && [ ! -f "$TOKEN_FILE" ]; then
    return
  fi

  TOKEN="$$-$RANDOM"
  echo "$TOKEN" >"$TOKEN_FILE"
  # Only the slider, not the output devices a right click added
  sketchybar --remove '/volume.device\.*/' \
    --set volume_icon popup.drawing=on

  sleep 2

  # Close only if no newer volume change or click arrived while sleeping
  if [ "$(cat "$TOKEN_FILE" 2>/dev/null)" = "$TOKEN" ]; then
    rm -f "$TOKEN_FILE"
    sketchybar --set volume_icon popup.drawing=off
  fi
}

mouse_clicked() {
  osascript -e "set volume output volume $PERCENTAGE"
}

case "$SENDER" in
"volume_change")
  volume_change
  ;;
"mouse.clicked")
  mouse_clicked
  ;;
esac
