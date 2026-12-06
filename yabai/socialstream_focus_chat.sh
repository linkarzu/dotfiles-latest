#!/usr/bin/env bash

# Filename: ~/github/dotfiles-latest/yabai/socialstream_focus_chat.sh
# ~/github/dotfiles-latest/yabai/socialstream_focus_chat.sh
#
# yabai runs this when socialstream becomes the active app. With cmd+tab (z
# held on the forager) macOS focuses whichever socialstream window it likes,
# usually the sticky main window or 'Chat / X' on the left anyking screen, so
# this moves the focus to the consolidated 'Chat' window.
#
# The mouse can't tell a click from cmd+tab, mouse_follows_focus moves it onto
# whatever window macOS focused. So the window keeps the focus when I clicked
# in the last second, or when one of the skhd yabai --focus west/south/north/
# east keys touched the marker file below in the last second.

# Let macOS finish focusing its own pick first
sleep 0.15

chat_id="$(
  timeout 5 yabai -m query --windows |
    jq -r 'first(.[] | select(.app == "socialstream" and .title == "Chat" and (."is-minimized" | not)) | .id) // empty'
)"
[[ -z "$chat_id" ]] && exit 0

focused_id="$(timeout 5 yabai -m query --windows --window 2>/dev/null | jq -r '.id // empty')"
[[ "$focused_id" == "$chat_id" ]] && exit 0

# Seconds since the last left click (event source 1 is the combined session
# state, event type 1 is a left mouse down)
since_click="$(osascript -l JavaScript -e 'ObjC.import("CoreGraphics"); $.CGEventSourceSecondsSinceLastEventType(1, 1)' 2>/dev/null)"
if [[ -n "$since_click" ]] && awk -v s="$since_click" 'BEGIN { exit !(s < 1) }'; then
  exit 0
fi

marker="/tmp/yabai_keyboard_focus"
if [[ -f "$marker" ]] && (($(date +%s) - $(stat -f %m "$marker") <= 1)); then
  exit 0
fi

timeout 5 yabai -m window --focus "$chat_id"
