-- Helpers for the harper_ls language server (configured in
-- lua/plugins/nvim-lspconfig.lua):
-- - M.fix_all() applies Harper's first "Replace with" fix to every Harper
--   diagnostic in the buffer, mapped to <leader>aS in lua/config/keymaps.lua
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

function M.fix_all(buf)
  buf = (buf == nil or buf == 0) and api.nvim_get_current_buf() or buf
  if #clients(buf) == 0 then
    vim.notify("Harper isn't attached to this buffer", vim.log.levels.WARN)
    return
  end
  -- All the fixes are asked for first, against the same text, then applied
  -- in one go: one undo puts everything back
  local by_client, taken, changed, skipped = {}, {}, {}, {}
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
    end
  end
  for _, list in pairs(by_client) do
    vim.lsp.util.apply_text_edits(list.edits, buf, list.client.offset_encoding)
  end
  local msg = {}
  if #changed > 0 then
    table.insert(msg, string.format("Harper fixed %d (u undoes all of them)", #changed))
    vim.list_extend(msg, changed)
  end
  if #skipped > 0 then
    table.insert(msg, string.format("No sure fix for %d, left for you:", #skipped))
    vim.list_extend(msg, skipped)
  end
  vim.notify(#msg > 0 and table.concat(msg, "\n") or "Harper: nothing to fix")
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
