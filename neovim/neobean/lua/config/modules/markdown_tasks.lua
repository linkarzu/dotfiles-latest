-- Filename: ~/github/dotfiles-latest/neovim/neobean/lua/config/modules/markdown_tasks.lua
-- ~/github/dotfiles-latest/neovim/neobean/lua/config/modules/markdown_tasks.lua

local M = {}

local function restore_view(win)
  if win and vim.api.nvim_win_is_valid(win) then
    vim.api.nvim_win_call(win, function()
      vim.cmd("loadview")
    end)
  end
end

local function save_buffer(buf)
  vim.api.nvim_buf_call(buf, function()
    vim.cmd("silent update")
  end)
end

-- Task text without the checkbox and the `done:`/`untoggled` labels
local function task_text(chunk)
  local text = {}
  for i, line in ipairs(chunk) do
    line = line:gsub("[`%[]done:[^`%]]*[`%]]%s?", ""):gsub("[`%[]untoggled[`%]]%s?", "")
    if i == 1 then
      line = line:gsub("^%s*%- %[[x ]%]%s*", "")
    end
    table.insert(text, line)
  end
  return vim.trim(table.concat(text, "\n"))
end

-- Append each completed or undone task to a local JSONL log in Neovim's state
-- directory so other local tools can read it. Never blocks the toggle.
local function log_task(buf, state, text, time)
  pcall(function()
    local dir = vim.fn.stdpath("state")
    vim.fn.mkdir(dir, "p")
    local file = io.open(dir .. "/markdown-tasks.jsonl", "a")
    if not file then
      return
    end
    file:write(vim.json.encode({
      time = time or os.date("!%Y-%m-%dT%H:%M:%SZ"),
      state = state,
      note = vim.fn.fnamemodify(vim.api.nvim_buf_get_name(buf), ":t"),
      text = text,
    }) .. "\n")
    file:close()
  end)
end

local function get_task_context(opts)
  opts = opts or {}

  if opts.file then
    local path = vim.fn.fnamemodify(vim.fn.expand(opts.file), ":p")
    local buf = vim.fn.bufadd(path)
    vim.fn.bufload(buf)

    if not vim.api.nvim_buf_is_loaded(buf) then
      vim.notify("Could not load task file: " .. path, vim.log.levels.ERROR)
      return nil
    end

    return {
      buf = buf,
      start_line = math.max((opts.line or 1) - 1, 0),
      win = nil,
    }
  end

  local win = vim.api.nvim_get_current_win()
  local cursor_pos = vim.api.nvim_win_get_cursor(win)

  vim.api.nvim_win_call(win, function()
    vim.cmd("mkview")
  end)

  return {
    buf = vim.api.nvim_get_current_buf(),
    start_line = cursor_pos[1] - 1,
    win = win,
  }
end

