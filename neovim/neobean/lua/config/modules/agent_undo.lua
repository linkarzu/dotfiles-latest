-- Selective undo: in a note Claude writes into, u takes back only my own
-- changes, and Claude's edits stay.
--
-- Claude writes into the note through the API while I'm idle, and Neovim only
-- closes an undo step when I start my next command. So every edit of a run
-- was one undo step with my last change: a single u took all of it back,
-- auto-save wrote that to disk and a run that was still working found its text
-- gone (2026-12-10). Then u stopped before Claude's steps, but a second u still
-- undid them, and my own older changes (a deleted H2) were stuck behind them:
-- Neovim's undo is one history per buffer in order of time, it doesn't know who
-- made a change and 0.13 has no API for it (2026-12-16).
--
-- wrap(buf, fn) runs fn (that writes to buf) as one undo step of its own and
-- marks it as Claude's: setting 'undolevels' to its own value breaks the undo
-- sequence (:help undo-break), before and after.
--
-- Once a buffer has Claude steps, u walks back from the current step, skips
-- Claude's steps, and takes back my latest change that isn't taken back yet:
-- it reads the text before and after that step from a copy of the undo
-- history (texts_at) and applies the reverse diff to the text as it is now, as a
-- new change. <C-r> does the same with my latest undo. If my change and a
-- Claude edit touched the same lines, it says so and changes nothing. Nothing
-- leaves the undo history: :Undotree, g- and :undo N still reach every state.
--
-- The marks are saved next to the undofile (agent_undo.json in stdpath state,
-- by file and step, with the step's time to check it's still the same step),
-- so u keeps skipping Claude's edits after a restart.
--
-- Other programs write the note on disk (voice-inbox, scripts logging into
-- it) and autoread reloads it, a step of its own that had no mark: u took it
-- for mine and deleted the voice-inbox line (2026-12-20). Neovim flags reload
-- steps inside (UH_RELOAD) but undotree() doesn't show it (neovim#43379), so
-- FileChangedShellPost, which comes right after the reload saved its step,
-- marks seq_cur as "disk" and u skips it like Claude's (Justin Keyes' tip).
-- Only in buffers that already have Claude marks, other files keep plain u.
local M = {}
local api = vim.api
local uv = vim.uv

-- marks[buf][seq] = { kind = "claude" | "disk" | "undo" | "redo", of = seq, time = step time }
-- "disk" is a reload of what another program wrote, "undo" took back step
-- `of`, "redo" took back the undo step `of`
local marks = {}
-- my steps that changed no text, skipped by u (nothing to take back)
local empty = {}
local state_file = vim.fn.stdpath("state") .. "/agent_undo.json"
local KEEP_DAYS = 30

local function break_undo(buf)
  api.nvim_buf_call(buf, function()
    vim.bo.undolevels = vim.bo.undolevels
  end)
end

-- seq -> { parent = seq, time = time } for every step in the undo tree. An
-- entry's alt list holds the other branches from the same parent
local function tree_index(buf)
  local idx = {}
  local function walk(entries, parent)
    local prev = parent
    for _, e in ipairs(entries) do
      idx[e.seq] = { parent = prev, time = e.time }
      if e.alt then
        walk(e.alt, prev)
      end
      prev = e.seq
    end
  end
  walk(vim.fn.undotree(buf).entries, 0)
  return idx
end

local function read_state()
  local f = io.open(state_file, "r")
  if not f then
    return {}
  end
  local ok, data = pcall(vim.json.decode, f:read("*a"))
  f:close()
  return ok and type(data) == "table" and data or {}
end

local function write_state(data)
  vim.fn.mkdir(vim.fn.fnamemodify(state_file, ":h"), "p")
  local tmp = state_file .. ".tmp"
  local f = io.open(tmp, "w")
  if not f then
    return
  end
  f:write(vim.json.encode(data))
  f:close()
  os.rename(tmp, state_file)
end

