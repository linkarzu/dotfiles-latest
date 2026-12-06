#!/bin/bash

# Filename: ~/github/dotfiles-latest/sketchybar/felixkratz-linkarzu/plugins/wifi.sh

# wifi.sh             the wifi item's script: icon updates and the popup
# wifi.sh speedtest   runs networkQuality in the background, shows it in the popup
# wifi.sh flush       flushes the DNS cache in kitty (sudo asks for the password)
# wifi.sh dhcp        renews the DHCP lease in kitty (sudo asks for the password)
# wifi.sh settings    opens the Network settings

# Click scripts run outside the item's script, find the config dir from here
CONFIG_DIR="${CONFIG_DIR:-$(cd "$(dirname "$0")/.." && pwd)}"
source "$CONFIG_DIR/colors.sh"

ITEM=wifi
SPEEDTEST_FILE=/tmp/sketchybar_wifi_speedtest
SPEEDTEST_LOCK=/tmp/sketchybar_wifi_speedtest.running
KITTY_RUN="$CONFIG_DIR/plugins/kitty_run.sh"
TAILSCALE="$(command -v tailscale || echo /opt/homebrew/bin/tailscale)"

interface() { route -n get default 2>/dev/null | awk '/interface:/ {print $2}'; }

update() {
  source "$CONFIG_DIR/icons.sh"
  INTERFACE="$(interface)"

  # Determine the hardware type (WiFi or Ethernet) of the active interface
  HARDWARE_TYPE="$(networksetup -listnetworkserviceorder | grep -B 1 "Device: $INTERFACE" | head -n 1 | awk '{print $2}')"

  IP="$(ipconfig getifaddr "$INTERFACE")"

  if [[ "$HARDWARE_TYPE" == "Wi-Fi" ]]; then
    ICON="$([ -n "$IP" ] && echo "$WIFI_CONNECTED" || echo "$WIFI_DISCONNECTED")"
  else
    ICON="$([ -n "$IP" ] && echo "$ETHERNET_CONNECTED" || echo "$WIFI_DISCONNECTED")"
  fi

  sketchybar --set $NAME icon="$ICON"
}

# "0.5 ms", "12 ms, 33% loss" or "no reply"
ping_label() {
  local out avg loss
  out="$(ping -c 3 -i 0.2 -t 3 -q "$1" 2>/dev/null)"
  avg="$(awk -F/ '/round-trip/ {print $5}' <<<"$out")"
  loss="$(grep -oE '[0-9.]+% packet loss' <<<"$out" | cut -d% -f1)"
  if [ -z "$avg" ]; then
    echo "no reply"
  elif [ "${loss%.*}" -gt 0 ] 2>/dev/null; then
    printf '%.1f ms, %s%% loss\n' "$avg" "${loss%.*}"
  else
    printf '%.1f ms\n' "$avg"
  fi
}

