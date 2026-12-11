#!/usr/bin/env bash

# Filename: ~/github/dotfiles-latest/scripts/macos/mac/misc/300-dailyNote.sh
# ~/github/dotfiles-latest/scripts/macos/mac/misc/300-dailyNote.sh

# # I tried replacing BetterTouchTool with this, never worked, so fuck it
# # Bring the app to the foreground if it is already open. If not open, launch it
# osascript -e 'tell application "kitty" to activate'
# sleep 0.3
# # Then when I'm in kitty, I need to press ctrl+b and then the number 1 by itself
# # That will execute the tmux command that I need
# osascript -e 'tell application "System Events" to keystroke "b" using {control down}'
# sleep 0.3
# osascript -e 'tell application "System Events" to keystroke "1"'
# sleep 0.3

mode="${DAILY_NOTE_MODE:-${1:-personal}}"

personal_note_template=$(
  cat <<'EOF'
## Daily Note
EOF
)

work_note_template=$(
  cat <<'EOF'
## WORK DAILY NOTE

## Incomplete Tasks

```tasks
not done
# short mode
hide task count
hide tags
group by function task.tags
```

## Completed Tasks

```tasks
done
hide task count
hide tags
group by function task.tags
```
EOF
)

# Specify below the directory in which you want to create your daily note
if [ "$mode" = "work" ]; then
  work_env_file="$HOME/github/dotfiles-private/work/work-env.sh"
  if [ ! -f "$work_env_file" ]; then
    echo "Missing work env file: $work_env_file" >>/tmp/300-dailyNote-debug.log
    exit 1
  fi
  # shellcheck disable=SC1090
  source "$work_env_file"
  main_repo_dir="$WORK_OBSIDIAN_DIR"
  main_note_dir="${DAILY_NOTE_MAIN_NOTE_DIR:-$WORK_DAILY_NOTE_DIR}"
  kitty_sess_file="$WORK_DAILY_KITTY_SESSION_FILE"
  note_template="$work_note_template"
elif [ "$mode" = "private" ]; then
  # Kept off stream and out of the company OneDrive, in the private repo
  main_repo_dir="$HOME/github/dotfiles-private/notes"
  main_note_dir="$main_repo_dir/250-daily"
  kitty_sess_file="$HOME/github/dotfiles-private/kitty/daily-private.kitty-session"
  note_template="$personal_note_template"
else
  main_repo_dir="$HOME/github/notes"
  main_note_dir="$HOME/github/notes/250-daily"
  kitty_sess_file="$HOME/github/dotfiles-latest/kitty/sessions/daily.kitty-session"
  note_template="$personal_note_template"
fi

# Get current date components
# DAILY_NOTE_DATE=YYYY-MM-DD targets another day's note, used by voice-inbox
# so a capture lands in the note of the day it was recorded
date_args=()
if [ -n "${DAILY_NOTE_DATE:-}" ]; then
  if ! date -j -f "%Y-%m-%d" "$DAILY_NOTE_DATE" +"%Y" >/dev/null 2>&1; then
    echo "Invalid DAILY_NOTE_DATE: $DAILY_NOTE_DATE" >&2
    exit 1
  fi
  date_args=(-j -f "%Y-%m-%d" "$DAILY_NOTE_DATE")
fi
current_year=$(date "${date_args[@]}" +"%Y")
current_month_num=$(date "${date_args[@]}" +"%m")
current_month_abbr=$(date "${date_args[@]}" +"%b")
current_day=$(date "${date_args[@]}" +"%d")
current_weekday=$(date "${date_args[@]}" +"%A")

# Construct the directory structure and filename
note_dir=${main_note_dir}/${current_year}/${current_month_num}-${current_month_abbr}
note_name=${current_year}-${current_month_num}-${current_day}-${current_weekday}
full_path=${note_dir}/${note_name}.md

# Check if the directory exists, if not, create it
if [ ! -d "$note_dir" ]; then
  mkdir -p "$note_dir"
fi

# Create the daily note if it does not already exist
if [ ! -f "$full_path" ]; then
  cat <<EOF >"$full_path"
# ${note_name}

${note_template}

