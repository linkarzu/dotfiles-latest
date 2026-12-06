#!/usr/bin/env bash

# Filename: ~/github/dotfiles-latest/yabai/socialstream_focus_chat.sh
# ~/github/dotfiles-latest/yabai/socialstream_focus_chat.sh
#
# yabai runs this when socialstream becomes the active app. With cmd+tab (z
# held on the forager) macOS focuses whichever socialstream window it likes,
# usually the sticky main window or 'Chat / X' on the left anyking screen, so
# this moves the focus to the consolidated 'Chat' window. When the mouse is
# over a socialstream window I clicked it (or yabai focused it and moved the
# mouse there, mouse_follows_focus is on), so that window keeps the focus.

# Let macOS finish focusing its own pick first
sleep 0.15

chat_id="$(
  timeout 5 yabai -m query --windows |
    jq -r 'first(.[] | select(.app == "socialstream" and .title == "Chat" and (."is-minimized" | not)) | .id) // empty'
)"
[[ -z "$chat_id" ]] && exit 0

focused_id="$(timeout 5 yabai -m query --windows --window 2>/dev/null | jq -r '.id // empty')"
[[ "$focused_id" == "$chat_id" ]] && exit 0

mouse_app="$(timeout 5 yabai -m query --windows --window mouse 2>/dev/null | jq -r '.app // empty')"
[[ "$mouse_app" == "socialstream" ]] && exit 0

timeout 5 yabai -m window --focus "$chat_id"
