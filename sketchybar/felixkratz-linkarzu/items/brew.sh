#!/bin/bash

# Filename: ~/github/dotfiles-latest/sketchybar/felixkratz-linkarzu/items/brew.sh

# Trigger the brew_udpate event when brew update or upgrade is run from cmdline
# e.g. via function in .zshrc
#
# Right click opens a popup with the outdated packages, like the CPU, RAM and
# Claude popups it stays open until you right click again or click an upgrade
# row. Clicking a package upgrades only that one, "Upgrade all" runs brew update && brew upgrade, both in
# a new tab of kitty's home session (plugins/brew_click.sh).

brew=(
  icon=􀐛
  label=?
  # Set update frequency to 30 min (30*60=1800)
  update_freq=1800
  # Margin inside the speaker/battery/wifi/brew box, after the count, matches
  # volume_icon's padding_left.
  padding_right=7
  label.padding_left=2
  popup.align=right
  popup.height=24
  script="$PLUGIN_DIR/brew.sh"
  click_script="$PLUGIN_DIR/brew_click.sh"
)

# The plugin fills the popup from this template: a header, a row per outdated
# package (at most 15, then "+N more"), then "Upgrade all".
brew_popup_template=(
  drawing=off
  icon.font="$FONT:Bold:12"
  icon.width=180
  icon.padding_left=10
  icon.color=$WHITE
  label.font="$FONT:Semibold:12"
  label.width=170
  label.align=right
  label.padding_right=10
  label.color=$GREY
)

sketchybar --add event brew_update \
  --add item brew right \
  --set brew "${brew[@]}" \
  --subscribe brew brew_update \
  \
  --add item brew.popup.template right \
  --set brew.popup.template "${brew_popup_template[@]}"
