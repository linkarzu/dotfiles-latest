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

-- for K in claude_ideas.lua: on a link it stays markdown-oxide's preview
M.link_under_cursor = link_under_cursor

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

-- Auto-wrap while typing (formatoptions t) breaks a line at its last blank
-- before textwidth, and that blank can be inside a [[file#heading]]. It
-- happens when markdown-oxide's completion inserts a long link: the line was
-- short when insert started, so the next key you type wraps it mid link.
-- formatexpr (set for markdown in autocmds.lua) runs for that wrap: when Vim's
-- break would land inside a link, it breaks before the [[ or after the ]]
-- instead, or not at all. Any other wrap, and gq, work like before

-- {first, last} byte columns (1-based) of each [[...]] on the line, an
-- unclosed [[ (a link still being typed) runs to the end of the line
local function link_spans(line)
  local spans = {}
  local init = 1
  while true do
    local s = line:find("[[", init, true)
    if not s then
      return spans
    end
    local e = line:find("]]", s + 2, true)
    if not e then
      spans[#spans + 1] = { s, #line }
      return spans
    end
    while line:sub(e + 2, e + 2) == "]" do
      e = e + 1
    end
    spans[#spans + 1] = { s, e + 1 }
    init = e + 2
  end
end

-- The line's leader (indent, "- ", "1. ", "> ") and the one its wrapped line
-- gets: spaces under a list marker, the same "> " in a quote
local function leaders(line)
  local quote = line:match("^%s*>[>%s]*")
  if quote then
    return quote, quote
  end
  local list = line:match("^%s*[-*+]%s+") or line:match("^%s*%d+[.)]%s+")
  if list then
    return list, string.rep(" ", #list)
  end
  local indent = line:match("^%s*")
  return indent, indent
end

local function insert_wrap()
  local lnum = vim.v.lnum
  local line = api.nvim_buf_get_lines(0, lnum - 1, lnum, false)[1] or ""
  local spans = link_spans(line)
  if #spans == 0 then
    return 1
  end
  local tw = vim.bo.textwidth > 0 and vim.bo.textwidth or 79
  local row, cur = unpack(api.nvim_win_get_cursor(0))
  if row ~= lnum then
    return 1
  end
  local lead, lead2 = leaders(line)
  local function in_link(i)
    for _, s in ipairs(spans) do
      if i >= s[1] and i <= s[2] then
        return true
      end
    end
    return false
  end
  -- Vim's pick, then ours: the last blank before the cursor that fits in
  -- textwidth, or the first one when none fits. Ours skips blanks in links
  local vim_pick, vim_first, pick, first
  for i = #lead + 1, cur do
    if line:sub(i, i):match("%s") then
      local fits = vim.fn.strdisplaywidth(line:sub(1, i - 1)) <= tw
      vim_first = vim_first or i
      if fits then
        vim_pick = i
      end
      if not in_link(i) then
        first = first or i
        if fits then
          pick = i
        end
      end
    end
  end
  vim_pick = vim_pick or vim_first
  pick = pick or first
  if not vim_pick or not in_link(vim_pick) then
    return 1
  end
  if not pick then
    -- the link starts the line's text: leave it long, the blank after ]]
    -- is where it wraps once you type on
    return 0
  end
  -- break at the whole run of blanks around pick
  local s, e = pick, pick
  while s > #lead + 1 and line:sub(s - 1, s - 1):match("%s") do
    s = s - 1
  end
  while line:sub(e + 1, e + 1):match("%s") do
    e = e + 1
  end
  local before, after = line:sub(1, s - 1), line:sub(e + 1)
  api.nvim_buf_set_lines(0, lnum - 1, lnum, false, { before, lead2 .. after })
  api.nvim_win_set_cursor(0, { lnum + 1, #lead2 + math.max(cur - e, 0) })
  return 0
end

function M.formatexpr()
  if vim.fn.mode():match("^[iR]") then
    return insert_wrap()
  end
  if _G.LazyVim then
    return LazyVim.format.formatexpr()
  end
  return 1
end

-- <leader>ay: copies [[note#Heading]] to the system clipboard, to paste the
-- link in another note or an @cl; line. It's the heading the cursor is on (or
-- its closed fold), from the text below the nearest one above, any level
function M.copy_heading()
  local name = api.nvim_buf_get_name(0)
  if vim.bo.filetype ~= "markdown" or name == "" then
    vim.notify("Copy a heading's link only from a markdown note", vim.log.levels.WARN)
    return
  end
  local row = api.nvim_win_get_cursor(0)[1]
  local closed = vim.fn.foldclosed(row)
  if closed ~= -1 then
    row = closed
  end
  -- from the top, to skip "# comment" lines inside code blocks
  local title, fence
  for _, line in ipairs(api.nvim_buf_get_lines(0, 0, row, false)) do
    local f = line:match("^%s*(```)") or line:match("^%s*(~~~)")
    if f then
      if not fence then
        fence = f
      elseif fence == f then
        fence = nil
      end
    elseif not fence then
      local text = line:match("^#+%s+(.-)%s*$")
      title = text and text ~= "" and text:gsub("%s+#+$", "") or title
    end
  end
  if not title then
    vim.notify("No heading above the cursor", vim.log.levels.WARN)
    return
  end
  local link = "[[" .. vim.fn.fnamemodify(name, ":t:r") .. "#" .. title .. "]]"
  vim.fn.setreg("+", link)
  -- Claude renames a "New idea" placeholder on its first run
  if title:match("^New idea[%s%d()]*$") then
    vim.notify("Copied " .. link .. "\nClaude renames this heading, the link will break", vim.log.levels.WARN)
    return
  end
  vim.notify("Copied " .. link)
end

return M