# The default resolver's servers, 192.168.88.169 .171 .173 when they share
# the first three octets. Only the first resolver #1, scutil --dns lists more
# of them further down, for scoped queries.
dns_label() {
  scutil --dns | awk '
    /^resolver #1$/ && !seen { in1 = 1; seen = 1; next }
    /^resolver #/ || /^DNS configuration/ { in1 = 0 }
    in1 && /nameserver\[/ { print $3 }' |
    awk -F. '
      NR == 1 { prefix = $1 "." $2 "." $3; out = $0; next }
      { out = out " " (($1 "." $2 "." $3) == prefix ? "." $4 : $0) }
      END { print (out == "" ? "none" : out) }'
}

speedtest_label() {
  if [ -e "$SPEEDTEST_LOCK" ]; then
    echo "running..."
  elif [ -s "$SPEEDTEST_FILE" ]; then
    cat "$SPEEDTEST_FILE"
  else
    echo "click to run"
  fi
}

# Rows are tab separated: key, kind, name, label. Rows that take a moment
# (pings, Tailscale) start with "..." and are filled in after the popup opens.
fill_popup() {
  local INTERFACE HARDWARE_TYPE IP MEDIA popup args i key kind name label row
  INTERFACE="$(interface)"
  HARDWARE_TYPE="$(networksetup -listnetworkserviceorder | grep -B 1 "Device: $INTERFACE" | head -n 1 | awk '{print $2}')"
  [ "$HARDWARE_TYPE" = "Wi-Fi" ] || HARDWARE_TYPE="Ethernet"
  IP="$(ipconfig getifaddr "$INTERFACE")"

  popup=()
  popup+=("$(printf 'header\theader\t%s %s\t%s' "$HARDWARE_TYPE" "${INTERFACE:-?}" "${IP:-disconnected}")")
  if [ "$HARDWARE_TYPE" = "Ethernet" ] && [ -n "$INTERFACE" ]; then
    # "autoselect (1000baseT <full-duplex>)" -> "1000baseT full-duplex"
    MEDIA="$(ifconfig "$INTERFACE" | awk -F'[()]' '/media:/ {print $2}' | tr -d '<>')"
    popup+=("$(printf 'link\tinfo\tLink\t%s' "${MEDIA:-unknown}")")
  fi
  popup+=("$(printf 'router\tinfo\tRouter\t...')")
  popup+=("$(printf 'internet\tinfo\tInternet\t...')")
  popup+=("$(printf 'dns\tinfo\tDNS\t%s' "$(dns_label)")")
  popup+=("$(printf 'tailscale\tinfo\tTailscale\t...')")
  popup+=("$(printf 'speedtest\tspeedtest\tSpeed test\t%s' "$(speedtest_label)")")
  popup+=("$(printf 'flush\tbutton\tFlush DNS cache\tsudo, in kitty')")
  popup+=("$(printf 'dhcp\tbutton\tRenew DHCP lease\tsudo, in kitty')")
  popup+=("$(printf 'settings\tbutton\tNetwork settings\t')")

  args=(--remove '/wifi\.popup\.row\..*/')
  for ((i = 0; i < ${#popup[@]}; i++)); do
    IFS=$'\t' read -r key kind name label <<<"${popup[$i]}"
    row="wifi.popup.row.$key"
    args+=(--clone "$row" wifi.popup.template
      --set "$row" position="popup.$ITEM" drawing=on icon="$name" label="$label")
    case "$kind" in
    header)
      args+=(--set "$row" icon.color="$GREY")
      ;;
    speedtest)
      args+=(--set "$row" icon.color="$BLUE" click_script="$CONFIG_DIR/plugins/wifi.sh speedtest")
      ;;
    button)
      args+=(--set "$row" icon.color="$GREEN" click_script="$CONFIG_DIR/plugins/wifi.sh $key")
      ;;
    esac
  done
  sketchybar "${args[@]}"
}

fill_slow_rows() {
  local gateway
  gateway="$(route -n get default 2>/dev/null | awk '/gateway:/ {print $2}')"
  sketchybar --set wifi.popup.row.router label="$(ping_label "${gateway:-192.168.88.1}")" &
  sketchybar --set wifi.popup.row.internet label="$(ping_label 1.1.1.1)" &
  local state
  state="$("$TAILSCALE" status --json 2>/dev/null | jq -r '.BackendState // empty')"
  case "$state" in
  Running) state="connected" ;;
  "") state="not installed or not running" ;;
  *) state="$(tr '[:upper:]' '[:lower:]' <<<"$state")" ;;
  esac
  sketchybar --set wifi.popup.row.tailscale label="$state"
  wait
}

speedtest() {
  [ -e "$SPEEDTEST_LOCK" ] && return
  touch "$SPEEDTEST_LOCK"
  sketchybar --set wifi.popup.row.speedtest label="running..."
  (
    # Only the speeds are shown, networkQuality's output also has the test
    # server and other details
    result="$(networkQuality -c -M 30 2>/dev/null |
      jq -r '"↓ \((.dl_throughput // 0) / 1e6 | floor)  ↑ \((.ul_throughput // 0) / 1e6 | floor) Mbps"' 2>/dev/null)"
    [ -n "$result" ] && echo "$result  $(date +%H:%M)" >"$SPEEDTEST_FILE"
    rm -f "$SPEEDTEST_LOCK"
    if [ -n "$result" ]; then
      sketchybar --set wifi.popup.row.speedtest label="$(cat "$SPEEDTEST_FILE")"
    else
      sketchybar --set wifi.popup.row.speedtest label="failed"
    fi
  ) >/dev/null 2>&1 &
  disown
}

run_in_kitty() {
  sketchybar --set $ITEM popup.drawing=off
  "$KITTY_RUN" "$1"
}

case "$1" in
speedtest)
  speedtest
  exit 0
  ;;
flush)
  run_in_kitty "sudo dscacheutil -flushcache && sudo killall -HUP mDNSResponder && echo 'DNS cache flushed'"
  exit 0
  ;;
dhcp)
  run_in_kitty "sudo ipconfig set $(interface) DHCP && echo 'DHCP lease renewed'"
  exit 0
  ;;
settings)
  sketchybar --set $ITEM popup.drawing=off
  open "x-apple.systempreferences:com.apple.Network-Settings.extension"
  exit 0
  ;;
esac

case "$SENDER" in
"wifi_change")
  update
  ;;
"mouse.clicked")
  [ "$BUTTON" = "right" ] || exit 0
  if [ "$(sketchybar --query $ITEM | jq -r '.popup.drawing')" = "on" ]; then
    sketchybar --set $ITEM popup.drawing=off
  else
    fill_popup
    sketchybar --set $ITEM popup.drawing=on
    fill_slow_rows
  fi
  ;;
"mouse.exited.global")
  sketchybar --set $ITEM popup.drawing=off
  ;;
esac
