-- Helpers for the harper_ls language server (configured in
-- lua/plugins/nvim-lspconfig.lua):
-- - M.fix_all() applies Harper's first "Replace with" fix to every Harper
--   diagnostic in the buffer, mapped to <leader>aS in lua/config/keymaps.lua.
--   Each word it changed stays highlighted with the old word at the end of
--   the line, and goes in the quickfix list, so you can review them
-- - M.review_revert(), M.review_keep() and M.review_done() handle the word
--   under the cursor: put the original back (and add it to the dictionary),
--   keep the fix, or end the review
-- - M.report() waits for Harper to check an edit and lists what it found on
--   the changed lines, claude_ideas.lua sends that back to Claude after each
--   change to the note so Claude fixes its own mistakes

local M = {}
local api = vim.api

local function clients(buf)
  return vim.lsp.get_clients({ bufnr = buf, name = "harper_ls" })
end

-- Harper's diagnostics in buf, rows first..last (0-based, both optional),
-- each paired with its client, sorted by position
local function diagnostics(buf, first, last)
  local out = {}
  for _, client in ipairs(clients(buf)) do
    local ns = vim.lsp.diagnostic.get_namespace(client.id)
    for _, d in ipairs(vim.diagnostic.get(buf, { namespace = ns })) do
      if (not first or d.lnum >= first) and (not last or d.lnum <= last) then
        table.insert(out, { d = d, client = client })
      end
    end
  end
  table.sort(out, function(a, b)
    return a.d.lnum < b.d.lnum or (a.d.lnum == b.d.lnum and a.d.col < b.d.col)
  end)
  return out
end

-- Harper's code actions that change text ("Replace with: ...") for one
-- diagnostic, as { title, edits } with the TextEdits for this buffer. The
-- dictionary and "Ignore" actions are commands without an edit, so they're
-- never in the list
local function fixes(client, buf, d)
  local lsp = d.user_data and d.user_data.lsp
  if not lsp then
    return {}
  end
  local uri = vim.uri_from_bufnr(buf)
  local res = client:request_sync("textDocument/codeAction", {
    textDocument = { uri = uri },
    range = lsp.range,
    context = { diagnostics = { lsp } },
  }, 2000, buf)
  local out, group, last_fixed = {}, 0, false
  for _, action in ipairs(res and res.result or {}) do
    local edit = action.edit
    local edits = edit and edit.changes and edit.changes[uri]
    if edit and not edits and edit.documentChanges then
      edits = {}
      for _, change in ipairs(edit.documentChanges) do
        if change.textDocument and change.textDocument.uri == uri then
          vim.list_extend(edits, change.edits or {})
        end
      end
    end
    if edits and #edits > 0 then
      -- Lints at the same spot each send their fixes followed by their
      -- commands, a fix after a command starts the next lint's fixes
      if not last_fixed then
        group = group + 1
      end
      table.insert(out, { title = action.title, edits = edits, group = group })
    end
    last_fixed = edits and #edits > 0
  end
  return out
end

-- The fix fix_all applies: the first one, unless other lints at the same
-- spot would put something else there first (Harper offers "a dress" and
-- "address" for "adress"), then there's no sure fix
local function sure_fix(list)
  local first = list[1]
  if not first then
    return nil
  end
  local function key(fix)
    local parts = {}
    for _, e in ipairs(fix.edits) do
      table.insert(parts, vim.inspect(e.range) .. e.newText)
    end
    return table.concat(parts, "\0")
  end
  local seen = { [first.group] = true }
  for _, fix in ipairs(list) do
    if not seen[fix.group] then
      seen[fix.group] = true
      if key(fix) ~= key(first) then
        return nil
      end
    end
  end
  return first
end

local function before(a, b)
  return a.line < b.line or (a.line == b.line and a.character < b.character)
end

local function overlaps(r1, r2)
  return before(r1.start, r2["end"]) and before(r2.start, r1["end"])
end

