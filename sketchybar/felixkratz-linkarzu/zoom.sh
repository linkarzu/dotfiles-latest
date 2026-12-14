#!/usr/bin/env bash

# Filename: ~/github/dotfiles-latest/sketchybar/felixkratz-linkarzu/zoom.sh
#
# Sketchybar zoom: one percentage (100 is the normal size, 115 makes the bar and
# every item 15% bigger) for all displays. Set it from the QAT (w+t) with
# 320-sketchybarZoom.sh.
#
# Sourced by sketchybarrc, by the plugins that set sizes at runtime, by yabairc
# (its top padding follows the bar's height) and by the QAT script. When the
# zoom isn't 100 it defines a sketchybar function that multiplies every size
# property (heights, widths, paddings, offsets, corner radius, font sizes,
# graph widths) before calling the real sketchybar, so the item files keep
# their numbers written for 100%.

SKETCHYBAR_ZOOM_FILE="${XDG_STATE_HOME:-$HOME/.local/state}/sketchybar/zoom"
SKETCHYBAR_ZOOM_MIN=50
SKETCHYBAR_ZOOM_MAX=300

# The bar's height and y_offset at 100%. sketchybarrc uses them for the bar and
# yabairc for how much lower the bar ends at another zoom.
SKETCHYBAR_BAR_HEIGHT=45
SKETCHYBAR_BAR_Y_OFFSET=-5

# Prints the saved zoom, 100 when there's none or it isn't a valid number.
sketchybar_zoom_percent() {
  local value=""
  [[ -r "$SKETCHYBAR_ZOOM_FILE" ]] && read -r value <"$SKETCHYBAR_ZOOM_FILE"
  if [[ "$value" =~ ^[0-9]+$ ]] && ((10#$value >= SKETCHYBAR_ZOOM_MIN && 10#$value <= SKETCHYBAR_ZOOM_MAX)); then
    printf '%s\n' "$((10#$value))"
  else
    printf '100\n'
  fi
}

# sketchybar_zoom_scale <number> <percent> <decimals 0|1>
# Prints number * percent / 100, rounded half away from zero. Plain bash, no
# awk: sketchybarrc calls it hundreds of times while the bar loads.
sketchybar_zoom_scale() {
  local value="$1" percent="$2" decimals="${3:-0}" sign="" int frac tenths result
  if [[ "$value" == -* ]]; then
    sign="-"
    value="${value#-}"
  fi
  int="${value%%.*}"
  frac=0
  [[ "$value" == *.* ]] && frac="${value#*.}"
  frac="${frac:0:1}"
  tenths=$((10#${int:-0} * 10 + 10#${frac:-0}))
  if ((decimals == 0)); then
    result=$(((tenths * percent + 500) / 1000))
    ((result == 0)) && sign=""
    printf '%s%s\n' "$sign" "$result"
  else
    result=$(((tenths * percent + 50) / 100))
    ((result == 0)) && sign=""
    printf '%s%s.%s\n' "$sign" "$((result / 10))" "$((result % 10))"
  fi
}

# How many points lower the bar ends at this zoom than at 100%, for yabai's top
# padding.
sketchybar_zoom_extra() {
  local percent="${1:-$(sketchybar_zoom_percent)}" height offset
  height="$(sketchybar_zoom_scale "$SKETCHYBAR_BAR_HEIGHT" "$percent" 0)"
  offset="$(sketchybar_zoom_scale "$SKETCHYBAR_BAR_Y_OFFSET" "$percent" 0)"
  printf '%s\n' "$((height + offset - SKETCHYBAR_BAR_HEIGHT - SKETCHYBAR_BAR_Y_OFFSET))"
}

# sketchybar_display_top_reserve <WxH of the yabai display frame>
# Points yabai already keeps clear at the top of that display's spaces, so the
# bar ends that much less below them. The MacBook 14 inch screen at its default
# 1512x982 keeps its notch (32pt) out even with the menu bar hidden; the other
# displays keep nothing, the menu bar auto-hides.
sketchybar_display_top_reserve() {
  case "$1" in
  1512x982) printf '32\n' ;;
  *) printf '0\n' ;;
  esac
}

SKETCHYBAR_ZOOM="$(sketchybar_zoom_percent)"

if ((SKETCHYBAR_ZOOM != 100)); then
  # Same arguments as sketchybar, with the sizes multiplied by the zoom.
  sketchybar() {
    local args=() arg key prop value font_size add_state=0 number='^-?[0-9]+(\.[0-9]+)?$'
    for arg in "$@"; do
      # --add graph <name> <position> <width>: the 4th word is the width
      case "$add_state" in
      1) [[ "$arg" == graph ]] && add_state=2 || add_state=0 ;;
      2) add_state=3 ;;
      3) add_state=4 ;;
      4)
        add_state=0
        if [[ "$arg" =~ $number ]]; then
          args+=("$(sketchybar_zoom_scale "$arg" "$SKETCHYBAR_ZOOM" 0)")
          continue
        fi
        ;;
      esac
      [[ "$arg" == --add ]] && add_state=1

      if [[ "$arg" == *=* && "$arg" != -* ]]; then
        key="${arg%%=*}"
        value="${arg#*=}"
        prop="${key##*.}"
        case "$prop" in
        height | width | y_offset | x_offset | padding_left | padding_right | corner_radius | margin | border_width)
          if [[ "$value" =~ $number ]]; then
            arg="$key=$(sketchybar_zoom_scale "$value" "$SKETCHYBAR_ZOOM" 0)"
          fi
          ;;
        size)
          # icon.font.size=20
          if [[ "$key" == *font.size && "$value" =~ $number ]]; then
            arg="$key=$(sketchybar_zoom_scale "$value" "$SKETCHYBAR_ZOOM" 1)"
          fi
          ;;
        font)
          # "<family>:<style>:<size>"
          font_size="${value##*:}"
          if [[ "$value" == *:* && "$font_size" =~ $number ]]; then
            arg="$key=${value%:*}:$(sketchybar_zoom_scale "$font_size" "$SKETCHYBAR_ZOOM" 1)"
          fi
          ;;
        esac
      fi
      args+=("$arg")
    done
    command sketchybar "${args[@]}"
  }
fi
