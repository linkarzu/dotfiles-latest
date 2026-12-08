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
# Linked as ~/.local/bin/nvim-phone

# mosh and ssh run commands with a bare PATH, no zsh login files
export PATH="/opt/homebrew/bin:$HOME/.local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
export LANG="${LANG:-en_US.UTF-8}"
export COLORTERM=truecolor

# The notes Neovim: the claude ideas module listens on
# /tmp/claude-ideas-<uid>/nvim-<pid>.sock, only in a Neovim with a daily note
# open. Its own server socket is neobean.<pid>.0 in my temp folder (TMPDIR
# isn't set over ssh, getconf finds it). The newest one when there are several
tmp="$(getconf DARWIN_USER_TEMP_DIR)"
server=""
newest=0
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
    fi
  done
done

if [ -z "$server" ]; then
  echo "nvim-phone: no Neovim with a daily note open on this Mac" >&2
  exit 1
fi

exec nvim --server "$server" --remote-ui
