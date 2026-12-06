#!/bin/bash

# Filename: ~/github/dotfiles-latest/sketchybar/felixkratz-linkarzu/plugins/kitty_run.sh

# kitty_run.sh "<command>"
#
# Types <command> in a new tab of kitty's home session and hits enter, so you
# see it run (and can type your password when it uses sudo). Used by the brew
# popup (brew_click.sh) and the network popup (wifi.sh).
#
# Switch to the home session, open a tab with new_tab_with_cwd (the action
# cmd+t is mapped to, the only way a new tab joins the active session), wait
# for its shell prompt and type the command there.

kitty_bin="/Applications/kitty.app/Contents/MacOS/kitty"
home_session="$HOME/github/dotfiles-latest/kitty/sessions/home.kitty-session"

cmd="$1"
[ -n "$cmd" ] || exit 1

# kitty listens on /tmp/kitty-<pid>. Use the main kitty, not the quick access
# panel (kitty-quick-access), which has its own socket.
find_socket() {
  local sock pid
  for sock in /tmp/kitty-*; do
    [ -S "$sock" ] || continue
    pid="${sock##*-}"
    if [ "$(ps -p "$pid" -o comm= 2>/dev/null)" = "$kitty_bin" ]; then
      echo "unix:$sock"
      return 0
    fi
  done
  return 1
}

if ! socket="$(find_socket)"; then
  # kitty isn't running, start it (it opens the home session) and wait for it
  open -a kitty
  for _ in $(seq 1 50); do
    socket="$(find_socket)" && break
    sleep 0.2
  done
  [ -n "$socket" ] || exit 1
fi

k() { "$kitty_bin" @ --to "$socket" "$@"; }

open -a kitty
k action goto_session "$home_session"
k action new_tab_with_cwd

# The new tab's window is the most recently created one (id:-1). Wait until its
# shell is at the prompt so the typed command isn't lost.
id="$(k ls --match id:-1 | jq -r '.[].tabs[].windows[] | select(.is_self | not) | .id' | sort -n | tail -1)"
for _ in $(seq 1 50); do
  at_prompt="$(k ls --match "id:$id" | jq -r --argjson id "$id" '.[].tabs[].windows[] | select(.id == $id) | .at_prompt')"
  [ "$at_prompt" = "true" ] && break
  sleep 0.1
done

k send-text --match "id:$id" "$cmd"$'\r'
