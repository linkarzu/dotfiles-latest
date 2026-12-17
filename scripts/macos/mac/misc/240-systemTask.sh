#!/usr/bin/env bash

# I use this with hyper+s+t (system task) to execute scripts in the SCRIPTS_DIR
# below. Stuff like running the yabai scripting-addition that I have to do once
# every while

# Path to the directory containing the scripts
export DOTFILES_DIR="${DOTFILES_DIR:-$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../../../.." && pwd)}"
SCRIPTS_DIR="$DOTFILES_DIR/scripts/macos/mac"
fzf_colors_file="$DOTFILES_DIR/colorscheme/active/active-fzf-colors.sh"
fzf_ai_socket="${TMPDIR:-/tmp}"
fzf_ai_socket="${fzf_ai_socket%/}/linkarzu-system-task-fzf.sock"

# Expose this fzf and every nested fzf to the local AI helper. fzf's normal
# terminal interface is unchanged; the Unix socket only provides state and
# selection actions to processes running as this user.
export FZF_AI_SOCKET="${FZF_AI_SOCKET:-$fzf_ai_socket}"
printf -v fzf_listen_opt '%q' "--listen=$FZF_AI_SOCKET"
export FZF_DEFAULT_OPTS="${FZF_DEFAULT_OPTS:-} $fzf_listen_opt"

# Keep provenance beside the selected socket, including runtime overrides.
# Socket access and acceptance alone do not prove who entered a query.
umask 077
fzf_ai_dir="${FZF_AI_SOCKET}.ai"
mkdir -p "$fzf_ai_dir" || exit 1
if [[ ! -d "$fzf_ai_dir" || -L "$fzf_ai_dir" || ! -O "$fzf_ai_dir" ]]; then
  printf 'Unsafe fzf AI control directory: %s\n' "$fzf_ai_dir" >&2
  exit 1
fi
chmod 700 "$fzf_ai_dir" || exit 1
command -v openssl >/dev/null 2>&1 || {
  printf 'openssl is required for authenticated fzf AI provenance.\n' >&2
  exit 1
}
FZF_AI_SESSION_TOKEN="$(openssl rand -hex 32)" || exit 1
[[ "$FZF_AI_SESSION_TOKEN" =~ ^[0-9a-f]{64}$ ]] || exit 1
export FZF_AI_SESSION_PATH="$fzf_ai_dir/session"
export FZF_AI_QUERY_PROVENANCE_PATH="$fzf_ai_dir/query"
rm -f "$FZF_AI_SESSION_PATH" "$FZF_AI_QUERY_PROVENANCE_PATH" || exit 1
printf '%s\n' "$FZF_AI_SESSION_TOKEN" >"$FZF_AI_SESSION_PATH" || exit 1
chmod 600 "$FZF_AI_SESSION_PATH" || exit 1
trap 'rm -f "$FZF_AI_SESSION_PATH" "$FZF_AI_QUERY_PROVENANCE_PATH"' EXIT

# Ensure fzf is installed
if ! command -v fzf &>/dev/null; then
  echo "fzf is not installed. Please install it first."
  exit 1
fi

if [[ -f "$fzf_colors_file" ]]; then
  # shellcheck disable=SC1090
  source "$fzf_colors_file"
fi

# List available scripts
schemes=()
for script in "$SCRIPTS_DIR"/*.sh; do
  [[ -f "$script" ]] || continue
  schemes+=("${script##*/}")
done

# Check if any scripts available
if [ ${#schemes[@]} -eq 0 ]; then
  echo "No scripts found in $SCRIPTS_DIR."
  exit 1
fi

# A script name argument (one of the scripts listed above) skips the picker,
# e.g. Toucan W+LShift opens 070-obsMeetingManager.sh directly
selected_script="${1:-}"
if [[ -n "$selected_script" && ! " ${schemes[*]} " =~ " ${selected_script} " ]]; then
  printf 'Unknown script: %s\n' "$selected_script" >&2
  read -r -p "Press enter to close. "
  exit 1
fi

# Use fzf to select a script
if [[ -z "$selected_script" ]]; then
  selected_script=$(printf "%s\n" "${schemes[@]}" | fzf --height=100% --reverse --header="Type or move using arrows" --prompt="Select a script to execute > " ${linkarzu_fzf_colors:+--color="$linkarzu_fzf_colors"})
fi

# Check if a selection was made
if [ -z "$selected_script" ]; then
  echo "No script selected."
  exit 0
fi

# Execute the selected script
# Arguments after the script name go to it, e.g. 070-obsMeetingManager.sh --create-media-for ID
"$SCRIPTS_DIR/$selected_script" "${@:2}"
