-- Filename: ~/github/dotfiles-latest/neovim/neobean/lua/plugins/lualine.lua
-- ~/github/dotfiles-latest/neovim/neobean/lua/plugins/lualine.lua
--
-- I think I grabbed the config from this plugin using Folke's lazyvim.org and
-- just made some changes on the top
-- http://www.lazyvim.org/plugins/ui#lualinenvim

-- Filename: ~/github/dotfiles-latest/neovim/neobean/lua/plugins/lualine.lua
-- Description: Optimized Lualine configuration for Neovim.

-- Other separator symbols:
-- █
--   
--   
--   
--   
--   

-- Require the colors.lua module and access the colors directly without
-- additional file reads
local colors = require("config.colors")
local icons = LazyVim.config.icons

-- Cache system
local cache = {
  branch = "",
  branch_color = nil,
  commit_hash = "",
  file_permissions = { perms = "", color = colors["linkarzu_color03"] },
}

-- Set up autocmds for cache updates
vim.api.nvim_create_autocmd({ "BufEnter", "FocusGained" }, {
  callback = function()
    -- Update git branch
    local branch = vim.fn.system("git rev-parse --abbrev-ref HEAD 2>/dev/null"):gsub("\n", "")
    cache.branch = vim.v.shell_error == 0 and branch or "not in a github repo"
    cache.branch_color = (cache.branch == "live") and { fg = colors["linkarzu_color11"], gui = "bold" } or nil
    -- Update commit hash only for dotfiles-latest repo
    local git_dir = vim.fn.system("git rev-parse --git-dir 2>/dev/null"):gsub("\n", "")
    if git_dir ~= "" then
      local repo_root = vim.fn.system("git rev-parse --show-toplevel 2>/dev/null"):gsub("\n", "")
      if repo_root:match("dotfiles%-latest$") then
        cache.commit_hash = vim.fn.system("git rev-parse --short=7 HEAD"):gsub("\n", "")
      else
        cache.commit_hash = ""
      end
    else
      cache.commit_hash = ""
    end
  end,
})

vim.api.nvim_create_autocmd({ "BufWritePost", "BufEnter" }, {
  callback = function()
    if vim.bo.filetype ~= "sh" then
      cache.file_permissions = { perms = "", color = colors["linkarzu_color03"] }
      return
    end
    local file_path = vim.fn.expand("%:p")
    local permissions = file_path and vim.fn.getfperm(file_path) or "No File"
    local owner_permissions = permissions:sub(1, 3)
    cache.file_permissions = {
      perms = permissions,
      color = (owner_permissions == "rwx") and colors["linkarzu_color02"] or colors["linkarzu_color03"],
    }
  end,
})

-- -- Cached hostname and its background color
-- local hostname = vim.fn.hostname()
-- local last_char = hostname:sub(-1)
-- local hostname_bg_color = ({
--   ["1"] = colors["linkarzu_color02"],
--   ["2"] = colors["linkarzu_color08"],
--   ["3"] = colors["linkarzu_color06"],
-- })[last_char] or colors["linkarzu_color04"]

-- Cached language mappings
local lang_map = {
  en = "EN",
  es = "ES",
}

local function get_venv_name()
  local venv = os.getenv("VIRTUAL_ENV")
  return venv and venv:match("([^/]+)$") or ""
end

local function get_spell_bg_color()
  return vim.wo.spell and colors["linkarzu_color02"] or colors["linkarzu_color08"]
end

local function should_show_permissions()
  return vim.bo.filetype == "sh" and vim.fn.expand("%:p") ~= ""
end

local function should_show_spell_status()
  return vim.bo.filetype == "markdown" and vim.wo.spell
end

local function get_spell_status()
  return (lang_map[vim.bo.spelllang] or vim.bo.spelllang)
end

local function get_file_permissions()
  if vim.bo.filetype ~= "sh" then
    return "", colors["linkarzu_color03"]
  end
  local file_path = vim.fn.expand("%:p")
  local permissions = file_path and vim.fn.getfperm(file_path) or "No File"
  local owner_permissions = permissions:sub(1, 3)
  return permissions, (owner_permissions == "rwx") and colors["linkarzu_color02"] or colors["linkarzu_color03"]
end

-- local function has_additional_components()
--   return should_show_permissions() or should_show_spell_status()
-- end
--
-- local function create_hostname_component(condition)
--   return {
--     function()
--       return vim.fn.hostname()
--     end,
--     color = { fg = hostname_bg_color, bg = colors["linkarzu_color17"], gui = "bold" },
--     separator = { right = "" },
--     padding = 1,
--     cond = condition,
--   }
-- end

