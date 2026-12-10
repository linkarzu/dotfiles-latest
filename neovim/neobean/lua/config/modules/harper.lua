-- Helpers for the harper_ls language server (configured in
-- lua/plugins/nvim-lspconfig.lua):
-- - M.fix_all() applies Harper's first "Replace with" fix to every Harper
--   diagnostic in the buffer, mapped to <leader>aS in lua/config/keymaps.lua.
--   First it opens a box with every fix and its sentence (the old text struck
--   through in red, the new one in green); you mark the ones to skip, or to
--   skip and add to the dictionary, and Ctrl-s applies the rest
-- - M.report() waits for Harper to check an edit and lists what it found on
--   the changed lines, claude_ideas.lua sends that back to Claude after each
--   change to the note so Claude fixes its own mistakes
-- - Both ask Harper for the fixes without blocking Neovim (fixes_all), and
--   restart a Harper that stopped answering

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

-- Harper's code actions that change text ("Replace with: ...") in one
-- codeAction answer, as { title, edits } with the TextEdits for this buffer
-- (uri). The dictionary and "Ignore" actions are commands without an edit,
-- so they're never in the list
local function parse_fixes(result, uri)
  local out, group, last_fixed = {}, 0, false
  for _, action in ipairs(result or {}) do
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

-- A Harper that stops answering gets restarted, once a minute at most per
-- client name. Force-stopped: a hung one never answers the shutdown request
-- either, and the default exit_timeout (false) would wait for it forever
local restarted_at = {}
local function restart(client)
  local now = vim.uv.now()
  if restarted_at[client.name] and now - restarted_at[client.name] < 60000 then
    return
  end
  restarted_at[client.name] = now
  if client._restart then
    vim.notify("Harper stopped answering, restarted it", vim.log.levels.WARN)
    pcall(client._restart, client, true)
  else
    vim.notify("Harper stopped answering, restart it with :lsp restart harper_ls", vim.log.levels.WARN)
  end
end

-- Asks Harper for the fixes of every item ({ d, client } from diagnostics)
-- at once and calls cb(lists) when all answered or after timeout ms, lists[i]
-- being item i's fixes ({} for one with no answer). It never blocks:
-- request_sync, one warning after the other, held my keys for each one:
-- Harper answers one code action at a time, ~750 ms each in a 1,400-line
-- daily note (it checks the whole note again), and 2 s each (the timeout)
-- once it hung. On 2026-12-10 a Claude edit with 34 warnings froze Neovim
-- ~26 s, one with 24 after Harper hung ~45 s, while a question box was open.
-- The ones with no answer by then are cancelled, except one per client that
-- answered none: if that one still has no answer after HUNG_MS, Harper hung
-- (not just slow) and gets restarted
local HUNG_MS = 20000

local function fixes_all(buf, items, timeout, cb)
  local uri = vim.uri_from_bufnr(buf)
  local lists, sent, answered = {}, {}, {}
  local left, finished = 0, false
  local timer = vim.uv.new_timer()
  local function finish()
    if finished then
      return
    end
    finished = true
    timer:stop()
    timer:close()
    local probes = {}
    for i, s in pairs(sent) do
      if not lists[i] then
        if answered[s.client.id] or probes[s.client.id] then
          pcall(s.client.cancel_request, s.client, s.id)
        else
          probes[s.client.id] = s
        end
      end
    end
    for id, s in pairs(probes) do
      vim.defer_fn(function()
        if not answered[id] and not s.client:is_stopped() then
          pcall(s.client.cancel_request, s.client, s.id)
          restart(s.client)
        end
      end, HUNG_MS)
    end
    for i = 1, #items do
      lists[i] = lists[i] or {}
    end
    cb(lists)
  end
  for i, item in ipairs(items) do
    local lsp = item.d.user_data and item.d.user_data.lsp
    local ok, id = false, nil
    if lsp then
      ok, id = item.client:request("textDocument/codeAction", {
        textDocument = { uri = uri },
        range = lsp.range,
        context = { diagnostics = { lsp } },
      }, function(err, result)
        answered[item.client.id] = true
        if finished then
          return
        end
        lists[i] = err and {} or parse_fixes(result, uri)
        left = left - 1
        if left == 0 then
          finish()
        end
      end, buf)
    end
    if ok then
      sent[i] = { client = item.client, id = id }
      left = left + 1
    else
      lists[i] = {}
    end
  end
  if left == 0 then
    return finish()
  end
  timer:start(timeout, 0, vim.schedule_wrap(finish))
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

