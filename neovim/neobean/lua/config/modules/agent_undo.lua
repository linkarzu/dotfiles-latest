-- Claude's edits to a note get their own undo steps, and u stops before it
-- takes one back.
--
-- Claude writes into the note through the API while I'm idle, and Neovim only
-- closes an undo step when I start my next command. So every edit of a run
-- (other runs at the same time, the @claude lines moving to the log at the end,
-- sometimes my own last change) was one undo step: a single u in the daily
-- note took all of it back, auto-save wrote that to disk and a run that was
-- still working found its text gone (2026-12-10).
--
-- wrap(buf, label, fn) runs fn (that writes to buf) as one undo step of its
-- own: setting 'undolevels' to its own value breaks the undo sequence
-- (:help undo-break), before and after. Then u in that buffer, when the next
-- step it would undo is one of those, doesn't undo: it jumps to the edit and
-- says whose it is, and u again (within 10 seconds) undoes it. My own changes
-- undo like always, a count (3u) stops at the first Claude edit
local M = {}
local api = vim.api
local ns = api.nvim_create_namespace("agent_undo")

-- steps[buf][seq] = { label = "...", mark = extmark id, row = 0-based row }
local steps = {}
-- the step u warned about, undone if u comes again soon
local armed

local function break_undo(buf)
  api.nvim_buf_call(buf, function()
    vim.bo.undolevels = vim.bo.undolevels
  end)
end

local function undo()
  local buf = api.nvim_get_current_buf()
  for _ = 1, vim.v.count1 do
    local seq = vim.fn.undotree().seq_cur
    local step = steps[buf] and steps[buf][seq]
    local again = armed and armed.buf == buf and armed.seq == seq and vim.uv.now() - armed.at < 10000
    if step and not again then
      armed = { buf = buf, seq = seq, at = vim.uv.now() }
      local pos = api.nvim_buf_get_extmark_by_id(buf, ns, step.mark, {})
      local row = math.min(pos[1] or step.row, api.nvim_buf_line_count(buf) - 1)
      vim.cmd("normal! m'")
      api.nvim_win_set_cursor(0, { row + 1, 0 })
      vim.notify(
        "Next undo takes back " .. step.label .. " (line " .. (row + 1) .. ")\nPress u again to undo it",
        vim.log.levels.WARN,
        { title = "Undo" }
      )
      return
    end
    armed = nil
    vim.cmd("normal! u")
  end
end

local function first_change(old, new)
  local i = 1
  while i <= #old and i <= #new and old[i] == new[i] do
    i = i + 1
  end
  return math.min(i - 1, math.max(#new - 1, 0))
end

-- label says whose edit it is, for the warning: "Claude's edit in “Title”".
-- A function is called after fn, so a rename shows the new title
function M.wrap(buf, label, fn)
  if not (buf and api.nvim_buf_is_valid(buf) and api.nvim_buf_is_loaded(buf)) then
    return fn()
  end
  break_undo(buf)
  local before = vim.fn.undotree(buf).seq_last
  local old = api.nvim_buf_get_lines(buf, 0, -1, false)
  local res = vim.F.pack_len(pcall(fn))
  if api.nvim_buf_is_valid(buf) then
    break_undo(buf)
    local tree = vim.fn.undotree(buf)
    if tree.seq_last > before and tree.seq_cur == tree.seq_last then
      local row = first_change(old, api.nvim_buf_get_lines(buf, 0, -1, false))
      if not steps[buf] then
        steps[buf] = {}
        vim.keymap.set("n", "u", undo, { buffer = buf, desc = "Undo, stops before Claude's edits" })
        api.nvim_create_autocmd("BufWipeout", {
          buffer = buf,
          once = true,
          callback = function()
            steps[buf] = nil
          end,
        })
      end
      steps[buf][tree.seq_cur] = {
        label = type(label) == "function" and label() or label,
        row = row,
        mark = api.nvim_buf_set_extmark(buf, ns, row, 0, {}),
      }
    end
  end
  if not res[1] then
    error(res[2], 0)
  end
  return select(2, vim.F.unpack_len(res))
end

return M
