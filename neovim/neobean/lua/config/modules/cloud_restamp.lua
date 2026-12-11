-- Filename: ~/github/dotfiles-latest/neovim/neobean/lua/config/modules/cloud_restamp.lua
-- ~/github/dotfiles-latest/neovim/neobean/lua/config/modules/cloud_restamp.lua
--
-- OneDrive (~/Library/CloudStorage) replaces a file about 2 s after I save
-- it: same text, a new inode and a modified time a few nanoseconds later
-- (2026-12-10, the daily-work note). Neovim only knows the time it saved, so
-- the next autosave printed "WARNING: The file has been changed since reading
-- it!!!" and the reload timer's checktime asked to load the file while I had
-- unsaved typing, with nothing changed in it.
--
-- For files under the given folders this remembers the text of each save and
-- of each read. When Neovim sees the file changed and its text is still that,
-- only the time changed: Neovim takes the new time and says nothing. A real
-- change (other text) goes the usual way: autoread reloads it, or Neovim asks
-- when the buffer has unsaved changes. Before a write, a file with the text
-- Neovim wrote gets back the time Neovim wrote it at, so the write doesn't
-- warn either

local M = {}

-- sha256 of the file's text as last written or read, by buffer
local known = {}
-- the file's modified time as Neovim last read or wrote it, by buffer
local stamps = {}

-- utimensat with nanoseconds: vim.uv.fs_utime takes a double and can't hit
-- the exact time Neovim compares against
local ffi = require("ffi")
pcall(ffi.cdef, [[
  typedef struct { long tv_sec; long tv_nsec; } cloud_restamp_ts;
  int utimensat(int dirfd, const char *path, const cloud_restamp_ts times[2], int flags);
]])
local AT_FDCWD, UTIME_OMIT = -2, -2 -- macOS values

local function set_mtime(path, sec, nsec)
  local times = ffi.new("cloud_restamp_ts[2]")
  times[0].tv_sec, times[0].tv_nsec = 0, UTIME_OMIT
  times[1].tv_sec, times[1].tv_nsec = sec, nsec
  return pcall(ffi.C.utimensat, AT_FDCWD, path, times, 0)
end

local function disk_hash(buf)
  local name = vim.api.nvim_buf_get_name(buf)
  local file = name ~= "" and io.open(name, "rb")
  if not file then
    return nil
  end
  local text = file:read("*a")
  file:close()
  return vim.fn.sha256(text)
end

-- the file on disk still has the text Neovim last wrote or read
local function only_restamped(buf)
  local hash = known[buf]
  return hash ~= nil and disk_hash(buf) == hash
end

function M.setup(dirs)
  local patterns = {}
  -- the folder as given and its real path (a buffer can have either name)
  for _, dir in ipairs(dirs) do
    local given = vim.fs.normalize(vim.fn.expand(dir))
    local real = vim.uv.fs_realpath(given)
    table.insert(patterns, given .. "/*")
    if real and vim.fs.normalize(real) ~= given then
      table.insert(patterns, vim.fs.normalize(real) .. "/*")
    end
  end
  local group = vim.api.nvim_create_augroup("cloud_restamp", { clear = true })

  vim.api.nvim_create_autocmd({ "BufReadPost", "BufWritePost", "FileChangedShellPost" }, {
    group = group,
    pattern = patterns,
    callback = function(args)
      known[args.buf] = disk_hash(args.buf)
      local stat = vim.uv.fs_stat(vim.api.nvim_buf_get_name(args.buf))
      stamps[args.buf] = stat and { sec = stat.mtime.sec, nsec = stat.mtime.nsec } or nil
    end,
  })

  vim.api.nvim_create_autocmd("BufWipeout", {
    group = group,
    pattern = patterns,
    callback = function(args)
      known[args.buf], stamps[args.buf] = nil, nil
    end,
  })

  -- with this autocmd Neovim doesn't prompt by itself: "ask" is what it would
  -- do without one (autoread included), "" keeps the buffer and the new time
  vim.api.nvim_create_autocmd("FileChangedShell", {
    group = group,
    pattern = patterns,
    callback = function(args)
      local reason = vim.v.fcs_reason
      if (reason == "changed" or reason == "conflict" or reason == "time") and only_restamped(args.buf) then
        vim.v.fcs_choice = ""
      else
        vim.v.fcs_choice = "ask"
      end
    end,
  })

  -- A write checks the time too ("changed since reading it") against the
  -- time of the last read or write, which checktime doesn't change. So
  -- right before a write, when the file still has the text Neovim wrote,
  -- its time goes back to that one and the write goes through quietly.
  -- BufWritePre runs before Neovim looks at the file
  vim.api.nvim_create_autocmd("BufWritePre", {
    group = group,
    pattern = patterns,
    callback = function(args)
      local mine = stamps[args.buf]
      local now = mine and vim.uv.fs_stat(vim.api.nvim_buf_get_name(args.buf))
      if not now or (now.mtime.sec == mine.sec and now.mtime.nsec == mine.nsec) then
        return
      end
      if only_restamped(args.buf) then
        set_mtime(vim.api.nvim_buf_get_name(args.buf), mine.sec, mine.nsec)
      end
    end,
  })
end

return M