-- re-read before writing, another Neovim may have saved its own files
local function save(buf)
  local name = api.nvim_buf_get_name(buf)
  if name == "" then
    return
  end
  local out = {}
  for seq, m in pairs(marks[buf] or {}) do
    out[tostring(seq)] = m
  end
  local data = read_state()
  data[name] = next(out) and out or nil
  write_state(data)
end

local function message(text, level)
  if level then
    vim.notify(text, level, { title = "Undo" })
  else
    api.nvim_echo({ { text } }, false, {})
  end
end

-- the reverse of a step (after -> before) applied to cur. The step's hunks are
-- moved by what changed since (after -> cur); a hunk on lines that changed
-- since is a conflict. Returns the edits bottom-up, or nil
local function reverse_edits(after, before, cur)
  local function s(lines)
    return table.concat(lines, "\n") .. "\n"
  end
  local hunks = vim.diff(s(after), s(before), { result_type = "indices" })
  local moved = vim.diff(s(after), s(cur), { result_type = "indices" })
  local edits = {}
  for _, h in ipairs(hunks) do
    -- count 0 means "after line x"
    local x, cnt, y, ycnt = h[1], h[2], h[3], h[4]
    local pos = cnt > 0 and x or x + 1
    local off = 0
    for _, m in ipairs(moved) do
      local sa, ca, cb = m[1], m[2], m[4]
      local overlap
      if cnt > 0 and ca > 0 then
        overlap = sa <= x + cnt - 1 and x <= sa + ca - 1
      elseif cnt > 0 then
        overlap = sa >= x and sa < x + cnt - 1
      elseif ca > 0 then
        overlap = x >= sa and x < sa + ca - 1
      else
        overlap = sa == x
      end
      if overlap then
        return nil
      end
      if (ca > 0 and sa + ca - 1 < pos) or (ca == 0 and sa < pos) then
        off = off + cb - ca
      end
    end
    local start = pos - 1 + off
    for i = 0, cnt - 1 do
      if cur[start + 1 + i] ~= after[x + i] then
        return nil
      end
    end
    table.insert(edits, 1, { start, start + cnt, vim.list_slice(before, y, y + ycnt - 1) })
  end
  return edits
end

-- my latest change still in the text (want "undo"), or my latest undo still in
-- it (want "redo"), from the current step back. Also how many steps by Claude
-- and by other programs came after it ({ claude = n, disk = n })
local function find(buf, idx, want)
  local m, gone = marks[buf] or {}, empty[buf] or {}
  local reverted, canceled, skipped = {}, {}, { claude = 0, disk = 0 }
  local seq = vim.fn.undotree(buf).seq_cur
  while seq and seq > 0 do
    local k = m[seq]
    if k and (k.kind == "claude" or k.kind == "disk") then
      skipped[k.kind] = skipped[k.kind] + 1
    elseif k and k.kind == "redo" then
      canceled[k.of] = true
    elseif k and k.kind == "undo" then
      if not canceled[seq] then
        if want == "redo" then
          return seq, skipped
        end
        reverted[k.of] = true
      end
    elseif not reverted[seq] and not gone[seq] then
      if want == "undo" then
        return seq, skipped
      end
      return nil
    end
    seq = idx[seq] and idx[seq].parent
  end
end

