#!/bin/bash

# Filename: ~/github/dotfiles-latest/sketchybar/felixkratz-linkarzu/plugins/brew.sh

source "$CONFIG_DIR/colors.sh"

# Moving the mouse out of the popup closes it
if [ "$SENDER" = "mouse.exited.global" ]; then
  sketchybar --set "$NAME" popup.drawing=off
  exit 0
fi

# This script used to run `brew outdated` directly from SketchyBar's plugin
# shell (`#!/bin/bash`). In that non-interactive SketchyBar environment,
# Homebrew could find `brew` but crashed inside its Ruby process/cask handling.
# Running the same command through `zsh -lc` uses a login zsh like the terminal,
# where `brew outdated` works reliably.
# --verbose adds the versions ("bat (0.26.1) < 0.27.0") so the popup can show
# them, the count is the number of lines.
if OUTDATED="$(zsh -lc 'brew outdated --verbose')"; then
  COUNT="$(printf '%s' "$OUTDATED" | grep -c .)"
else
  COUNT="!"
  COLOR=$RED
fi

case "$COUNT" in
[6-9][0-9] | [1-9][0-9][0-9]*)
  COLOR=0xffef555f
  ;;
[3-5][0-9])
  COLOR=$ORANGE
  ;;
[1-2][0-9])
  COLOR=$YELLOW
  ;;
[1-9])
  COLOR=$WHITE
  ;;
0)
  COLOR=$GREEN
  COUNT=􀆅
  ;;
esac

# The popup: a header, a row per outdated package (at most MAX_ROWS, then
# "+N more"), then "Upgrade all". Rows are tab separated: kind, name, label.
MAX_ROWS=15
CLICK="$CONFIG_DIR/plugins/brew_click.sh"
CLOSE="sketchybar --set $NAME popup.drawing=off"

popup=()
if [ "$COUNT" = "!" ]; then
  popup+=("$(printf 'header\tbrew outdated failed\t')")
elif [ "$COUNT" = "􀆅" ]; then
  popup+=("$(printf 'header\tEverything is up to date\t')")
else
  popup+=("$(printf 'header\t%s outdated\tinstalled → new' "$COUNT")")
  shown=0
  while IFS= read -r line; do
    [ -z "$line" ] && continue
    if [ "$shown" -ge "$MAX_ROWS" ]; then
      popup+=("$(printf 'more\t+%s more\t' "$((COUNT - MAX_ROWS))")")
      break
    fi
    # "name (old1, old2) < new" for formulae, "name (old) != new" for casks
    pkg="${line%% *}"
    old="$(sed -E 's/^[^ ]+ \((.*)\) .*$/\1/; s/.*, //' <<<"$line")"
    new="${line##* }"
    popup+=("$(printf 'pkg\t%s\t%s → %s' "$pkg" "$old" "$new")")
    shown=$((shown + 1))
  done <<<"$OUTDATED"
fi
popup+=("$(printf 'upgrade\t􀐛  Upgrade all\tupdate && upgrade')")

args=(--remove '/brew\.popup\.row\..*/')
for ((i = 0; i < ${#popup[@]}; i++)); do
  IFS=$'\t' read -r kind name label <<<"${popup[$i]}"
  row="brew.popup.row.$i"
  args+=(--clone "$row" brew.popup.template
    --set "$row" position="popup.$NAME" drawing=on icon="$name" label="$label")
  case "$kind" in
  header | more)
    args+=(--set "$row" icon.color="$GREY" click_script="$CLOSE")
    ;;
  pkg)
    args+=(--set "$row" icon.color="$WHITE" click_script="$CLICK upgrade '$name'")
    ;;
  upgrade)
    args+=(--set "$row" icon.color="$GREEN" click_script="$CLICK upgrade")
    ;;
  esac
done

sketchybar --set "$NAME" label="$COUNT" icon.color="$COLOR" "${args[@]}"
