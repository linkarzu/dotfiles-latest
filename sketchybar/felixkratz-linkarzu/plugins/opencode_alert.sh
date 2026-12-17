#!/usr/bin/env bash
# Alert for a Kitty window (Claude ideas, Claude Code, OpenCode) that just
# started waiting on me. opencode.sh starts it once per window, when the
# popup opens on its own.
#   - plays a sound on the Mac, unless --quiet (the window is focused)
#   - sends a Telegram message to the iPhone once the Mac has had no keyboard
#     or mouse input for idle_needed seconds (I'm away or on Blink), using the
#     OpenCode bridge's bot. Gives up when the window stops waiting.
# Usage: opencode_alert.sh [--quiet] <kitty-window-id>

set -u

quiet=0
if [[ "${1:-}" == "--quiet" ]]; then
  quiet=1
  shift
fi
id="${1:-}"
[[ "$id" =~ ^[0-9]+$ ]] || exit 1

selector="$HOME/github/dotfiles-latest/kitty/scripts/kitty-opencode-sessions.sh"
credentials="$HOME/.config/opencode-telegram-bridge/credentials.json"
sound="/System/Library/Sounds/Purr.aiff"
log="/tmp/opencode-alert.log"
pid_file="/tmp/opencode-alert.${id}.pid"
idle_needed=90
poll=10
max_wait=$((12 * 3600))

# one alert per window at a time
if [[ -f "$pid_file" ]] && kill -0 "$(<"$pid_file")" 2>/dev/null; then
  exit 0
fi
echo $$ >"$pid_file"
trap 'rm -f "$pid_file"' EXIT

if ((quiet == 0)); then
  /usr/bin/afplay "$sound" >/dev/null 2>&1 &
fi

idle_seconds() {
  /usr/sbin/ioreg -c IOHIDSystem | awk '/HIDIdleTime/ {print int($NF / 1000000000); exit}'
}

waiting_window() {
  "$selector" --json 2>/dev/null |
    jq -c --argjson id "$id" '.[] | select(.id == $id and .waiting > 0)' 2>/dev/null
}

send_telegram() {
  local window="$1" token chat text
  [[ -r "$credentials" ]] || {
    echo "$(date '+%F %T') window $id: no $credentials" >>"$log"
    return 1
  }
  token="$(jq -r '.bot_token // empty' "$credentials")"
  chat="$(jq -r '.chat_id // .allowed_user_id // empty' "$credentials")"
  [[ -n "$token" && -n "$chat" ]] || return 1
  text="$(jq -r '
    (if .reason == "question" or .reason == "permission" then "❓ Waiting on you"
     elif .reason == "error" then "❌ Run failed"
     else "✅ Run finished" end) + "\n"
    + ((.kind_label // "") + " " + (.session_name // "") | ltrimstr(" "))
    + (if (.title // "") != "" then "\n" + .title else "" end)
  ' <<<"$window")"
  # the token goes in through stdin so it doesn't show in ps
  if ! printf 'url = "https://api.telegram.org/bot%s/sendMessage"\n' "$token" |
    /usr/bin/curl --silent --show-error --fail --max-time 15 --config - \
      --data-urlencode "chat_id=$chat" \
      --data-urlencode "text=$text" >/dev/null 2>>"$log"; then
    echo "$(date '+%F %T') window $id: telegram send failed" >>"$log"
    return 1
  fi
}

start=$(date +%s)
while (($(date +%s) - start < max_wait)); do
  window="$(waiting_window)"
  [[ -n "$window" ]] || exit 0
  idle="$(idle_seconds)"
  if ((${idle:-0} >= idle_needed)); then
    send_telegram "$window"
    exit 0
  fi
  sleep "$poll"
done
