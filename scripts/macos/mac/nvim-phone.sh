#!/usr/bin/env bash
# nvim-phone: from the iPhone (Blink Shell, mosh over Tailscale), attach a
# second screen to the Neovim that has my daily note open, so I can answer a
# Claude idea's popup, type in the note and send @cl; lines away from the Mac.
# It's the same Neovim, not a copy: runs keep working whether the phone is
# attached or not, and a dropped connection loses nothing on the Mac.
#
#   mosh --server="LANG=en_US.UTF-8 /opt/homebrew/bin/mosh-server" \
#     mac -- ~/.local/bin/nvim-phone
#
# (mac is the Blink host for the Mac's Tailscale name, so the name stays out
# of this public repo)
#
# Leave with :detach. :q and :qa quit that Neovim for the Mac too. While the
# phone is attached the Mac's Neovim uses the phone's (smaller) size
#
# When the Mac's Neovim quits (a restart), nvim-phone waits for the next one
# with a daily note open and attaches to it, so the phone doesn't get stuck on
# "mosh: Last contact ...". Ctrl-C while it waits leaves
#
# Linked as ~/.local/bin/nvim-phone

# mosh and ssh run commands with a bare PATH, no zsh login files
export PATH="/opt/homebrew/bin:$HOME/.local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
export LANG="${LANG:-en_US.UTF-8}"
export COLORTERM=truecolor

# The notes Neovim: the claude ideas module listens on
# /tmp/claude-ideas-<uid>/nvim-<pid>.sock, only in a Neovim with a daily note
# open (from the moment the note opens, not only once an idea has run). Its own server socket is neobean.<pid>.0 in my temp folder (TMPDIR
# isn't set over ssh, getconf finds it). The newest one when there are several.
# Sets server and server_pid, empty when there's none
tmp="$(getconf DARWIN_USER_TEMP_DIR)"
find_server() {
  server=""
  server_pid=""
  local newest=0 ideas pid sock started
  for ideas in /tmp/claude-ideas-"$(id -u)"/nvim-*.sock; do
    [ -S "$ideas" ] || continue
    pid="${ideas##*/nvim-}"
    pid="${pid%.sock}"
    kill -0 "$pid" 2>/dev/null || continue
    for sock in "$tmp"nvim."$USER"/*/neobean."$pid".0; do
      [ -S "$sock" ] || continue
      started=$(stat -f %m "$sock")
      if [ "$started" -gt "$newest" ]; then
        newest=$started
        server=$sock
        server_pid=$pid
      fi
    done
  done
}

find_server
if [ -z "$server" ]; then
  echo "nvim-phone: no Neovim with a daily note open on this Mac" >&2
  exit 1
fi

while :; do
  nvim --server "$server" --remote-ui

  # :detach leaves that Neovim running: done. When it quit instead, wait for
  # the next one (it takes a moment to exit after the UI is gone)
  for _ in 1 2 3 4 5 6 7 8 9 10; do
    kill -0 "$server_pid" 2>/dev/null || break
    sleep 0.1
  done
  kill -0 "$server_pid" 2>/dev/null && exit 0

  printf '\033[?1049l\033[2J\033[H'
  echo "nvim-phone: the Mac's Neovim closed, waiting for the next one with a"
  echo "daily note open (Ctrl-C to leave)"
  while find_server; [ -z "$server" ]; do
    sleep 1
  done
done
