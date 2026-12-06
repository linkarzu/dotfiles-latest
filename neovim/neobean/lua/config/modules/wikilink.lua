-- ~/github/dotfiles-latest/neovim/neobean/lua/config/modules/wikilink.lua
--
-- gd in markdown buffers (the key is set on markdown_oxide in
-- lua/plugins/nvim-lspconfig.lua). markdown-oxide (v0.25.12) can't follow two
-- kinds of [[file#heading]] links:
-- - a link broken over 2 or more lines, Vim's own wrapping at textwidth does
--   that while typing or with gq (prettier never breaks a [[link]], but it
--   keeps one that is already broken)
-- - a link to a heading with [ or ] in it, like the livestream headings
--   "## Livestream: [LIVE] ...", its link regex leaves those characters out
-- On those links gd opens the file and jumps to the heading itself. Any other
-- gd goes to markdown-oxide like before

local M = {}
local api = vim.api

-- The [[...]] around the cursor, can span lines. Returns the text inside it
-- and whether it needs the Lua lookup (spans lines or has [ ] inside)
local function link_under_cursor()
  local buf = api.nvim_get_current_buf()
  local row, col = unpack(api.nvim_win_get_cursor(0))
  local first = math.max(row - 4, 1)
  local lines = api.nvim_buf_get_lines(buf, first - 1, row + 3, false)
  local text = table.concat(lines, "\n")
  -- the cursor's byte offset in text (1-based)
  local pos = col + 1
  for i = 1, row - first do
    pos = pos + #lines[i] + 1
  end
  local init = 1
  while true do
    local s = text:find("[[", init, true)
    if not s or s > pos then
      return nil
    end
    local e = text:find("]]", s + 2, true)
    if not e then
      return nil
    end
    -- a heading that ends in ] gives ]]], the link ends at the last one
    while text:sub(e + 2, e + 2) == "]" do
      e = e + 1
    end
    if pos <= e + 1 then
      local inner = text:sub(s + 2, e - 1)
      if inner:find("[[", 1, true) then
        -- another link opens inside, the cursor belongs to that one
        init = s + 2
      else
        return inner, inner:find("\n", 1, true) ~= nil or inner:find("[%[%]]") ~= nil
      end
    else
      init = e + 2
    end
  end
end

-- The file a link points to: next to the note first, then anywhere in the
-- vault (markdown-oxide's root, or the git root)
local function find_file(name)
  local here = api.nvim_buf_get_name(0)
  if name == "" then
    return here
  end
  if not name:match("%.md$") then
    name = name .. ".md"
  end
  local dir = vim.fs.dirname(here)
  local near = vim.fs.joinpath(dir, name)
  if vim.uv.fs_stat(near) then
    return near
  end
  local client = vim.lsp.get_clients({ bufnr = 0, name = "markdown_oxide" })[1]
  local root = client and client.root_dir or vim.fs.root(0, ".git") or dir
  local base = vim.fs.basename(name)
  local found = vim.fs.find(function(f, path)
    return f == base and vim.endswith(vim.fs.joinpath(path, f), "/" .. name)
  end, { path = root, type = "file", limit = 1 })[1]
  return found
end

-- The heading's row (1-based) in path, by exact text, then ignoring case
local function find_heading(path, heading)
  local lines = vim.fn.bufloaded(path) == 1 and api.nvim_buf_get_lines(vim.fn.bufnr(path), 0, -1, false)
    or vim.fn.readfile(path)
  local want = vim.trim(heading)
  local fence
  local loose
  for i, line in ipairs(lines) do
    local f = line:match("^%s*(```+)") or line:match("^%s*(~~~+)")
    if f then
      fence = not fence and f or nil
    elseif not fence then
      local title = line:match("^#+%s+(.-)%s*#*%s*$")
      if title then
        if title == want then
          return i
        end
        if not loose and title:lower() == want:lower() then
          loose = i
        end
      end
    end
  end
  return loose
end

local function lsp_definition()
  if _G.Snacks and Snacks.picker then
    Snacks.picker.lsp_definitions()
  else
    vim.lsp.buf.definition()
  end
end

function M.goto_definition()
  local inner, needs_lua = link_under_cursor()
  if not inner or not needs_lua then
    return lsp_definition()
  end
  -- join a wrapped link back into one line
  inner = vim.trim(inner:gsub("%s*\n%s*", " "))
  local file, heading = inner:match("^([^#]*)#(.*)$")
  file = vim.trim(file or inner)
  -- [[file#heading|shown text]], when the heading has no | itself
  local target = heading and heading:gsub("|[^|]*$", "") or nil
  file = file:gsub("|.*$", "")
  local path = find_file(file)
  if not path then
    vim.notify("No file for [[" .. inner .. "]]", vim.log.levels.WARN)
    return
  end
  local row = 1
  if heading then
    row = find_heading(path, heading) or (target and find_heading(path, target))
    if not row then
      vim.notify("No heading '" .. heading .. "' in " .. vim.fs.basename(path), vim.log.levels.WARN)
      return
    end
  end
  -- so <C-o> comes back to the link
  vim.cmd("normal! m'")
  if vim.fs.normalize(path) ~= vim.fs.normalize(api.nvim_buf_get_name(0)) then
    vim.cmd.edit(vim.fn.fnameescape(path))
  end
  api.nvim_win_set_cursor(0, { row, 0 })
  vim.cmd("normal! zv")
end

return M
