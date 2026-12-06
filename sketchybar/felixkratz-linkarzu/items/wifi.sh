#!/bin/bash

# Filename: ~/github/dotfiles-latest/sketchybar/felixkratz-linkarzu/items/wifi.sh

# Right click opens a popup with the network info (link speed, latency to the
# router and the internet, DNS servers, Tailscale, private IP) and buttons to
# run a speed test, flush the DNS cache, renew the DHCP lease and open the
# Network settings. Nothing in it is sensitive on stream: no public IP, no MAC
# address. Like the brew, CPU, RAM and Claude popups it stays open until you
# right click again or click a button that opens something (Speed test keeps
# it open). Left click does nothing. See plugins/wifi.sh.

source "$CONFIG_DIR/icons.sh"

wifi=(
  padding_right=0
  padding_left=6
  label.width=0
  icon="$WIFI_DISCONNECTED"
  popup.align=right
  popup.height=24
  script="$PLUGIN_DIR/wifi.sh"
)

# The plugin fills the popup from this template when it opens
wifi_popup_template=(
  drawing=off
  icon.font="$FONT:Bold:12"
  icon.width=130
  icon.padding_left=10
  icon.color=$WHITE
  label.font="$FONT:Semibold:12"
  label.width=220
  label.align=right
  label.padding_right=10
  label.color=$GREY
)

sketchybar --add item wifi right \
  --set wifi "${wifi[@]}" \
  --subscribe wifi wifi_change mouse.clicked \
  \
  --add item wifi.popup.template right \
  --set wifi.popup.template "${wifi_popup_template[@]}"