local function text_of(buf, d)
  local ok, t = pcall(api.nvim_buf_get_text, buf, d.lnum, d.col, d.end_lnum or d.lnum, d.end_col or d.col, {})
  return ok and table.concat(t, "\n") or "?"
end

-- Review of what fix_all changed. Each fix is an extmark over the new text,
-- with the old and new text in review[buf][id]. The mark's start stays left
-- of the inserted text and its end moves right with it, so it covers the new
-- text after the edit, and follows later edits
local review_ns = api.nvim_create_namespace("harper_review")
local review = {}
local qf_title = "Harper fixes to review"

-- Byte column of an LSP position in buf
local function byte_col(buf, pos, encoding)
  local line = api.nvim_buf_get_lines(buf, pos.line, pos.line + 1, false)[1] or ""
  local ok, col = pcall(vim.str_byteindex, line, encoding, pos.character, false)
  return ok and math.min(col, #line) or #line
end

local function mark_text(buf, m)
  local d = m[4]
  local ok, t = pcall(api.nvim_buf_get_text, buf, m[2], m[3], d.end_row, d.end_col, {})
  return ok and table.concat(t, "\n") or nil
end

local function drop(buf, id)
  pcall(api.nvim_buf_del_extmark, buf, review_ns, id)
  if review[buf] then
    review[buf][id] = nil
  end
end

-- The fixes still under review in buf, in order. A fix whose text isn't what
-- fix_all put there anymore (you edited it, or u undid aS) is dropped
local function live_marks(buf)
  local out = {}
  for _, m in ipairs(api.nvim_buf_get_extmarks(buf, review_ns, 0, -1, { details = true })) do
    local fix = review[buf] and review[buf][m[1]]
    if fix and mark_text(buf, m) == fix.new then
      table.insert(out, { m = m, fix = fix })
    else
      drop(buf, m[1])
    end
  end
  return out
end

local function qf_ours()
  return vim.fn.getqflist({ title = 0 }).title == qf_title
end

-- Rebuilds the quickfix list from the fixes still under review, and closes
-- it when there are none left
local function refresh(buf)
  if not api.nvim_buf_is_valid(buf) then
    return
  end
  local items = {}
  for _, item in ipairs(live_marks(buf)) do
    local m = item.m
    table.insert(items, {
      bufnr = buf,
      lnum = m[2] + 1,
      col = m[3] + 1,
      end_lnum = m[4].end_row + 1,
      end_col = m[4].end_col + 1,
      text = item.fix.old .. " → " .. item.fix.new,
    })
  end
  if #items == 0 then
    review[buf] = nil
    if qf_ours() then
      vim.fn.setqflist({}, "r", { title = qf_title, items = {} })
      vim.cmd("cclose")
    end
    return
  end
  vim.fn.setqflist({}, qf_ours() and "r" or " ", { title = qf_title, items = items })
end

local function watch(buf)
  local group = api.nvim_create_augroup("harper_review_" .. buf, { clear = true })
  api.nvim_create_autocmd("TextChanged", {
    group = group,
    buffer = buf,
    callback = function()
      if not review[buf] then
        return true
      end
      refresh(buf)
    end,
  })
end

function M.fix_all(buf)
  buf = (buf == nil or buf == 0) and api.nvim_get_current_buf() or buf
  if #clients(buf) == 0 then
    vim.notify("Harper isn't attached to this buffer", vim.log.levels.WARN)
    return
  end
  -- All the fixes are asked for first, against the same text, then applied
  -- in one go: one undo puts everything back
  local by_client, taken, changed, skipped, marks = {}, {}, {}, {}, {}
  for _, item in ipairs(diagnostics(buf)) do
    local all = fixes(item.client, buf, item.d)
    local fix = sure_fix(all)
    local clash = not fix
    for _, e in ipairs(fix and fix.edits or {}) do
      for _, r in ipairs(taken) do
        clash = clash or overlaps(e.range, r)
      end
    end
    if clash then
      local titles = {}
      for _, f in ipairs(all) do
        if #titles < 3 then
          table.insert(titles, (f.title:gsub("^Replace with: ", "")))
        end
      end
      local why = #titles > 0 and table.concat(titles, " / ") or item.d.message
      table.insert(skipped, string.format("%d: %s ? %s", item.d.lnum + 1, text_of(buf, item.d), why))
    else
      for _, e in ipairs(fix.edits) do
        table.insert(taken, e.range)
      end
      local list = by_client[item.client.id] or { client = item.client, edits = {} }
      vim.list_extend(list.edits, fix.edits)
      by_client[item.client.id] = list
      local new = #fix.edits == 1 and fix.edits[1].newText or fix.title
      table.insert(changed, string.format("%d: %s → %s", item.d.lnum + 1, text_of(buf, item.d), new))
      if #fix.edits == 1 then
        local r, enc = fix.edits[1].range, item.client.offset_encoding
        table.insert(marks, {
          row = r.start.line,
          col = byte_col(buf, r.start, enc),
          end_row = r["end"].line,
          end_col = byte_col(buf, r["end"], enc),
          new = fix.edits[1].newText,
        })
      end
    end
  end
  -- Marks go on the old text before the edits, so they end up on the new text
  vim.api.nvim_set_hl(0, "HarperFixed", { default = true, link = "DiffText" })
  vim.api.nvim_set_hl(0, "HarperFixedOld", { default = true, link = "Comment" })
  review[buf] = review[buf] or {}
  for _, mk in ipairs(marks) do
    local old = table.concat(api.nvim_buf_get_text(buf, mk.row, mk.col, mk.end_row, mk.end_col, {}), "\n")
    local id = api.nvim_buf_set_extmark(buf, review_ns, mk.row, mk.col, {
      end_row = mk.end_row,
      end_col = mk.end_col,
      right_gravity = false,
      end_right_gravity = true,
      hl_group = "HarperFixed",
      virt_text = { { "  " .. old .. " → " .. mk.new, "HarperFixedOld" } },
      virt_text_pos = "eol",
    })
    review[buf][id] = { old = old, new = mk.new }
  end
  for _, list in pairs(by_client) do
    vim.lsp.util.apply_text_edits(list.edits, buf, list.client.offset_encoding)
  end
  if #marks > 0 then
    refresh(buf)
    watch(buf)
    -- Open the list, but leave the cursor in the file
    vim.cmd("botright copen")
    vim.cmd("wincmd p")
  end
  local msg = {}
  if #changed > 0 then
    table.insert(msg, string.format("Harper fixed %d (u undoes all of them)", #changed))
    -- The quickfix list has them, unless a fix had more than one edit
    if #marks < #changed then
      vim.list_extend(msg, changed)
    end
    table.insert(msg, "Review them in the quickfix list: ]q next, <leader>ax put back,")
    table.insert(msg, "<leader>aX put back + dictionary,")
    table.insert(msg, "<leader>ak keep, <leader>aK end the review")
  end
  if #skipped > 0 then
    table.insert(msg, string.format("No sure fix for %d, left for you:", #skipped))
    vim.list_extend(msg, skipped)
  end
  vim.notify(#msg > 0 and table.concat(msg, "\n") or "Harper: nothing to fix")
end

-- The fix under the cursor, or nil with a message
local function fix_at_cursor(buf)
  if not review[buf] then
    vim.notify("No Harper fixes to review in this buffer", vim.log.levels.WARN)
    return nil
  end
  local row, col = unpack(api.nvim_win_get_cursor(0))
  row = row - 1
  for _, item in ipairs(live_marks(buf)) do
    local m = item.m
    local after_start = row > m[2] or (row == m[2] and col >= m[3])
    local before_end = row < m[4].end_row or (row == m[4].end_row and col < m[4].end_col)
    if after_start and before_end then
      return item
    end
  end
  vim.notify("No Harper fix under the cursor, ]q goes to the next one", vim.log.levels.WARN)
  return nil
end

-- Puts the original text back for the fix under the cursor. add_word also
-- adds it to the spellfile, the dictionary Harper reads (userDictPath), and
-- writes the buffer so Harper reads it again, like <leader>msg
function M.review_revert(add_word)
  local buf = api.nvim_get_current_buf()
  local item = fix_at_cursor(buf)
  if not item then
    return
  end
  local m, old = item.m, item.fix.old
  if add_word and (old == "" or old:find("%s")) then
    vim.notify("“" .. old .. "” isn't a single word, put back without adding it", vim.log.levels.WARN)
    add_word = false
  end
  drop(buf, m[1])
  api.nvim_buf_set_text(buf, m[2], m[3], m[4].end_row, m[4].end_col, vim.split(old, "\n", { plain = true }))
  api.nvim_win_set_cursor(0, { m[2] + 1, m[3] })
  if add_word then
    vim.cmd("silent spellgood " .. vim.fn.fnameescape(old))
    if api.nvim_buf_get_name(buf) ~= "" then
      vim.cmd("silent write")
    end
  end
  refresh(buf)
end

-- The fix under the cursor is right, stop highlighting it
function M.review_keep()
  local buf = api.nvim_get_current_buf()
  local item = fix_at_cursor(buf)
  if item then
    drop(buf, item.m[1])
    refresh(buf)
  end
end

-- Ends the review: every fix left is kept
function M.review_done()
  local buf = api.nvim_get_current_buf()
  api.nvim_buf_clear_namespace(buf, review_ns, 0, -1)
  review[buf] = {}
  refresh(buf)
end

-- Waits for Harper to check buf after a change, then calls cb(lines) with
-- what it found on rows first..last (0-based, followed with extmarks so
-- typing above them doesn't shift them). cb(nil) when Harper isn't attached.
-- Neovim sends the change to Harper after a short debounce and Harper answers
-- right away, so this waits until no diagnostics changed for a moment, 3s at most
local track_ns = api.nvim_create_namespace("harper_report")

function M.report(buf, first, last, cb)
  if #clients(buf) == 0 or last < first then
    return cb(nil)
  end
  local m1 = api.nvim_buf_set_extmark(buf, track_ns, first, 0, {})
  local m2 = api.nvim_buf_set_extmark(buf, track_ns, last, 0, {})
  local done, settle, au = false, vim.uv.new_timer(), nil
  local deadline = vim.uv.new_timer()
  local function finish()
    if done then
      return
    end
    done = true
    settle:stop()
    settle:close()
    deadline:stop()
    deadline:close()
    pcall(api.nvim_del_autocmd, au)
    if not api.nvim_buf_is_valid(buf) then
      return cb(nil)
    end
    local r1 = api.nvim_buf_get_extmark_by_id(buf, track_ns, m1, {})[1]
    local r2 = api.nvim_buf_get_extmark_by_id(buf, track_ns, m2, {})[1]
    pcall(api.nvim_buf_del_extmark, buf, track_ns, m1)
    pcall(api.nvim_buf_del_extmark, buf, track_ns, m2)
    local lines = {}
    for _, item in ipairs(diagnostics(buf, r1 or first, r2 or last)) do
      local d = item.d
      local line = string.format("- line %d, “%s”: %s", d.lnum + 1, text_of(buf, d), d.message)
      if d.code then
        line = line .. " [" .. d.code .. "]"
      end
      local titles = {}
      for _, fix in ipairs(fixes(item.client, buf, d)) do
        if #titles < 3 then
          table.insert(titles, fix.title)
        end
      end
      if #titles > 0 then
        line = line .. " (" .. table.concat(titles, "; ") .. ")"
      end
      table.insert(lines, line)
    end
    cb(lines)
  end
  local function wait(ms)
    settle:stop()
    settle:start(ms, 0, vim.schedule_wrap(finish))
  end
  au = api.nvim_create_autocmd("DiagnosticChanged", {
    buffer = buf,
    callback = function()
      if not done then
        wait(400)
      end
    end,
  })
  wait(700)
  deadline:start(3000, 0, vim.schedule_wrap(finish))
end

return M
