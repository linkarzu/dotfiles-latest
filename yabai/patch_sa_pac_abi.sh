#!/bin/bash

# Filename: ~/github/dotfiles-latest/yabai/patch_sa_pac_abi.sh
#
# Makes the yabai scripting addition load into Dock on macOS Sequoia.
#
# yabai builds after 7.1.15 are compiled on Tahoe, so the SA loader's arm64e
# slice says PAC ABI v1 (caps 0x81), while Sequoia's Dock is PAC ABI v0
# (caps 0x80). The kernel refuses to inject a v1 loader into a v0 process and
# `sudo yabai --load-sa` fails with:
#   could not spawn remote thread: (os/kern) protection failure
# Changing the loader's caps byte to Dock's and re-signing it fixes that.
# https://github.com/asmvik/yabai/issues/2686
#
# The osax is replaced on every yabai upgrade, so run this after each one
# (scripting-addition.sh does). It needs root; without it, it re-runs itself
# with sudo. It does nothing when the loader already matches Dock (Tahoe).

loader="/Library/ScriptingAdditions/yabai.osax/Contents/MacOS/loader"
dock="/System/Library/CoreServices/Dock.app/Contents/MacOS/Dock"

if [ "$(id -u)" -ne 0 ]; then
  exec sudo "$0" "$@"
fi

if [ ! -f "$loader" ]; then
  echo "SA loader not found: $loader"
  echo "Run 'sudo yabai --load-sa' once to install it, then run this again"
  exit 1
fi

# caps of Dock's arm64e slice, like 0x80
dock_caps=$(otool -arch arm64e -h "$dock" | awk '$1 ~ /^0x/ {print $4; exit}')
if [ -z "$dock_caps" ]; then
  echo "Could not read Dock's arm64e caps, nothing patched"
  exit 1
fi

# Index and file offset of the loader's arm64e slice, and its caps
read -r arch_index slice_offset loader_caps <<<"$(otool -f "$loader" | awk '
  /^architecture/ {i = $2; caps = ""}
  /capabilities/ {caps = $2}
  /cputype 16777228/ {arm = 1}
  /cpusubtype 2$/ && arm {e = 1}
  /offset/ && e && caps != "" {print i, $2, caps; exit}
  /align/ {arm = 0; e = 0}
')"

if [ -z "$slice_offset" ]; then
  echo "No arm64e slice found in $loader, nothing patched"
  exit 1
fi

if [ "$loader_caps" = "$dock_caps" ]; then
  echo "SA loader already matches Dock (caps $dock_caps), nothing to patch"
  exit 0
fi

byte=$(printf '\\x%02x' "$((dock_caps))")
# Fat header is 8 bytes, each fat_arch 20, cpusubtype's caps byte is the 5th
# (big endian). In the slice's Mach-O header it's byte 11 (little endian).
printf "$byte" | dd of="$loader" bs=1 seek=$((8 + arch_index * 20 + 4)) count=1 conv=notrunc 2>/dev/null
printf "$byte" | dd of="$loader" bs=1 seek=$((slice_offset + 11)) count=1 conv=notrunc 2>/dev/null
codesign -f -s - "$loader" 2>/dev/null

echo "Patched SA loader caps $loader_caps -> $dock_caps and re-signed it"