-- Claude ideas (config/modules/claude_ideas.lua, loaded only with its switch
-- file): what the Claude runs started from the daily note are doing, shown
-- while one works, waits for me or just finished. Red question, blue working,
-- green done, the same palette slots as the kitty tab dots
local claude_colors = {
  question = "linkarzu_color11",
  error = "linkarzu_color11",
  working = "linkarzu_color03",
  done = "linkarzu_color02",
  pending = "linkarzu_color11",
}

local function claude_ideas_status()
  local claude_ideas = package.loaded["config.modules.claude_ideas"]
  return claude_ideas and claude_ideas.statusline() or nil
end

local function should_show_claude_ideas()
  return claude_ideas_status() ~= nil
end

-- Claude session usage, to see from the phone how much of the 5 hour session
-- is left: the Claude logo in orange, then "34% 2h16m", the used percentage and
-- the time left until it resets, the same numbers as the session row in
-- sketchybar. It reads the response sketchybar's claude_usage plugin saves
-- every minute, so it makes no API calls, and reads the file again only when
-- it changed. White, yellow above 65%, red above 90%, like sketchybar. "--"
-- when the reset already passed (the numbers are from before it, usually an
-- expired token overnight) or there's no file
local claude_usage_file = vim.fn.expand("~/.cache/sketchybar/claude-usage.json")
local claude_usage = { mtime = nil, percent = nil, resets = nil }

local function claude_usage_session()
  local stat = vim.uv.fs_stat(claude_usage_file)
  if not stat then
    claude_usage.mtime, claude_usage.percent, claude_usage.resets = nil, nil, nil
    return nil
  end
  if stat.mtime.sec ~= claude_usage.mtime then
    claude_usage.mtime = stat.mtime.sec
    local file = io.open(claude_usage_file, "r")
    local ok, data = pcall(vim.json.decode, file and file:read("*a") or "")
    if file then
      file:close()
    end
    local session = nil
    if ok and type(data) == "table" then
      for _, limit in ipairs(type(data.limits) == "table" and data.limits or {}) do
        if limit.kind == "session" then
          session = { percent = limit.percent, resets_at = limit.resets_at }
        end
      end
      if not session and type(data.five_hour) == "table" then
        session = { percent = data.five_hour.utilization, resets_at = data.five_hour.resets_at }
      end
    end
    claude_usage.percent, claude_usage.resets = nil, nil
    if session then
      claude_usage.percent = tonumber(session.percent) or 0
      -- "2026-12-22T01:30:00+00:00", always UTC
      local y, mo, d, h, mi, s = tostring(session.resets_at or ""):match("^(%d+)-(%d+)-(%d+)T(%d+):(%d+):(%d+)")
      if y then
        -- os.time reads the table as local time, add the local UTC offset back.
        -- isdst false on both, as os.date("!*t") has it, so DST cancels out
        local utc = os.time({
          year = tonumber(y),
          month = tonumber(mo),
          day = tonumber(d),
          hour = tonumber(h),
          min = tonumber(mi),
          sec = tonumber(s),
          isdst = false,
        })
        local now = os.time()
        claude_usage.resets = utc + os.difftime(now, os.time(os.date("!*t", now)))
      end
    end
  end
  return claude_usage
end

local function claude_usage_text()
  local usage = claude_usage_session()
  if not usage or not usage.percent or (usage.resets and usage.resets <= os.time()) then
    return "--", nil
  end
  local percent = math.floor(usage.percent + 0.5)
  if not usage.resets then
    return percent .. "%", percent
  end
  local minutes = math.ceil((usage.resets - os.time()) / 60)
  local left = string.format("%dh%02dm", math.floor(minutes / 60), minutes % 60)
  return percent .. "% " .. left, percent
end

local function claude_usage_color()
  local _, percent = claude_usage_text()
  if percent and percent > 90 then
    return colors["linkarzu_color11"]
  elseif percent and percent > 65 then
    return colors["linkarzu_color12"]
  end
  return colors["linkarzu_color14"]
end

