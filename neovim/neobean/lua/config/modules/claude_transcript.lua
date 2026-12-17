-- Filename: ~/github/dotfiles-latest/neovim/neobean/lua/config/modules/claude_transcript.lua
-- ~/github/dotfiles-latest/neovim/neobean/lua/config/modules/claude_transcript.lua
--
-- Reads a Claude Code transcript (~/.claude/projects/<dir>/<session>.jsonl)
-- into the conversation the Claude ideas sidebar shows (claude_ideas.lua):
-- my prompts, Claude's messages, one item per tool call with its result, and
-- the questions it asked me with my answers
--
-- Claude Code appends to the transcript as the conversation goes, so update()
-- only reads what was added since the last call. Most records are bookkeeping
-- (api requests, snapshots, titles) that start with {"type":", only the
-- message records are decoded: a 60 MB transcript takes ~0.2 s the first time

local M = {}

-- The transcript of a session, whichever project folder it was started in
function M.path(session)
  local found = vim.fn.glob(vim.fn.expand("~/.claude/projects") .. "/*/" .. session .. ".jsonl", false, true)
  return found[1]
end

function M.new(path)
  return { path = path, offset = 0, partial = "", items = {}, tools = {} }
end

local function result_text(content)
  if type(content) == "string" then
    return content
  end
  local parts = {}
  for _, block in ipairs(type(content) == "table" and content or {}) do
    if block.type == "text" then
      table.insert(parts, block.text)
    elseif block.type == "image" then
      table.insert(parts, "[image]")
    end
  end
  return table.concat(parts, "\n")
end

local function short_path(path)
  return path and vim.fn.fnamemodify(path, ":~") or ""
end

-- One line that says what a tool call does
function M.label(name, input)
  input = input or {}
  if name == "Bash" then
    return "$ " .. ((input.command or ""):match("^[^\n]*") or "")
  elseif name == "Grep" then
    return "Grep " .. (input.pattern or "") .. (input.path and (" in " .. short_path(input.path)) or "")
  elseif name == "Glob" then
    return "Glob " .. (input.pattern or "")
  elseif name == "WebFetch" then
    return "WebFetch " .. (input.url or "")
  elseif name == "WebSearch" then
    return "WebSearch " .. (input.query or "")
  elseif name == "Agent" or name == "Task" then
    return "Agent " .. (input.description or "")
  elseif name == "Skill" then
    return "Skill " .. (input.skill or "")
  elseif name == "TodoWrite" then
    return "updated the todo list"
  elseif name == "mcp__ideas__read_note" then
    return input.whole_note and "read the whole note" or "read the note"
  elseif name == "mcp__ideas__edit_note_section" then
    return "edited the note"
  elseif name == "mcp__ideas__append_to_note_section" then
    return "added to the note"
  elseif name == "mcp__ideas__rename_section_heading" then
    return "renamed the heading to " .. (input.title or "")
  elseif input.file_path or input.notebook_path then
    return name .. " " .. short_path(input.file_path or input.notebook_path)
  end
  return (name:gsub("^mcp__", ""):gsub("__", " "))
end

-- The lines Enter shows under a tool call: the change for edits, what came
-- back for everything else
function M.detail(item)
  local input = item.input or {}
  local lines, lang = {}, ""
  local function add(prefix, text)
    for _, l in ipairs(vim.split(text or "", "\n", { plain = true })) do
      table.insert(lines, prefix .. l)
    end
  end
  if not item.is_error and (item.name == "Edit" or item.name == "mcp__ideas__edit_note_section") then
    lang = "diff"
    add("- ", input.old_string)
    add("+ ", input.new_string)
  elseif not item.is_error and item.name == "mcp__ideas__append_to_note_section" then
    lang = "diff"
    add("+ ", input.text)
  elseif not item.is_error and item.name == "Write" then
    add("", input.content)
  elseif item.result then
    add("", item.result)
  else
    add("", "(still running)")
  end
  local max = 40
  if not item.full and #lines > max then
    local more = #lines - max
    lines = vim.list_slice(lines, 1, max)
    table.insert(lines, string.format("… %d more lines", more))
  end
  return lines, lang
end

-- seconds between local time and UTC, the transcript's timestamps are UTC
local utc_offset = os.time() - os.time(os.date("!*t"))

-- "2026-11-25T02:08:09.123Z" -> epoch seconds, nil if it doesn't parse
local function parse_time(iso)
  local y, mo, d, h, mi, s = (iso or ""):match("^(%d+)-(%d+)-(%d+)T(%d+):(%d+):(%d+)")
  if not y then
    return nil
  end
  local t = { year = tonumber(y), month = tonumber(mo), day = tonumber(d), hour = tonumber(h), min = tonumber(mi) }
  t.sec = tonumber(s)
  return os.time(t) + utc_offset
end

local function add_prompt(state, text, at)
  text = vim.trim(text or "")
  if text == "" then
    return false
  end
  -- a slash command I typed in a kitty tab
  local command = text:match("<command%-name>(.-)</command%-name>")
  if command then
    local args = text:match("<command%-args>(.-)</command%-args>") or ""
    table.insert(state.items, { kind = "you", text = vim.trim(command .. " " .. args), at = at })
    return true
  end
  -- command output, reminders and notifications Claude Code adds
  if text:match("^<") then
    return false
  end
  if text:match("^%[Request interrupted") then
    table.insert(state.items, { kind = "note", text = "interrupted" })
    return true
  end
  -- a run from the note lists its @claude lines: "1. (line 48) the prompt"
  if text:match("^Pending @claude lines") then
    for prompt in text:gmatch("\n%d+%. %(line %d+%) ([^\n]+)") do
      table.insert(state.items, { kind = "you", text = prompt, at = at })
    end
    return true
  end
  table.insert(state.items, { kind = "you", text = text, at = at })
  return true
end

local function is_ask(name)
  return name == "mcp__ideas__ask_user" or name == "AskUserQuestion"
end

-- The answer to each question, from 'question: answer' lines (ask_user) or
-- '"question"="answer"' (AskUserQuestion), the whole result if neither fits
local function answers(item)
  local out = {}
  for _, q in ipairs(item.questions) do
    local a = item.result:match('"' .. vim.pesc(q) .. '"="(.-)"')
    -- a question can take several lines, its answer is the rest of its last
    local at = not a and item.result:find(q .. ": ", 1, true)
    if at and (at == 1 or item.result:sub(at - 1, at - 1) == "\n") then
      a = item.result:sub(at + #q + 2):match("^[^\n]*")
    end
    table.insert(out, a)
  end
  if #out < #item.questions or #out == 0 or item.is_error then
    return { vim.trim(item.result) }
  end
  return out
end

local function add_record(state, rec)
  if rec.isSidechain or rec.isMeta or type(rec.message) ~= "table" then
    return false
  end
  local content = rec.message.content
  local changed = false
  -- after a compaction Claude Code writes its summary as a user message: one
  -- folded step in the run it happened in, Enter shows the summary. As a
  -- prompt it started a new run and pushed the live steps under all of it
  if rec.isCompactSummary then
    state.compactions = (state.compactions or 0) + 1
    table.insert(state.items, {
      kind = "tool",
      id = "compact-" .. state.compactions,
      name = "compaction",
      label = "context compacted, Enter shows the summary",
      result = result_text(content),
      full = true,
    })
    return true
  end
  if rec.type == "user" then
    if type(content) == "string" then
      return add_prompt(state, content, parse_time(rec.timestamp))
    end
    for _, block in ipairs(type(content) == "table" and content or {}) do
      if block.type == "tool_result" then
        local item = state.tools[block.tool_use_id]
        if item then
          item.result = result_text(block.content)
          item.is_error = block.is_error == true
          if item.kind == "ask" then
            item.answers = answers(item)
          end
          changed = true
        end
      elseif block.type == "text" then
        changed = add_prompt(state, block.text, parse_time(rec.timestamp)) or changed
      end
    end
  elseif rec.type == "assistant" then
    for _, block in ipairs(type(content) == "table" and content or {}) do
      if block.type == "text" and vim.trim(block.text or "") ~= "" then
        table.insert(state.items, { kind = "claude", text = vim.trim(block.text) })
        changed = true
      elseif block.type == "tool_use" then
        local item = { id = block.id, name = block.name, input = block.input or {} }
        if is_ask(block.name) then
          item.kind = "ask"
          item.questions = {}
          for _, q in ipairs(item.input.questions or {}) do
            table.insert(item.questions, q.question)
          end
        else
          item.kind = "tool"
          item.label = M.label(block.name, block.input)
        end
        state.tools[block.id] = item
        table.insert(state.items, item)
        changed = true
      end
    end
  end
  return changed
end

-- Reads what was added to the transcript since the last call, true when the
-- conversation changed
function M.update(state)
  local fd = vim.uv.fs_open(state.path, "r", 438)
  if not fd then
    return false
  end
  local stat = vim.uv.fs_fstat(fd)
  local size = stat and stat.size or 0
  local reset = size < state.offset
  if reset then
    -- the file was replaced, start over
    state.offset, state.partial, state.items, state.tools = 0, "", {}, {}
  end
  local data = size > state.offset and vim.uv.fs_read(fd, size - state.offset, state.offset) or ""
  vim.uv.fs_close(fd)
  if data == "" then
    return reset
  end
  state.offset = state.offset + #data
  data = state.partial .. data
  -- a record still being written stays for the next call
  local last_newline = data:match(".*()\n")
  if not last_newline then
    state.partial = data
    return reset
  end
  state.partial = data:sub(last_newline + 1)
  local changed = reset
  for line in data:sub(1, last_newline):gmatch("[^\n]+") do
    if line:sub(1, 9) ~= '{"type":"' or line:match('^{"type":"user"') or line:match('^{"type":"assistant"') then
      local ok, rec = pcall(vim.json.decode, line, { luanil = { object = true, array = true } })
      if ok and type(rec) == "table" then
        changed = add_record(state, rec) or changed
      end
    end
  end
  return changed
end

return M