-- takes back step `target` as a new change, marked kind. Returns true when it
-- did, false to stop the count
-- the text of buf after each step in seqs, read from a copy of its undo
-- history (:wundo, then :rundo in a scratch buffer with no filetype and no
-- folds). Jumping with :undo N in the note itself recomputed the folds on every
-- step, the treesitter foldexpr parsed the half-undone buffer and the markdown
-- parser crashed Neovim (SIGSEGV in its scanner, 2026-12-16). The note doesn't
-- move: no folds, parsers, LSP or extmarks see these jumps
local function texts_at(buf, cur_seq, seqs)
  local tmp = vim.fn.tempname()
  local scratch
  local ei = vim.o.eventignore
  vim.o.eventignore = "all"
  local ok, res = pcall(function()
    api.nvim_buf_call(buf, function()
      vim.cmd("silent wundo! " .. vim.fn.fnameescape(tmp))
    end)
    scratch = api.nvim_create_buf(false, true)
    vim.bo[scratch].undofile = false
    vim.bo[scratch].undolevels = -1
    api.nvim_buf_set_lines(scratch, 0, -1, false, api.nvim_buf_get_lines(buf, 0, -1, false))
    vim.bo[scratch].undolevels = vim.bo[buf].undolevels
    local out = {}
    api.nvim_buf_call(scratch, function()
      vim.wo.foldmethod = "manual"
      vim.cmd("silent rundo " .. vim.fn.fnameescape(tmp))
      if vim.fn.undotree().seq_cur ~= cur_seq then
        error("couldn't read the undo history", 0)
      end
      for i, seq in ipairs(seqs) do
        vim.cmd("silent undo " .. seq)
        out[i] = api.nvim_buf_get_lines(scratch, 0, -1, false)
      end
    end)
    return out
  end)
  vim.o.eventignore = ei
  if scratch and api.nvim_buf_is_valid(scratch) then
    api.nvim_buf_delete(scratch, { force = true })
  end
  os.remove(tmp)
  if not ok then
    error(res, 0)
  end
  return res
end

