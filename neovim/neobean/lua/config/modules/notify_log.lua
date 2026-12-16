-- Filename: ~/github/dotfiles-latest/neovim/neobean/lua/config/modules/notify_log.lua
-- ~/github/dotfiles-latest/neovim/neobean/lua/config/modules/notify_log.lua
--
-- Keeps every error and warning Neovim shows me in a file, so they survive a
-- restart (2026-12-16). Errors popped up during the day and by the time I
-- asked Claude to check them they were gone: they only live in :messages and
-- :Noice history, and a restart clears both.
--
-- Everything I see goes through Noice (vim.notify and the message area), so
-- this wraps Noice's message manager: each message with level error or warn
-- is added to ~/.local/state/neobean/logs/notify-errors.log with the time.
-- The same text again within a minute is skipped, so an error that repeats on
-- every redraw doesn't flood the file.
--
-- On startup the file is trimmed: entries older than 7 days go, and if it's
-- still over 1 MB only the newest half is kept

local M = {}

M.path = vim.fn.stdpath("state") .. "/logs/notify-errors.log"
local max_days = 7
local max_bytes = 1024 * 1024
local repeat_seconds = 60

-- when each text was last written, for the repeat check
local last_seen = {}
-- text last logged for each Noice message id (Noice re-adds a message when
-- it updates it)
local logged = {}

-- Entries start with "YYYY-MM-DD HH:MM:SS LEVEL", continuation lines with two
-- spaces. Drop entries older than max_days, then halve when over max_bytes
local function trim()
  local f = io.open(M.path, "r")
  if not f then
    return
  end
  local lines = vim.split(f:read("*a"), "\n", { trimempty = true })
  f:close()
  local cutoff = os.date("%Y-%m-%d %H:%M:%S", os.time() - max_days * 86400)
  local start = #lines + 1
  for i, line in ipairs(lines) do
    local stamp = line:match("^(%d%d%d%d%-%d%d%-%d%d %d%d:%d%d:%d%d) ")
    if stamp and stamp >= cutoff then
      start = i
      break
    end
  end
  local kept = vim.list_slice(lines, start)
  local size = 0
  for _, line in ipairs(kept) do
    size = size + #line + 1
  end
  if size > max_bytes then
    -- cut at the first entry in the second half
    local from = math.max(1, math.floor(#kept / 2))
    while from <= #kept and not kept[from]:match("^%d%d%d%d%-") do
      from = from + 1
    end
    kept = vim.list_slice(kept, from)
  end
  if start == 1 and #kept == #lines then
    return
  end
  f = io.open(M.path, "w")
  if f then
    f:write(#kept > 0 and table.concat(kept, "\n") .. "\n" or "")
    f:close()
  end
end

local function write(level, source, text)
  local now = os.time()
  if last_seen[text] and now - last_seen[text] < repeat_seconds then
    return
  end
  last_seen[text] = now
  local f = io.open(M.path, "a")
  if not f then
    return
  end
  local body = text:gsub("\n", "\n  ")
  f:write(string.format("%s %s [%s] %s\n", os.date("%Y-%m-%d %H:%M:%S", now), level:upper(), source, body))
  f:close()
end

---@param message NoiceMessage
local function on_add(message)
  local level = message.level
  if level ~= "error" and level ~= "warn" then
    return
  end
  local ok, text = pcall(message.content, message)
  if not ok or not text or vim.trim(text) == "" then
    return
  end
  text = vim.trim(text)
  if logged[message.id] == text then
    return
  end
  logged[message.id] = text
  local source = message.event or "?"
  local title = message.opts and message.opts.title
  if title and title ~= "" then
    source = source .. ": " .. title
  end
  write(level, source, text)
end

function M.setup()
  vim.fn.mkdir(vim.fn.fnamemodify(M.path, ":h"), "p")
  pcall(trim)
  local ok, manager = pcall(require, "noice.message.manager")
  if not ok or manager._notify_log_wrapped then
    return
  end
  manager._notify_log_wrapped = true
  local add = manager.add
  manager.add = function(message)
    add(message)
    pcall(on_add, message)
  end
end

return M
