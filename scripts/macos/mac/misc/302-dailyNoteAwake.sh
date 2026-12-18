#!/usr/bin/env bash

# Filename: ~/github/dotfiles-latest/scripts/macos/mac/misc/302-dailyNoteAwake.sh
# ~/github/dotfiles-latest/scripts/macos/mac/misc/302-dailyNoteAwake.sh

# Runs the personal daily note Neovim (300-dailyNote.sh puts it in the kitty
# session launch line) and keeps the Mac awake while it's open, also with the
# lid closed, so the Claude agents in the note keep working and I manage them
# from the phone (Blink) with the laptop closed.
# - caffeinate -ims keeps it awake with the lid open, but macOS ignores it when
#   the lid closes (unless it's on the charger with an external display)
# - pmset -a disablesleep 1 is what keeps it awake with the lid closed, on
#   battery too. It needs root, sudo -n works without a password after
#   ~/github/dotfiles-latest/scripts/macos/mac/pmset-disablesleep-sudoers.sh
#   installs the sudoers file. Without it this is plain caffeinate
# - When Neovim quits, or kitty closes the tab (SIGHUP), it goes back to 0 so
#   closing the lid sleeps again. If this gets killed hard (kill -9) it stays
#   at 1 until the next time the note opens and closes
#
# Usage: 302-dailyNoteAwake.sh nvim <args>

lid_sleep_off() {
  sudo -n /usr/bin/pmset -a disablesleep "$1" >/dev/null 2>&1
}

lid_sleep_off 1
trap 'lid_sleep_off 0' EXIT
# bash runs these after caffeinate (and Neovim) exit, then the EXIT trap runs
trap 'exit 129' HUP
trap 'exit 143' TERM

caffeinate -ims "$@"
exit $?