EOF
fi

if [ "${DAILY_NOTE_CREATE_ONLY:-0}" = "1" ]; then
  printf '%s\n' "$full_path"
  exit 0
fi

###############################################################################
#                      Daily note with Kitty Sessions
###############################################################################

# # If a kitty window with today's title already exists, focus it and exit
# if kitten @ ls | jq -e --arg t "^${note_name}$" '.[] | .tabs[] | .windows[] | select(.title|test($t))' >/dev/null; then
#   kitten @ focus-window --match "title:^${note_name}$"
#   # kitten @ action goto_session "$kitty_sess_file"
#   # echo "accessed 1"
#   exit 0
# fi

# If today's date_path exists in the session file, just jump to the session
if grep -Fq "${note_name}.md" "$kitty_sess_file"; then
  kitten @ action goto_session "$kitty_sess_file"
  # echo "accessed 2"
  exit 0
fi

# Build the exact launch command line with today's file path
# The +cd below is used to change the :pwd within Neovim. I need to change it
# when it starts so that I can search for tasks, video ideas, etc with snacks in
# that directory
launch_cmd="launch --title \"${note_name}\" /bin/zsh -i -c 'export MD_HEADING_BG=transparent; NVIM_APPNAME=neobean nvim +cd\\\ \"${main_repo_dir}\" +norm\\\ gg \"${full_path}\"'"
# launch_cmd="launch --title \"${note_name}\" /bin/zsh -i -c 'export MD_HEADING_BG=transparent; NVIM_APPNAME=neobean nvim +norm\\\ G \"${full_path}\"'"

# Safely update the lines below the marker comments in the kitty session file
# - Replace the line after "# kitty_session_cd_line" with: cd $note_dir
# - Replace the line after "# kitty_session_launch_line" with: $launch_cmd
awk -v dir="$note_dir" -v launch="$launch_cmd" '
  /^# kitty_session_cd_line$/    { print; getline; print "cd " dir; next }
  /^# kitty_session_launch_line$/ { print; getline; print launch; next }
  { print }
' "$kitty_sess_file" >"${kitty_sess_file}.tmp" && mv "${kitty_sess_file}.tmp" "$kitty_sess_file"

# If we make it to this point, the kitty session file was updated, so we'll
# close the session and then open it, in case yesterday's session is still open
kitten @ action close_session "$kitty_sess_file"
kitten @ action goto_session "$kitty_sess_file"

###############################################################################
#                      Daily note with Tmux Sessions
###############################################################################

# # Use note name as the session name
# tmux_session_name=${note_name}
#
# # Check if a tmux session with the note name already exists
# if ! tmux has-session -t="$tmux_session_name" 2>/dev/null; then
#   # Create a new tmux session with the note name in detached mode and start
#   # neovim with the daily note, cursor at the last line
#   # + tells neovim to execute a command after opening and G goes to last line
#   # Opened neovim with export NVIM_APPNAME='neobean' && nvim lamw25wmal
#   # Otherwise the instance that was opened always had plugin updates, even though it was neobean
#   # tmux new-session -d -s "$tmux_session_name" -c "$note_dir" "NVIM_APPNAME=neobean nvim +norm\ Go +startinsert $full_path"
#   tmux new-session -d -s "$tmux_session_name" -c "$note_dir" "export MD_HEADING_BG=transparent && NVIM_APPNAME=neobean nvim +norm\ G $full_path"
#   # tmux new-session -d -s "$tmux_session_name" "nvim +norm\ G $full_path"
#   # Create a new tmux session with the note name in detached mode and start neovim with the daily note
#   # tmux new-session -d -s "$tmux_session_name" "nvim $full_path"
# fi
#
# # Check if neovim is running, if not open it
# if ! tmux list-panes -t "$tmux_session_name" -F "#{pane_current_command}" | grep -q "nvim"; then
#   tmux send-keys -t "$tmux_session_name" "NVIM_APPNAME=neobean nvim" C-m
#   tmux send-keys -t "$tmux_session_name" "s"
# fi
#
# # Switch to the tmux session with the note name
# tmux switch-client -t "$tmux_session_name"
