#!/bin/bash

# Filename: ~/github/dotfiles-latest/scripts/macos/mac/pmset-disablesleep-sudoers.sh
# ~/github/dotfiles-latest/scripts/macos/mac/pmset-disablesleep-sudoers.sh

# Lets me run `pmset -a disablesleep 1` and `pmset -a disablesleep 0` as root
# without a password, and nothing else of pmset. The daily note wrapper
# ~/github/dotfiles-latest/scripts/macos/mac/misc/302-dailyNoteAwake.sh uses it
# to keep the Mac awake with the lid closed while the note is open
# Run it once per Mac, it asks for the sudo password

user_name=$(whoami)
sudoers_file=/private/etc/sudoers.d/pmset-disablesleep
temp_file=$(mktemp)

# sudoers matches the arguments exactly, so only these two commands are allowed
echo "$user_name ALL=(root) NOPASSWD: /usr/bin/pmset -a disablesleep 0, /usr/bin/pmset -a disablesleep 1" >"$temp_file"

# visudo returns non-zero if there's a syntax error, a broken file in
# sudoers.d can break sudo
if sudo visudo -c -f "$temp_file"; then
  sudo mv "$temp_file" "$sudoers_file"
  sudo chown root:wheel "$sudoers_file"
  sudo chmod 0440 "$sudoers_file"
  echo "Created $sudoers_file"
else
  rm -f "$temp_file"
  echo "Failed to validate the sudoers file, nothing changed"
  exit 1
fi

if sudo -n /usr/bin/pmset -a disablesleep 0 && sudo -n /usr/bin/pmset -a disablesleep 1; then
  echo "Works: pmset disablesleep runs without a password"
  echo "Lid-close sleep is off now (the daily note is usually open), it goes back on when the note closes"
else
  echo "sudo -n pmset still asks for a password, check $sudoers_file"
  exit 1
fi
