#!/usr/bin/env bash

set -euo pipefail

# Forager keymap cheatsheet: W+/ on the Forager sends ctrl+alt+cmd F2, skhd
# runs this. One line per bound key (layer, keys to press, chord sent, what
# skhd does with it); the preview draws that layer with the key highlighted.
# 565-keymapCheatsheet.py does the work, reading forager.keymap and skhdrc.
#
# NOTE: Reset after editing this file with this command in the terminal:
# pkill -f 'kitty-quick-access.*--instance-group=keymaps'
#
# The picker stays alive in the loop below so the QAT toggles quickly. Every
# time this launcher runs it first tells the live fzf to reload the list, so a
# keymap or skhdrc change shows up the next time you open it.

fzf_colors_file="$HOME/github/dotfiles-latest/colorscheme/active/active-fzf-colors.sh"
qat_config="$HOME/github/dotfiles-latest/kitty/quick-access-terminal-keymaps.conf"
kitty_bin="/Applications/kitty.app/Contents/MacOS/kitty"
keymaps_group="keymaps"
qat_script="$HOME/github/dotfiles-latest/scripts/macos/mac/misc/565-skhdQatKeymaps.sh"
cheatsheet="$HOME/github/dotfiles-latest/scripts/macos/mac/misc/565-keymapCheatsheet.py"
socket_dir="${TMPDIR:-/tmp}"
fzf_socket="${socket_dir%/}/linkarzu-keymaps-fzf.sock"
reload_action="reload(python3 '$cheatsheet' --list)+clear-query+first"

main_kitty_socket() {
  local sock pid command

  # Each QAT creates its own /tmp/kitty-* socket. Use the main kitty process so
  # hide/show commands do not accidentally target another floating terminal.
  for sock in /tmp/kitty-*; do
    [[ -S "$sock" ]] || continue
    pid="${sock##*-}"
    command="$(ps -p "$pid" -o command= 2>/dev/null || true)"

    if [[ "$command" == "$kitty_bin"* ]]; then
      printf '%s\n' "$sock"
      return 0
    fi
  done

  return 1
}

toggle_keymaps_qat() {
  local sock

  sock="$(main_kitty_socket)" || return 0
  "$kitty_bin" @ --to "unix:${sock}" \
    action launch --type=background kitten quick-access-terminal \
    --config "$qat_config" \
    --instance-group "$keymaps_group" >/dev/null 2>&1 || true
}

launch_keymaps_qat() {
  local sock

  sock="$(main_kitty_socket)" || {
    echo "No main kitty socket found."
    exit 1
  }

  # Fresh list on every open; does nothing when the picker isn't running yet.
  if [[ -S "$fzf_socket" ]]; then
    curl -s --max-time 1 --unix-socket "$fzf_socket" http://localhost \
      --data-binary "$reload_action" >/dev/null 2>&1 || true
  fi

  "$kitty_bin" @ --to "unix:${sock}" \
    action launch --type=background kitten quick-access-terminal \
    --config "$qat_config" \
    --instance-group "$keymaps_group" \
    /bin/bash "$qat_script" --pick
}

if [[ "${1:-}" == "--pick" ]]; then
  for dependency in fzf python3; do
    if ! command -v "$dependency" >/dev/null 2>&1; then
      echo "$dependency is not installed or not in PATH."
      read -r -p "Press enter to close. "
      exit 1
    fi
  done

  fzf_args=(
    --height=100%
    --reverse
    --ansi
    --delimiter=$'\t'
    --with-nth=2
    --header="Forager keymaps | type to filter (finder, obs, f12, SYST) | Esc/Enter: hide | Ctrl-r: reload"
    --prompt="Keymaps > "
    --preview="python3 '$cheatsheet' --preview {1}"
    --preview-window="down,20,border-top"
    --bind="ctrl-r:$reload_action"
    --listen="$fzf_socket"
    --no-clear
  )

  if [[ -f "$fzf_colors_file" ]]; then
    # shellcheck disable=SC1090
    source "$fzf_colors_file"
  fi

  if [[ -n "${linkarzu_fzf_colors:-}" ]]; then
    fzf_args+=(--color="$linkarzu_fzf_colors")
  fi

  while true; do
    set +e
    python3 "$cheatsheet" --list | fzf "${fzf_args[@]}" >/dev/null
    set -e
    # Enter or Esc: hide and rearm, so the next W+/ shows it instantly.
    toggle_keymaps_qat
  done
fi

launch_keymaps_qat
