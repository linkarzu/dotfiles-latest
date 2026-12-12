#!/bin/bash

POPUP_OFF='sketchybar --set apple.logo popup.drawing=off'
POPUP_CLICK_SCRIPT="/opt/homebrew/bin/hs -c 'if applePopup then applePopup.toggle() end'"

apple_logo=(
  icon=$APPLE
  # Here you can change the icon color
  icon.color=$GREEN
  padding_right=0
  label.drawing=off
  click_script="$POPUP_CLICK_SCRIPT"
  popup.height=35
)

apple_prefs=(
  icon=$PREFERENCES
  label="Preferences"
  click_script="open -a 'System Preferences'; $POPUP_OFF"
)

apple_activity=(
  icon=$ACTIVITY
  label="Activity"
  click_script="open -a 'Activity Monitor'; $POPUP_OFF"
)

apple_lock=(
  icon=$LOCK
  label="Lock Screen"
  click_script="pmset displaysleepnow; $POPUP_OFF"
)

apple_bluetooth=(
  icon=$BLUETOOTH
  label="BT Restart"
  click_script="open btt://execute_assigned_actions_for_trigger/?uuid=A85489BC-14EE-4332-9985-EF0C39F97389; $POPUP_OFF"
)

apple_restart=(
  icon=$RESTART
  label="Restart"
  click_script="~/github/dotfiles-latest/scripts/macos/mac/misc/220-restartConfirm.sh; $POPUP_OFF"
)

# The sketchybar zoom (zoom.sh) under the logo when it isn't 100%. A zero width
# item before the logo, its label centered on the logo's column like the
# calendar's date and time, and the logo moves up to make room.
if ((SKETCHYBAR_ZOOM != 100)); then
  apple_logo+=(icon.y_offset=3)
  apple_zoom=(
    # No % sign, so the number stays under the logo and off the app icon
    label="${SKETCHYBAR_ZOOM}"
    label.font="$STACKED_FONT"
    label.color=$GREEN
    # Centers the 3 digits under the logo, a wider column put them over the app icon
    label.width=15
    label.align=center
    label.y_offset=-9
    label.padding_left=0
    label.padding_right=0
    icon.drawing=off
    # 1pt left, so the digits' center is the logo's center. The right padding
    # gives it back, the logo stays where it was.
    padding_left=-1
    padding_right=1
    width=0
    click_script="$POPUP_CLICK_SCRIPT"
  )
  sketchybar --add item apple.zoom left --set apple.zoom "${apple_zoom[@]}"
fi

sketchybar --add item apple.logo left \
  --set apple.logo "${apple_logo[@]}" \
  \
  --add item apple.prefs popup.apple.logo \
  --set apple.prefs "${apple_prefs[@]}" \
  \
  --add item apple.activity popup.apple.logo \
  --set apple.activity "${apple_activity[@]}" \
  \
  --add item apple.lock popup.apple.logo \
  --set apple.lock "${apple_lock[@]}" \
  \
  --add item apple.bluetooth popup.apple.logo \
  --set apple.bluetooth "${apple_bluetooth[@]}" \
  \
  --add item apple.restart popup.apple.logo \
  --set apple.restart "${apple_restart[@]}"
