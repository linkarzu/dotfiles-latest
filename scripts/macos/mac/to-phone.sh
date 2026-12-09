#!/usr/bin/env bash
# to-phone: send files (a video we're making, images) from the Mac to my
# iPhone with Taildrop, Tailscale's file sending, so I get them when I'm out.
# They land in the iPhone's Files app, On My iPhone -> Tailscale, and from
# there Share -> Save Video / Save Image, AirDrop, WhatsApp...
#
#   to-phone video.mp4 thumbnail.png
#
# The phone is the iOS device on the tailnet that's online right now (the
# Tailscale VPN on in the phone, as it is when Blink connects), so its name
# stays out of this public repo. TO_PHONE_HOST=<tailscale name or IP> picks
# another one
#
# Linked as ~/.local/bin/to-phone

export PATH="/opt/homebrew/bin:$HOME/.local/bin:/usr/bin:/bin:/usr/sbin:/sbin"

if [ "$#" -eq 0 ]; then
  echo "usage: to-phone <files...>" >&2
  exit 2
fi

for f in "$@"; do
  if [ ! -f "$f" ]; then
    echo "to-phone: not a file: $f" >&2
    exit 1
  fi
done

if ! command -v tailscale >/dev/null 2>&1; then
  echo "to-phone: tailscale isn't installed" >&2
  exit 1
fi

target="${TO_PHONE_HOST:-}"
if [ -z "$target" ]; then
  # IP and name of each online iOS peer, one per line
  phones="$(tailscale status --json | python3 -I -c '
import json, sys
d = json.load(sys.stdin)
for p in (d.get("Peer") or {}).values():
    if p.get("OS") == "iOS" and p.get("Online") and p.get("TailscaleIPs"):
        print(p["TailscaleIPs"][0], p.get("DNSName", "").split(".")[0])
')"
  if [ -z "$phones" ]; then
    echo "to-phone: no iPhone online on Tailscale, turn Tailscale on in the phone" >&2
    exit 1
  fi
  if [ "$(printf '%s\n' "$phones" | wc -l)" -gt 1 ]; then
    echo "to-phone: more than one iOS device online, pick one with TO_PHONE_HOST:" >&2
    printf '  %s\n' "$phones" >&2
    exit 1
  fi
  target="${phones%% *}"
  name="${phones#* }"
else
  name="$target"
fi

total="$(du -ch "$@" | tail -1 | awk '{print $1}')"
echo "Sending $# file(s), $total, to $name..."
if ! tailscale file cp "$@" "$target:"; then
  echo "to-phone: Taildrop failed" >&2
  exit 1
fi
echo "Sent. On the iPhone: Files -> On My iPhone -> Tailscale"
