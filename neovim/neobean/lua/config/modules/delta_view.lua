-- A unified diff drawn by delta in a float over the whole editor, side by
-- side like lazygit (one column under 120 columns, the phone), in a terminal
-- buffer with no process behind it so j/k, Ctrl-d/u and / work. q, Esc or V
-- close it and go back to the window back. Without delta, the plain diff.
-- Claude ideas' questions open it with V (the run's changes), <leader>ag and
-- <leader>aG with a saved run's. opts.keys: more keys (lhs -> function, the
-- view closes before it runs), opts.footer: the footer that names them

local M = {}
local api = vim.api

function M.open(lines, title, back, opts)
  opts = opts or {}
  local width = vim.o.columns - 4
  local height = vim.o.lines - 5
  local args = { "delta", "--dark", "--paging=never", "--syntax-theme", "base16-256", "--width", tostring(width - 1) }
  if width >= 120 then
    vim.list_extend(args, { "--side-by-side", "--wrap-max-lines", "10" })
  end
  local ok, res = pcall(function()
    return vim.system(args, { stdin = table.concat(lines, "\n") .. "\n", text = true }):wait(5000)
  end)
  local drawn = ok and res.code == 0 and res.stdout ~= "" and res.stdout
  local buf = api.nvim_create_buf(false, true)
  vim.bo[buf].bufhidden = "wipe"
  local win = api.nvim_open_win(buf, true, {
    relative = "editor",
    width = width,
    height = height,
    row = 1,
    col = 2,
    style = "minimal",
    border = "rounded",
    title = title,
    title_pos = "left",
    footer = opts.footer or " j/k Ctrl-d/u scroll · q back ",
    zindex = 100,
    footer_pos = "right",
  })
  if drawn then
    -- the terminal takes the window's size, so it opens after the window
    local chan = api.nvim_open_term(buf, {})
    api.nvim_chan_send(chan, (drawn:gsub("\n$", ""):gsub("\n", "\r\n")))
    -- the terminal draws what it got after this returns, with the cursor at
    -- its end: back to the top once it's there
    vim.defer_fn(function()
      if api.nvim_win_is_valid(win) then
        api.nvim_win_set_cursor(win, { 1, 0 })
      end
    end, 50)
  else
    api.nvim_buf_set_lines(buf, 0, -1, false, lines)
    vim.bo[buf].filetype = "diff"
    vim.bo[buf].modifiable = false
  end
  local function close()
    if api.nvim_win_is_valid(win) then
      api.nvim_win_close(win, true)
    end
    if back and api.nvim_win_is_valid(back) then
      api.nvim_set_current_win(back)
    end
  end
  for _, lhs in ipairs({ "q", "<Esc>", "V" }) do
    vim.keymap.set("n", lhs, close, { buffer = buf, nowait = true })
  end
  for lhs, fn in pairs(opts.keys or {}) do
    vim.keymap.set("n", lhs, function()
      close()
      fn()
    end, { buffer = buf, nowait = true })
  end
end

return M
