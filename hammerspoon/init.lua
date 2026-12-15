-- Filename: ~/github/dotfiles-latest/hammerspoon/init.lua
-- ~/github/dotfiles-latest/hammerspoon/init.lua

-- require("cursor_escape")
-- require("lgtv_init")
hs.autoLaunch(true)
require("hs.ipc")

local obsMeetingManagerModules = os.getenv("HOME")
  .. "/github/dotfiles-private/scripts/macos/mac/obs-meeting-manager/hammerspoon/?.lua"
package.path = obsMeetingManagerModules .. ";" .. package.path

require("move_mouse_to_corner")
require("clipboard_feedback")
opencodePopup = require("opencode_popup")
applePopup = require("apple_popup")
qatBorder = require("qat_border").start()
displayMirrorToggle = require("display_mirror_toggle")
require("obs_aitum")
-- Big text to read on stream, on the MacBook display (Neovim calls it through hs -c)
teleprompter = require("teleprompter")
-- Streaming monitor on the ProArt, loaded here so a reload with it shown
-- gives yabai's padding back (it shrinks the ProArt's tiling to its apps' box)
require("stream_monitor")
require("obs_brave_audio")
require("youtube_studio_dual_stream")
require("dnd")
