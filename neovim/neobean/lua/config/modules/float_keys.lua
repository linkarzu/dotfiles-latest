-- Floats whose footer lists their keys (" j/k move · Ctrl-s pick · q later ").
-- A border footer is one line: on a narrow screen (a smaller resolution while
-- streaming) the keys past the box's width were cut off. open() works like
-- nvim_open_win, and when the keys don't fit, the ones that do stay in the
-- bottom border and the rest go on rows of their own under the box's text, in
-- a second window that is the box's bottom, so they cover none of the text

local M = {}
local api = vim.api

local ns = api.nvim_create_namespace("float_keys")

-- footer as [text, hl] chunks for nvim_open_win, the keys in marks (text →
-- hl group) in their own color, the rest FloatFooter
local function chunks(footer, marks)
  if not marks then
    return footer
  end
  local out, from = {}, 1
  while true do
    local at, stop, hl
    for text, group in pairs(marks) do
      local a = footer:find(text, from, true)
      if a and (not at or a < at) then
        at, stop, hl = a, a + #text - 1, group
      end
    end
    if not at then
      break
    end
    if at > from then
      table.insert(out, { footer:sub(from, at - 1), "FloatFooter" })
    end
    table.insert(out, { footer:sub(at, stop), hl })
    from = stop + 1
  end
  if from <= #footer then
    table.insert(out, { footer:sub(from), "FloatFooter" })
  end
  return out
end

-- the keys of footer split into the rows above the border and the border's
-- own footer, both right aligned in width cells; rows is empty when it fits
local function split(footer, width)
  local keys = vim.split(vim.trim(footer), " · ", { plain = true })
  local room = width - 2
  local function w(s)
    return vim.fn.strdisplaywidth(s)
  end
  -- the border keeps the last keys, so they read top to bottom in order
  local first = #keys
  local border = " " .. keys[#keys] .. " "
  while first > 1 and w(border) + w(keys[first - 1]) + 3 <= room do
    first = first - 1
    border = " " .. keys[first] .. " ·" .. border
  end
  local rows, line = {}, nil
  for i = 1, first - 1 do
    local key = keys[i] .. (i < first - 1 and " ·" or "")
    if line and w(line) + w(key) + 2 > room then
      table.insert(rows, line)
      line = nil
    end
    line = line and (line .. " " .. key) or key
  end
  table.insert(rows, line)
  for i, row in ipairs(rows) do
    rows[i] = string.rep(" ", math.max(0, width - w(row) - 1)) .. row .. " "
  end
  return rows, border
end

-- nvim_open_win(buf, enter, config) for a float with border = "rounded" and
-- a footer. config.footer_marks: keys to color ({ ["V changes"] = hl }).
-- Returns the box's window; the keys' window closes with it
function M.open(buf, enter, config)
  local marks = config.footer_marks
  config.footer_marks = nil
  -- the color for a key that should stand out, like V changes in a Claude
  -- ideas question when the run has a diff to show. Set here, not once: a
  -- colorscheme change clears it
  api.nvim_set_hl(0, "FloatKeysMark", { link = "DiagnosticOk", default = true })
  if not config.footer or vim.fn.strdisplaywidth(config.footer) <= config.width - 2 then
    config.footer = config.footer and chunks(config.footer, marks)
    return api.nvim_open_win(buf, enter, config)
  end
  local rows, border = split(config.footer, config.width)
  if #rows == 0 then
    config.footer = chunks(border, marks)
    return api.nvim_open_win(buf, enter, config)
  end
  local keys = vim.tbl_extend("force", {}, config, {
    height = #rows,
    border = { "", "", "", "│", "╯", "─", "╰", "│" },
    footer = chunks(border, marks),
    focusable = false,
    title = nil,
    title_pos = nil,
  })
  config.footer, config.footer_pos = nil, nil
  config.border = { "╭", "─", "╮", "│", "", "", "", "│" }
  -- the box and its keys still fit the screen: its text gives up the rows
  local row = config.row or 0
  config.height = math.max(1, math.min(config.height, vim.o.lines - vim.o.cmdheight - row - #rows - 3))
  keys.row = row + 1 + config.height

  local win = api.nvim_open_win(buf, enter, config)
  local kbuf = api.nvim_create_buf(false, true)
  vim.bo[kbuf].bufhidden = "wipe"
  api.nvim_buf_set_lines(kbuf, 0, -1, false, rows)
  vim.bo[kbuf].modifiable = false
  for i = 1, #rows do
    api.nvim_buf_set_extmark(kbuf, ns, i - 1, 0, { end_col = #rows[i], hl_group = "FloatFooter" })
    for text, hl in pairs(marks or {}) do
      local a = rows[i]:find(text, 1, true)
      if a then
        api.nvim_buf_set_extmark(kbuf, ns, i - 1, a - 1, { end_col = a - 1 + #text, hl_group = hl, priority = 5000 })
      end
    end
  end
  local kwin = api.nvim_open_win(kbuf, false, keys)
  -- its rows show the text's background, like the box above them
  vim.wo[kwin].winhighlight = vim.wo[win].winhighlight
  api.nvim_create_autocmd("WinClosed", {
    pattern = tostring(win),
    once = true,
    callback = function()
      vim.schedule(function()
        if api.nvim_win_is_valid(kwin) then
          api.nvim_win_close(kwin, true)
        end
      end)
    end,
  })
  return win
end

return M