-- Byte column of an LSP position in buf
local function byte_col(buf, pos, encoding)
  local line = api.nvim_buf_get_lines(buf, pos.line, pos.line + 1, false)[1] or ""
  local ok, col = pcall(vim.str_byteindex, line, encoding, pos.character, false)
  return ok and math.min(col, #line) or #line
end

-- ─── review box ─────────────────────────────────────────────────────────────

local box_ns = api.nvim_create_namespace("harper_fix_box")

local function set_highlights()
  local function fg(name)
    return api.nvim_get_hl(0, { name = name, link = false }).fg
  end
  api.nvim_set_hl(0, "HarperFixOld", { default = true, fg = fg("DiagnosticError"), strikethrough = true })
  api.nvim_set_hl(0, "HarperFixNew", { default = true, fg = fg("DiagnosticOk"), bold = true })
  api.nvim_set_hl(0, "HarperFixFix", { default = true, fg = fg("DiagnosticOk") })
  api.nvim_set_hl(0, "HarperFixSkip", { default = true, fg = fg("DiagnosticError") })
  api.nvim_set_hl(0, "HarperFixDict", { default = true, fg = fg("DiagnosticWarn") })
end

-- A markdown line that starts a new block: heading, list item, quote, fence
local function block_start(line)
  return line:match("^%s*#")
    or line:match("^%s*[-*+] ")
    or line:match("^%s*%d+[.)] ")
    or line:match("^%s*>")
    or line:match("^%s*```")
end

-- The sentence around rows row..end_row of buf, joined on one line, as
-- { text, s, e } where text[s, e) (0-based) is what the fix replaces.
-- Wrapped lines of the same paragraph or list item are joined first
local function sentence(buf, row, col, end_row, end_col)
  local count = api.nvim_buf_line_count(buf)
  local function line(r)
    return api.nvim_buf_get_lines(buf, r, r + 1, false)[1] or ""
  end
  local first, last = row, end_row
  while first > 0 and row - first < 4 and not block_start(line(first)) and vim.trim(line(first - 1)) ~= "" do
    first = first - 1
  end
  while
    last < count - 1
    and last - end_row < 4
    and vim.trim(line(last + 1)) ~= ""
    and not block_start(line(last + 1))
  do
    last = last + 1
  end
  local text, s, e = "", 0, 0
  for r = first, last do
    local l = line(r)
    local lead = #(l:match("^%s*"))
    local piece = vim.trim(l)
    local base = #text + (text == "" and 0 or 1)
    text = text == "" and piece or (text .. " " .. piece)
    if r == row then
      s = base + math.max(0, col - lead)
    end
    if r == end_row then
      e = base + math.max(0, end_col - lead)
    end
  end
  -- cut it down to the sentence: from the last . ! ? before the fix to the
  -- first one after it, at most 140 bytes on each side
  local from = 0
  for i = s, 1, -1 do
    if text:sub(i, i):match("[.!?]") and text:sub(i + 1, i + 1) == " " then
      from = i + 1
      break
    end
  end
  local to = #text
  local after = text:find("[.!?] ", e + 1)
  if after then
    to = after
  end
  local pre, post = "", ""
  if s - from > 140 then
    from = text:find(" ", s - 140) or from
    pre = "… "
  end
  if to - e > 140 then
    to = text:find(" ", e + 140) or to
    post = " …"
  end
  local before_fix = vim.trim(text:sub(from + 1, s))
  local spaced = text:sub(s, s) == " " and before_fix ~= "" and " " or ""
  return {
    before = pre .. before_fix .. spaced,
    old = text:sub(s + 1, e),
    after = text:sub(e + 1, to) .. post,
  }
end

-- Wraps text to width, each line starting with indent. spans are
-- { s, e, hl } over text (0-based, e exclusive); returns the lines and the
-- highlights as { line, col, end_col, hl } (line 1-based in the result)
local function wrap_spans(text, width, indent, spans)
  local lines, hls = {}, {}
  local cur, map = indent, {}
  local function flush()
    table.insert(lines, cur)
    for _, w in ipairs(map) do
      for _, sp in ipairs(spans) do
        local a, b = math.max(w.s, sp[1]), math.min(w.e, sp[2])
        if a < b then
          table.insert(hls, { #lines, w.col + (a - w.s), w.col + (b - w.s), sp[3] })
        end
      end
    end
    cur, map = indent, {}
  end
  local pos = 1
  while pos <= #text do
    local s, e = text:find("%S+", pos)
    if not s then
      break
    end
    local word = text:sub(s, e)
    if #cur + #word + 1 > width and #map > 0 then
      flush()
    end
    if #map > 0 then
      cur = cur .. " "
    end
    table.insert(map, { s = s - 1, e = e, col = #cur })
    cur = cur .. word
    pos = e + 1
  end
  flush()
  return lines, hls
end

local status_label = { fix = "fix  ", skip = "skip ", dict = "skip + dictionary" }
local status_hl = { fix = "HarperFixFix", skip = "HarperFixSkip", dict = "HarperFixDict" }

-- Opens the box over the editor with every fix in items; each item has
-- old, new, row, ctx (from sentence) and status "fix". done(items) on Ctrl-s,
-- done(nil) on q
local function review_box(items, notes, done)
  set_highlights()
  local width = math.min(96, vim.o.columns - 8)
  local sel, rows = 1, {}
  local buf = api.nvim_create_buf(false, true)
  vim.bo[buf].bufhidden = "wipe"

  local function draw()
    local lines, hls = {}, {}
    for i, it in ipairs(items) do
      local head = string.format(" %s %d. %s ", i == sel and "›" or " ", i, status_label[it.status])
      local label =
        string.format("%s → %s", it.old == "" and "(nothing)" or it.old, it.new == "" and "(nothing)" or it.new)
      table.insert(lines, head .. label .. "   line " .. (it.row + 1))
      rows[i] = { first = #lines }
      local n = #lines
      local col = #head - #status_label[it.status] - 1
      table.insert(hls, { n, col, col + #vim.trim(status_label[it.status]), status_hl[it.status] })
      table.insert(hls, { n, #head + #lines[n] - #head - #("   line " .. (it.row + 1)), #lines[n], "Comment" })
      -- the sentence, the old text struck through in red right before the new
      -- one in green
      local c = it.ctx
      local text = c.before .. c.old
      local spans = { { #c.before, #text, "HarperFixOld" } }
      if c.old ~= "" and it.new ~= "" then
        text = text .. " "
      end
      local ns = #text
      text = text .. it.new
      table.insert(spans, { ns, #text, "HarperFixNew" })
      text = text .. c.after
      local wl, wh = wrap_spans(text, width - 2, "      ", spans)
      for _, h in ipairs(wh) do
        h[1] = h[1] + #lines
        table.insert(hls, h)
      end
      vim.list_extend(lines, wl)
      table.insert(lines, "")
      rows[i].last = #lines - 1
    end
    for _, note in ipairs(notes) do
      table.insert(lines, " " .. note)
      table.insert(hls, { #lines, 0, #lines[#lines], "Comment" })
    end
    vim.bo[buf].modifiable = true
    api.nvim_buf_set_lines(buf, 0, -1, false, lines)
    vim.bo[buf].modifiable = false
    api.nvim_buf_clear_namespace(buf, box_ns, 0, -1)
    for _, h in ipairs(hls) do
      api.nvim_buf_set_extmark(buf, box_ns, h[1] - 1, h[2], { end_col = h[3], hl_group = h[4] })
    end
    return #lines
  end

  local height = draw()
  local footer = " j/k move · Space skip · a skip + dictionary · Ctrl-s apply · q cancel "
  local title = string.format(" Harper fixes (%d) ", #items)
  local h = math.max(1, math.min(height, vim.o.lines - 6))
  local win = require("config.modules.float_keys").open(buf, true, {
    relative = "editor",
    width = width,
    height = h,
    row = math.max(1, math.floor((vim.o.lines - h) / 2) - 1),
    col = math.floor((vim.o.columns - width) / 2),
    style = "minimal",
    border = "rounded",
    title = title,
    title_pos = "left",
    footer = footer,
    footer_pos = "right",
  })
  vim.wo[win].wrap = false
  vim.wo[win].cursorline = false

  local function move(to)
    sel = math.max(1, math.min(#items, to))
    draw()
    -- the last line of the item first, then its first, so all of it shows
    api.nvim_win_set_cursor(win, { rows[sel].last, 0 })
    api.nvim_win_set_cursor(win, { rows[sel].first, 0 })
  end
  local finished = false
  local function finish(result)
    if finished then
      return
    end
    finished = true
    if api.nvim_win_is_valid(win) then
      api.nvim_win_close(win, true)
    end
    done(result)
  end
  local function toggle(status)
    local it = items[sel]
    it.status = it.status == status and "fix" or status
    move(sel + 1)
  end
  local function map(lhs, fn)
    vim.keymap.set("n", lhs, fn, { buffer = buf, nowait = true })
  end
  map("j", function()
    move(sel + 1)
  end)
  map("k", function()
    move(sel - 1)
  end)
  map("<Down>", function()
    move(sel + 1)
  end)
  map("<Up>", function()
    move(sel - 1)
  end)
  map("gg", function()
    move(1)
  end)
  map("G", function()
    move(#items)
  end)
  map(" ", function()
    toggle("skip")
  end)
  map("a", function()
    toggle("dict")
  end)
  map("<C-s>", function()
    finish(items)
  end)
  map("<CR>", function() end)
  for _, lhs in ipairs({ "q", "<Esc>" }) do
    map(lhs, function()
      finish(nil)
    end)
  end
  api.nvim_create_autocmd("WinClosed", {
    pattern = tostring(win),
    once = true,
    callback = function()
      vim.schedule(function()
        finish(nil)
      end)
    end,
  })
  move(1)
end

function M.fix_all(buf)
  buf = (buf == nil or buf == 0) and api.nvim_get_current_buf() or buf
  if #clients(buf) == 0 then
    vim.notify("Harper isn't attached to this buffer", vim.log.levels.WARN)
    return
  end
  -- All the fixes are asked for first, against the same text, then shown in
  -- the box. Nothing changes until Ctrl-s there, then the ones left on "fix"
  -- are applied in one go: one undo puts everything back
  local diags = diagnostics(buf)
  local asked_tick = api.nvim_buf_get_changedtick(buf)
  -- Harper takes ~750 ms a fix in a long note, one after the other
  if #diags > 4 then
    vim.notify(string.format("Harper: asking for the fixes of %d warnings…", #diags))
  end
  fixes_all(buf, diags, math.min(180000, 3000 + #diags * 1500), function(lists)
    if not api.nvim_buf_is_valid(buf) then
      return
    end
    -- the fixes' ranges are for the text Harper had when I asked
    if api.nvim_buf_get_changedtick(buf) ~= asked_tick then
      vim.notify("The file changed while Harper looked for fixes, run <leader>aS again", vim.log.levels.WARN)
      return
    end
    local taken, items, skipped = {}, {}, {}
    for i, item in ipairs(diags) do
      local all = lists[i]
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
        -- what the box shows: the span from the first edit to the last one
        local enc = item.client.offset_encoding
        local r1, r2 = fix.edits[1].range.start, fix.edits[#fix.edits].range["end"]
        local row, col = r1.line, byte_col(buf, r1, enc)
        local end_row, end_col = r2.line, byte_col(buf, r2, enc)
        local old = table.concat(api.nvim_buf_get_text(buf, row, col, end_row, end_col, {}), "\n")
        local new = #fix.edits == 1 and fix.edits[1].newText or (fix.title:gsub("^Replace with: ", ""))
        table.insert(items, {
          client = item.client,
          edits = fix.edits,
          row = row,
          old = old,
          new = new,
          ctx = sentence(buf, row, col, end_row, end_col),
          status = "fix",
        })
      end
    end
    local notes = {}
    if #skipped > 0 then
      table.insert(notes, string.format("No sure fix for %d, left for you:", #skipped))
      vim.list_extend(notes, skipped)
    end
    if #items == 0 then
      vim.notify(#notes > 0 and table.concat(notes, "\n") or "Harper: nothing to fix")
      return
    end
    local tick = api.nvim_buf_get_changedtick(buf)
    review_box(items, notes, function(result)
      if not result then
        vim.notify("Harper: nothing changed")
        return
      end
      if not api.nvim_buf_is_valid(buf) or api.nvim_buf_get_changedtick(buf) ~= tick then
        vim.notify("The file changed while the box was open, run <leader>aS again", vim.log.levels.WARN)
        return
      end
      local by_client, fixed, words, not_words, n_skip = {}, 0, {}, {}, 0
      for _, it in ipairs(result) do
        if it.status == "fix" then
          local list = by_client[it.client.id] or { client = it.client, edits = {} }
          vim.list_extend(list.edits, it.edits)
          by_client[it.client.id] = list
          fixed = fixed + 1
        else
          n_skip = n_skip + 1
          if it.status == "dict" then
            if it.old == "" or it.old:find("%s") then
              table.insert(not_words, it.old)
            else
              table.insert(words, it.old)
            end
          end
        end
      end
      for _, list in pairs(by_client) do
        vim.lsp.util.apply_text_edits(list.edits, buf, list.client.offset_encoding)
      end
      -- the spellfile is the dictionary Harper reads (userDictPath), the write
      -- makes Harper read it again, like <leader>msg
      for _, w in ipairs(words) do
        vim.cmd("silent spellgood " .. vim.fn.fnameescape(w))
      end
      if #words > 0 and api.nvim_buf_get_name(buf) ~= "" then
        api.nvim_buf_call(buf, function()
          vim.cmd("silent write")
        end)
      end
      local msg = {
        string.format("Harper fixed %d, skipped %d%s", fixed, n_skip, fixed > 0 and " (u undoes the fixes)" or ""),
      }
      if #words > 0 then
        table.insert(msg, "Added to the dictionary: " .. table.concat(words, ", "))
      end
      if #not_words > 0 then
        table.insert(msg, "Not single words, left out of the dictionary: " .. table.concat(not_words, ", "))
      end
      vim.list_extend(msg, notes)
      vim.notify(table.concat(msg, "\n"))
    end)
  end)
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
    -- the warnings' text is read now, the fixes come back later
    local items, lines = diagnostics(buf, r1 or first, r2 or last), {}
    for i, item in ipairs(items) do
      local d = item.d
      lines[i] = string.format("- line %d, “%s”: %s", d.lnum + 1, text_of(buf, d), d.message)
      if d.code then
        lines[i] = lines[i] .. " [" .. d.code .. "]"
      end
    end
    -- fixes for the first 4 only, 2 s at most: Harper answers one at a
    -- time, Claude waits for this answer (I don't)
    fixes_all(buf, vim.list_slice(items, 1, 4), 2000, function(lists)
      for i, list in ipairs(lists) do
        local titles = {}
        for _, fix in ipairs(list) do
          if #titles < 3 then
            table.insert(titles, fix.title)
          end
        end
        if #titles > 0 then
          lines[i] = lines[i] .. " (" .. table.concat(titles, "; ") .. ")"
        end
      end
      cb(lines)
    end)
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