local function take_back(buf, idx, target, kind)
  local cur_seq = vim.fn.undotree(buf).seq_cur
  local cur = api.nvim_buf_get_lines(buf, 0, -1, false)
  local ok, texts = pcall(texts_at, buf, cur_seq, { target, idx[target].parent })
  if not ok then
    message("Undo failed: " .. tostring(texts), vim.log.levels.ERROR)
    return false
  end
  local after, before = texts[1], texts[2]
  local edits = reverse_edits(after, before, cur)
  if not edits then
    message(
      "Can't take back that change: Claude or another program edited the same lines after it.\nUse :Undotree or g- if you need the old text",
      vim.log.levels.WARN
    )
    return false
  end
  if #edits == 0 then
    empty[buf] = empty[buf] or {}
    empty[buf][target] = true
    return true
  end
  break_undo(buf)
  for _, e in ipairs(edits) do
    api.nvim_buf_set_lines(buf, e[1], e[2], false, e[3])
  end
  break_undo(buf)
  local tree = vim.fn.undotree(buf)
  marks[buf][tree.seq_cur] = { kind = kind, of = target, time = tree_index(buf)[tree.seq_cur].time }
  save(buf)
  local row = math.min(edits[#edits][1] + 1, api.nvim_buf_line_count(buf))
  api.nvim_win_set_cursor(0, { row, 0 })
  return row
end

local function selective(want)
  local buf = api.nvim_get_current_buf()
  if not (marks[buf] and next(marks[buf])) then
    return vim.cmd("normal! " .. vim.v.count1 .. (want == "undo" and "u" or "\18"))
  end
  local left = vim.v.count1
  while left > 0 do
    local idx = tree_index(buf)
    local target, skipped = find(buf, idx, want)
    if not target then
      message(want == "undo" and "Already at your oldest change" or "Nothing of yours to redo")
      return
    end
    local row = take_back(buf, idx, target, want)
    if not row then
      return
    end
    -- a step that changed no text doesn't count, the same press goes on
    if row ~= true then
      left = left - 1
      local parts = {}
      for _, p in ipairs({ { skipped.claude, "Claude edit" }, { skipped.disk, "change from disk" } }) do
        if p[1] > 0 then
          table.insert(parts, p[1] .. " " .. p[2] .. (p[1] > 1 and "s" or ""))
        end
      end
      local kept = #parts > 0 and (" (kept " .. table.concat(parts, " and ") .. " after it)") or ""
      message((want == "undo" and "Undid" or "Redid") .. " your change at line " .. row .. kept)
    end
  end
end

local function attach(buf)
  if vim.b[buf].agent_undo then
    return
  end
  vim.b[buf].agent_undo = true
  vim.keymap.set("n", "u", function()
    selective("undo")
  end, { buffer = buf, desc = "Undo my own changes, skip Claude's edits" })
  vim.keymap.set("n", "<C-r>", function()
    selective("redo")
  end, { buffer = buf, desc = "Redo my own undo, skip Claude's edits" })
  api.nvim_create_autocmd("BufWipeout", {
    buffer = buf,
    once = true,
    callback = function()
      marks[buf], empty[buf] = nil, nil
    end,
  })
end

-- the saved marks of buf's file that still match its undo history
local function load(buf, data)
  local name = api.nvim_buf_get_name(buf)
  local saved = name ~= "" and (data or read_state())[name]
  marks[buf], empty[buf] = nil, nil
  if type(saved) ~= "table" then
    return
  end
  local idx = tree_index(buf)
  local m = {}
  for k, v in pairs(saved) do
    local seq = tonumber(k)
    if seq and type(v) == "table" and idx[seq] and idx[seq].time == v.time then
      m[seq] = v
    end
  end
  if next(m) then
    marks[buf] = m
    attach(buf)
  end
end

function M.wrap(buf, fn)
  if buf == 0 then
    buf = api.nvim_get_current_buf()
  end
  if not (buf and api.nvim_buf_is_valid(buf) and api.nvim_buf_is_loaded(buf)) then
    return fn()
  end
  break_undo(buf)
  local before = vim.fn.undotree(buf).seq_last
  local res = vim.F.pack_len(pcall(fn))
  if api.nvim_buf_is_valid(buf) then
    break_undo(buf)
    local tree = vim.fn.undotree(buf)
    if tree.seq_last > before and tree.seq_cur == tree.seq_last then
      marks[buf] = marks[buf] or {}
      marks[buf][tree.seq_cur] = { kind = "claude", time = tree_index(buf)[tree.seq_cur].time }
      attach(buf)
      save(buf)
    end
  end
  if not res[1] then
    error(res[2], 0)
  end
  return select(2, vim.F.unpack_len(res))
end

-- loads the saved marks when a file is read (and for files already open), and
-- drops files that are gone or weren't touched in KEEP_DAYS
function M.setup()
  local data = read_state()
  local now, changed = os.time(), false
  for name, steps in pairs(data) do
    local newest = 0
    for _, v in pairs(type(steps) == "table" and steps or {}) do
      newest = math.max(newest, type(v) == "table" and tonumber(v.time) or 0)
    end
    if not uv.fs_stat(name) or now - newest > KEEP_DAYS * 86400 then
      data[name], changed = nil, true
    end
  end
  if changed then
    write_state(data)
  end
  for _, buf in ipairs(api.nvim_list_bufs()) do
    if api.nvim_buf_is_loaded(buf) then
      load(buf, data)
    end
  end
  local group = api.nvim_create_augroup("agent_undo", { clear = true })
  api.nvim_create_autocmd("BufReadPost", {
    group = group,
    callback = function(ev)
      load(ev.buf)
    end,
  })
  -- a reload (autoread, :checktime) saved the old text as a new step, then
  -- this fires: seq_cur is that step. It doesn't fire when nothing was
  -- reloaded (a FileChangedShell that keeps the buffer), and the step must be
  -- the newest one without a mark, so none of my own steps gets marked
  api.nvim_create_autocmd("FileChangedShellPost", {
    group = group,
    callback = function(ev)
      local buf = ev.buf
      if not (marks[buf] and next(marks[buf]) and api.nvim_buf_is_loaded(buf)) then
        return
      end
      local tree = vim.fn.undotree(buf)
      local step = tree_index(buf)[tree.seq_cur]
      if tree.seq_cur == 0 or tree.seq_cur ~= tree.seq_last or marks[buf][tree.seq_cur] or not step then
        return
      end
      marks[buf][tree.seq_cur] = { kind = "disk", time = step.time }
      save(buf)
    end,
  })
end

return M
