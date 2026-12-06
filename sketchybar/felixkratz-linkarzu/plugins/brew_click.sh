#!/bin/bash

# Filename: ~/github/dotfiles-latest/sketchybar/felixkratz-linkarzu/plugins/brew_click.sh

# brew_click.sh            right click on the brew item toggles the popup
# brew_click.sh upgrade    runs brew update && brew upgrade in kitty
# brew_click.sh upgrade X  runs brew upgrade X in kitty
#
# The command runs in a new tab of kitty's home session (kitty_run.sh). The
# brew() wrapper in zshrc-macos.sh triggers brew_update when it's done, so the
# count updates by itself.

if [ "$1" != "upgrade" ]; then
  [ "$BUTTON" = "right" ] && sketchybar --set brew popup.drawing=toggle
  exit 0
fi

sketchybar --set brew popup.drawing=off

if [ -n "$2" ]; then
  cmd="brew upgrade $2"
else
  cmd="brew update && brew upgrade"
fi

"$(dirname "$0")/kitty_run.sh" "$cmd"