-- Macro recording: I start macros by mistake with q and never saw LazyVim's
-- faint 'recording @q' (noice's showmode status in lualine_x). While one
-- records, a solid red ' REC @q' block shows next to the mode in lualine_a,
-- and that noice component is dropped so it doesn't show twice. The popup when
-- it starts and stops is in config/autocmds.lua
local function macro_recording()
  local reg = vim.fn.reg_recording()
  return reg ~= "" and ("󰑋 REC @" .. reg) or ""
end

-- Multicursors (Neovim 0.13): Q places one and I hit it by mistake without
-- noticing. While the buffer has any, a pink ' +3 CURSORS' block shows next
-- to the mode, with FOLLOW when q= follow mode is on. The number is the extra
-- cursors, the extmarks in the "nvim.multicursor" namespace, not counting the
-- main cursor. The popup and the instant redraw are in config/autocmds.lua
local multicursor_ns = vim.api.nvim_create_namespace("nvim.multicursor")

local function multicursor_count()
  return #vim.api.nvim_buf_get_extmarks(0, multicursor_ns, 0, -1, {})
end

local function multicursor()
  local count = multicursor_count()
  if count == 0 then
    return ""
  end
  local text = "󰇀 +" .. count .. (count == 1 and " CURSOR" or " CURSORS")
  return vim.bo.follow and (text .. " FOLLOW") or text
end

-- The LazyVim component is an anonymous function, it's found by the line in
-- LazyVim's ui.lua where it's defined, which calls noice's status.mode
local function is_noice_mode_component(component)
  if type(component) ~= "table" or type(component[1]) ~= "function" then
    return false
  end
  local info = debug.getinfo(component[1], "S")
  if not info.source:match("lazyvim/plugins/ui%.lua$") then
    return false
  end
  local file = io.open(info.source:sub(2), "r")
  if not file then
    return false
  end
  local line_number, found = 0, false
  for line in file:lines() do
    line_number = line_number + 1
    if line_number == info.linedefined then
      found = line:find("status.mode", 1, true) ~= nil
      break
    end
  end
  file:close()
  return found
end

-- lualine redraws on a timer, so the block would show up to a second late.
-- On RecordingLeave reg_recording() still has the register, so the refresh
-- waits for the next loop
vim.api.nvim_create_autocmd({ "RecordingEnter", "RecordingLeave" }, {
  group = vim.api.nvim_create_augroup("lualine_macro_recording", { clear = true }),
  callback = function()
    vim.schedule(function()
      if package.loaded["lualine"] then
        require("lualine").refresh({ place = { "statusline" } })
      end
    end)
  end,
})

local function create_separator(condition)
  return {
    cond = condition,
    function()
      return ""
    end,
    color = function()
      return { fg = colors["linkarzu_color14"], bg = colors["linkarzu_color17"] }
    end,
    separator = { left = "", right = "" },
    padding = 0,
  }
end

-- Define opts function and pass cached values
return {
  "nvim-lualine/lualine.nvim",
  event = "VeryLazy",
  -- enabled = true,
  -- enabled = vim.g.neovim_mode ~= "skitty", -- Disable lualine for skitty mode
  -- enabled = vim.g.scrollback_mode ~= "neobean", -- Disable for scrollback_mode
  enabled = vim.g.scrollback_mode ~= "neobean" and vim.g.simpler_scrollback ~= "deeznuts",
  opts = function(_, opts)
    if vim.g.neovim_mode == "skitty" then
      -- For skitty mode, only keep section_x and disable all others
      opts.sections = {
        lualine_a = {
          function()
            return "skitty-notes"
          end, -- Ensures it's displayed properly
        },
        lualine_b = {},
        lualine_c = {},
        lualine_x = {
          {
            "diff",
            symbols = {
              added = icons.git.added,
              modified = icons.git.modified,
              removed = icons.git.removed,
            },
          },
        },
        lualine_y = {},
        lualine_z = {},
      }
    else
      opts.sections.lualine_c = {
        {
          "diagnostics",
          symbols = {
            error = icons.diagnostics.Error,
            warn = icons.diagnostics.Warn,
            info = icons.diagnostics.Info,
            hint = icons.diagnostics.Hint,
          },
        },
      }

      -- Configure lualine_y with progress and location
      opts.sections.lualine_y = {
        { "progress", separator = " ", padding = { left = 1, right = 0 } },
        { "location", padding = { left = 0, right = 1 } },
      }

      -- Disable lualine_z section which shows the time
      opts.sections.lualine_z = {}

      -- MACRO RECORDING, red block next to the mode, then MULTICURSORS, pink
      -- Both get their own  arrow: with a hidden colored component after
      -- the mode, lualine drops the section's  arrow (draw_section strips
      -- it again) and NORMAL ended in a straight edge
      opts.sections.lualine_a = {
        { "mode", separator = { right = "" } },
        {
          macro_recording,
          cond = function()
            return vim.fn.reg_recording() ~= ""
          end,
          color = function()
            return { fg = colors["linkarzu_color10"], bg = colors["linkarzu_color11"], gui = "bold" }
          end,
          separator = { right = "" },
        },
        {
          multicursor,
          cond = function()
            return multicursor_count() > 0
          end,
          color = function()
            return { fg = colors["linkarzu_color10"], bg = colors["linkarzu_color24"], gui = "bold" }
          end,
          separator = { right = "" },
        },
      }
      for i = #opts.sections.lualine_x, 1, -1 do
        if is_noice_mode_component(opts.sections.lualine_x[i]) then
          table.remove(opts.sections.lualine_x, i)
        end
      end

      -- Configure lualine_b with branch and color condition
      opts.sections.lualine_b = {
        {
          function()
            -- Return branch name only
            return cache.branch
          end,
          color = function()
            -- Use the cached branch color directly
            return cache.branch_color
          end,
          separator = { right = "" },
        },
        -- {
        --   "branch",
        --   color = function()
        --     -- Use the cached branch color directly
        --     return cache.branch_color
        --   end,
        --   separator = { right = "" },
        -- },
        {
          get_venv_name,
          color = function()
            return { fg = colors["linkarzu_color10"], bg = colors["linkarzu_color02"], gui = "bold" }
          end,
          separator = { right = "" },
        },
      }

      -- CLAUDE IDEAS, clicking it answers a waiting question or opens the
      -- conversation sidebar
      table.insert(opts.sections.lualine_x, 1, create_separator(should_show_claude_ideas))
      table.insert(opts.sections.lualine_x, 2, {
        function()
          local status = claude_ideas_status()
          return status and status.text or ""
        end,
        cond = should_show_claude_ideas,
        color = function()
          local status = claude_ideas_status()
          return {
            fg = colors[claude_colors[status and status.kind or "working"]],
            bg = colors["linkarzu_color17"],
            gui = "bold",
          }
        end,
        on_click = function()
          package.loaded["config.modules.claude_ideas"].statusline_click()
        end,
        separator = { left = "", right = "" },
        padding = 1,
      })

      -- CLAUDE SESSION USAGE, the logo in orange and the text in its own
      -- color, two components with no separator between them
      table.insert(opts.sections.lualine_x, 3, create_separator())
      table.insert(opts.sections.lualine_x, 4, {
        function()
          return "\u{ec82}"
        end,
        color = function()
          return { fg = "#d97757", bg = colors["linkarzu_color17"] }
        end,
        separator = { left = "", right = "" },
        padding = { left = 1, right = 0 },
      })
      table.insert(opts.sections.lualine_x, 5, {
        function()
          -- % starts a statusline item, "35% " is E539 and lualine stops
          -- drawing the whole statusline, so it goes in as %%
          return (claude_usage_text():gsub("%%", "%%%%"))
        end,
        color = function()
          return { fg = claude_usage_color(), bg = colors["linkarzu_color17"], gui = "bold" }
        end,
        separator = { left = "", right = "" },
        padding = 1,
      })

      -- SPELLING left separator
      table.insert(opts.sections.lualine_x, 6, create_separator(should_show_spell_status))

      -- SPELLING component
      table.insert(opts.sections.lualine_x, 7, {
        get_spell_status, -- Display spell status text
        cond = should_show_spell_status,
        color = function()
          return { fg = get_spell_bg_color(), bg = colors["linkarzu_color17"], gui = "bold" }
        end,
        separator = { left = "", right = "" },
        padding = 1,
      })

      -- PERMISSIONS left separator
      table.insert(opts.sections.lualine_x, 8, create_separator(should_show_permissions))

      -- PERMISSIONS component
      table.insert(opts.sections.lualine_x, 9, {
        get_file_permissions, -- Display permissions text
        cond = should_show_permissions,
        color = function()
          local _, bg_color = get_file_permissions()
          return { fg = bg_color, bg = colors["linkarzu_color17"], gui = "bold" }
        end,
        separator = { left = "", right = "" },
        padding = 1,
      })

      -- HOSTNAME right separator
      table.insert(opts.sections.lualine_x, 10, create_separator()) -- For hostname, no condition needed

      -- -- HOSTNAME components
      -- local hostname_with_others = create_hostname_component(has_additional_components)
      -- local hostname_simple = create_hostname_component(function()
      --   return not has_additional_components()
      -- end)
      -- table.insert(opts.sections.lualine_x, 6, hostname_with_others)
      -- table.insert(opts.sections.lualine_x, 7, hostname_simple)

      -- -- HOSTNAME left separator
      -- table.insert(opts.sections.lualine_x, 8, {
      --   function()
      --     return ""
      --   end,
      --   color = { fg = colors["linkarzu_color14"], bg = colors["linkarzu_color17"] },
      --   separator = { left = "", right = "" },
      --   padding = 0,
      -- })

      -- The default value for this is:
      -- opts.extensions = { "neo-tree", "lazy", "fzf" }
      -- Removing neo-tree from here, makes lualine NOT change when I switch to
      -- neo-tree, and that's what I want, when in neo-tree I want to see the
      -- branch I'm on, otherwise the default behaviour shows you the :pwd
      opts.extensions = { "lazy", "fzf" }
    end
  end,
}