-- If there is no `untoggled` or `done` label on an item, mark it as done
-- and move it to the "## completed tasks" markdown heading in the same file, if
-- the heading does not exist, it will be created, if it exists, items will be
-- appended to it at the top lamw25wmal
--
-- If an item is moved to that heading, it will be added the `done` label
--
-- opts.timestamp ("%y%m%d-%H%M") and opts.log_time (UTC ISO) replace the
-- current time, voice-inbox passes them so a task ticked on the phone gets the
-- time of the tick, not the time the Mac applied it
function M.toggle_done(opts)
  local context = get_task_context(opts)
  if not context then
    return false
  end

  -- Customizable variables
  -- NOTE: Customize the completion label
  local label_done = "done:"
  -- NOTE: Customize the timestamp format
  local timestamp = opts and opts.timestamp or os.date("%y%m%d-%H%M")
  -- local timestamp = os.date("%y%m%d")
  -- NOTE: Customize the heading and its level
  local tasks_heading = "## Completed Tasks"
  local api = vim.api
  -- Retrieve buffer & lines
  local buf = context.buf
  local start_line = context.start_line
  local lines = api.nvim_buf_get_lines(buf, 0, -1, false)
  local total_lines = #lines
  -- If cursor is beyond last line, do nothing
  if start_line >= total_lines then
    restore_view(context.win)
    return false
  end
  ------------------------------------------------------------------------------
  -- (A) Move upwards to find the bullet line (if user is somewhere in the chunk)
  ------------------------------------------------------------------------------
  while start_line > 0 do
    local line_text = lines[start_line + 1]
    -- Stop if we find a blank line or a bullet line
    if line_text == "" or line_text:match("^%s*%-") then
      break
    end
    start_line = start_line - 1
  end
  -- Now we might be on a blank line or a bullet line
  if lines[start_line + 1] == "" and start_line < (total_lines - 1) then
    start_line = start_line + 1
  end
  ------------------------------------------------------------------------------
  -- (B) Validate that it's actually a task bullet, i.e. '- [ ]' or '- [x]'
  ------------------------------------------------------------------------------
  local bullet_line = lines[start_line + 1]
  if not bullet_line:match("^%s*%- %[[x ]%]") then
    -- Not a task bullet => show a message and return
    print("Not a task bullet: no action taken.")
    restore_view(context.win)
    return false
  end
  ------------------------------------------------------------------------------
  -- 1. Identify the chunk boundaries
  ------------------------------------------------------------------------------
  local chunk_start = start_line
  local chunk_end = start_line
  while chunk_end + 1 < total_lines do
    local next_line = lines[chunk_end + 2]
    if next_line == "" or next_line:match("^%s*%-") then
      break
    end
    chunk_end = chunk_end + 1
  end
  -- Collect the chunk lines
  local chunk = {}
  for i = chunk_start, chunk_end do
    table.insert(chunk, lines[i + 1])
  end
  local text = task_text(chunk)
  ------------------------------------------------------------------------------
  -- 2. Check if chunk has [done: ...] or [untoggled], then transform them
  ------------------------------------------------------------------------------
  local has_done_index = nil
  local has_untoggled_index = nil
  for i, line in ipairs(chunk) do
    -- Replace `[done: ...]` -> `` `done: ...` ``
    chunk[i] = line:gsub("%[done:([^%]]+)%]", "`" .. label_done .. "%1`")
    -- Replace `[untoggled]` -> `` `untoggled` ``
    chunk[i] = chunk[i]:gsub("%[untoggled%]", "`untoggled`")
    if chunk[i]:match("`" .. label_done .. ".-`") then
      has_done_index = i
      break
    end
  end
  if not has_done_index then
    for i, line in ipairs(chunk) do
      if line:match("`untoggled`") then
        has_untoggled_index = i
        break
      end
    end
  end
  ------------------------------------------------------------------------------
  -- 3. Helpers to toggle bullet
  ------------------------------------------------------------------------------
  -- Convert '- [ ]' to '- [x]'
  local function bulletToX(line)
    return line:gsub("^(%s*%- )%[%s*%]", "%1[x]")
  end
  -- Convert '- [x]' to '- [ ]'
  local function bulletToBlank(line)
    return line:gsub("^(%s*%- )%[x%]", "%1[ ]")
  end
  ------------------------------------------------------------------------------
  -- 4. Insert or remove label *after* the bracket
  ------------------------------------------------------------------------------
  local function insertLabelAfterBracket(line, label)
    local prefix = line:match("^(%s*%- %[[x ]%])")
    if not prefix then
      return line
    end
    local rest = line:sub(#prefix + 1)
    return prefix .. " " .. label .. rest
  end
  local function removeLabel(line)
    -- If there's a label (like `` `done: ...` `` or `` `untoggled` ``) right after
    -- '- [x]' or '- [ ]', remove it
    return line:gsub("^(%s*%- %[[x ]%])%s+`.-`", "%1")
  end
  ------------------------------------------------------------------------------
  -- 5. Update the buffer with new chunk lines (in place)
  ------------------------------------------------------------------------------
  local function updateBufferWithChunk(new_chunk)
    for idx = chunk_start, chunk_end do
      lines[idx + 1] = new_chunk[idx - chunk_start + 1]
    end
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  end
  ------------------------------------------------------------------------------
  -- 6. Main toggle logic
  ------------------------------------------------------------------------------
  if has_done_index then
    chunk[has_done_index] = removeLabel(chunk[has_done_index]):gsub("`" .. label_done .. ".-`", "`untoggled`")
    chunk[1] = bulletToBlank(chunk[1])
    chunk[1] = removeLabel(chunk[1])
    chunk[1] = insertLabelAfterBracket(chunk[1], "`untoggled`")
    updateBufferWithChunk(chunk)
    vim.notify("Untoggled", vim.log.levels.INFO)
  elseif has_untoggled_index then
    chunk[has_untoggled_index] =
      removeLabel(chunk[has_untoggled_index]):gsub("`untoggled`", "`" .. label_done .. " " .. timestamp .. "`")
    chunk[1] = bulletToX(chunk[1])
    chunk[1] = removeLabel(chunk[1])
    chunk[1] = insertLabelAfterBracket(chunk[1], "`" .. label_done .. " " .. timestamp .. "`")
    updateBufferWithChunk(chunk)
    vim.notify("Completed", vim.log.levels.INFO)
  else
    -- Save original window view before modifications
    local win = context.win
    local view = win and api.nvim_win_is_valid(win) and api.nvim_win_call(win, function()
      return vim.fn.winsaveview()
    end) or nil
    chunk[1] = bulletToX(chunk[1])
    chunk[1] = insertLabelAfterBracket(chunk[1], "`" .. label_done .. " " .. timestamp .. "`")
    -- Remove chunk from the original lines
    for i = chunk_end, chunk_start, -1 do
      table.remove(lines, i + 1)
    end
    -- Append chunk under 'tasks_heading'
    local heading_index = nil
    for i, line in ipairs(lines) do
      if line:match("^" .. tasks_heading) then
        heading_index = i
        break
      end
    end
    if heading_index then
      for _, cLine in ipairs(chunk) do
        table.insert(lines, heading_index + 1, cLine)
        heading_index = heading_index + 1
      end
      -- Remove any blank line right after newly inserted chunk
      local after_last_item = heading_index + 1
      if lines[after_last_item] == "" then
        table.remove(lines, after_last_item)
      end
    else
      table.insert(lines, tasks_heading)
      for _, cLine in ipairs(chunk) do
        table.insert(lines, cLine)
      end
      local after_last_item = #lines + 1
      if lines[after_last_item] == "" then
        table.remove(lines, after_last_item)
      end
    end
    -- Update buffer content
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
    vim.notify("Completed", vim.log.levels.INFO)
    -- Restore window view to preserve scroll position
    if win and view then
      api.nvim_win_call(win, function()
        vim.fn.winrestview(view)
      end)
    end
  end
  log_task(buf, has_done_index and "undone" or "done", text, opts and opts.log_time)
  -- Write changes and restore view to preserve folds
  -- "Update" saves only if the buffer has been modified since the last save
  save_buffer(buf)
  restore_view(context.win)
  return true
end

-- Put lines at the top of the "## Daily Note" heading of daily_buf, right
-- below the heading's blank line, so the newest task goes first with no blank
-- lines between tasks. Adds the heading at the end if the note has none.
-- Returns the 0-based row of the first inserted line
local function insert_daily_lines(daily_buf, chunk)
  local daily_heading = "## Daily Note"
  local daily_lines = vim.api.nvim_buf_get_lines(daily_buf, 0, -1, false)
  local insert_at = nil
  for i, line in ipairs(daily_lines) do
    if line:match("^" .. vim.pesc(daily_heading) .. "%s*$") then
      insert_at = i
      if daily_lines[i + 1] == "" then
        insert_at = i + 1
      end
      break
    end
  end
  local new_lines = vim.deepcopy(chunk)
  local first_row
  if not insert_at then
    -- No heading, add it at the end of the note
    local prefix = { daily_heading, "" }
    if #daily_lines > 0 and daily_lines[#daily_lines] ~= "" then
      table.insert(prefix, 1, "")
    end
    new_lines = vim.list_extend(prefix, new_lines)
    insert_at = #daily_lines
    if insert_at == 1 and daily_lines[1] == "" then
      insert_at = 0
    end
    first_row = insert_at + #prefix
  else
    -- Keep a blank line before anything below that is not another list item
    local below = daily_lines[insert_at + 1]
    if below and below ~= "" and not below:match("^%s*%-") then
      table.insert(new_lines, "")
    end
    first_row = insert_at
  end
  vim.api.nvim_buf_set_lines(daily_buf, insert_at, insert_at, false, new_lines)
  return first_row
end

-- Move the task at opts.file/opts.line (or the cursor) to the top of the
-- "## Daily Note" heading in today's daily note, creating the note if needed.
-- The newest moved task goes first, right below the heading's blank line, with
-- no blank lines between tasks. The task is moved as a top level item
function M.move_to_daily(opts)
  local context = get_task_context(opts)
  if not context then
    return false
  end
  local daily_note = require("config.modules.daily_note")
  local daily_path = daily_note.today_path(daily_note.dir_for_cwd())
  local buf = context.buf
  local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
  local start_line = context.start_line
  if start_line >= #lines then
    restore_view(context.win)
    return false
  end
  -- Move up to the bullet line if the cursor is on a continuation line
  while start_line > 0 do
    local line_text = lines[start_line + 1]
    if line_text == "" or line_text:match("^%s*%-") then
      break
    end
    start_line = start_line - 1
  end
  if lines[start_line + 1] == "" and start_line < (#lines - 1) then
    start_line = start_line + 1
  end
  if not lines[start_line + 1]:match("^%s*%- %[[xX ]%]") then
    print("Not a task bullet: no action taken.")
    restore_view(context.win)
    return false
  end
  local chunk_start, chunk_end = start_line, start_line
  while chunk_end + 1 < #lines do
    local next_line = lines[chunk_end + 2]
    if next_line == "" or next_line:match("^%s*%-") then
      break
    end
    chunk_end = chunk_end + 1
  end
  -- Dedent so a nested task lands as a top level item
  local indent = #lines[chunk_start + 1]:match("^(%s*)")
  local chunk = {}
  for i = chunk_start, chunk_end do
    local line = lines[i + 1]
    local own_indent = #line:match("^(%s*)")
    table.insert(chunk, line:sub(math.min(indent, own_indent) + 1))
  end

  if not daily_note.ensure(daily_path) then
    vim.notify("Could not create daily note: " .. daily_path, vim.log.levels.ERROR)
    restore_view(context.win)
    return false
  end
  local daily_buf = vim.fn.bufadd(daily_path)
  vim.fn.bufload(daily_buf)

  -- Remove the task from where it was
  vim.api.nvim_buf_set_lines(buf, chunk_start, chunk_end + 1, false, {})

  -- Insert it below the heading, skipping the blank line after the heading
  insert_daily_lines(daily_buf, chunk)

  save_buffer(buf)
  if daily_buf ~= buf then
    save_buffer(daily_buf)
  end
  restore_view(context.win)
  vim.notify("Moved to " .. vim.fn.fnamemodify(daily_path, ":t:r"), vim.log.levels.INFO)
  return true
end

-- Open today's daily note (work or personal by cwd, created if needed), add an
-- empty "- [ ] " task on top of the "## Daily Note" tasks and start typing it.
-- The newest task goes first, no blank lines between tasks. <M-t> stays the
-- way to turn a line into a task in place
function M.new_daily_task()
  local daily_note = require("config.modules.daily_note")
  local daily_path = daily_note.today_path(daily_note.dir_for_cwd())
  if not daily_note.ensure(daily_path) then
    vim.notify("Could not create daily note: " .. daily_path, vim.log.levels.ERROR)
    return false
  end
  vim.cmd("stopinsert")
  vim.cmd("edit " .. vim.fn.fnameescape(daily_path))
  local row = insert_daily_lines(vim.api.nvim_get_current_buf(), { "- [ ] " })
  vim.api.nvim_win_set_cursor(0, { row + 1, 0 })
  -- Open the fold the task landed in so it is visible while typing
  pcall(vim.cmd, "normal! zv")
  vim.cmd("startinsert!")
  return true
end

return M
