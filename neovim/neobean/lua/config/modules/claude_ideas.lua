-- Filename: ~/github/dotfiles-latest/neovim/neobean/lua/config/modules/claude_ideas.lua
-- ~/github/dotfiles-latest/neovim/neobean/lua/config/modules/claude_ideas.lua
--
-- Summon Claude from an H2 of the daily note instead of chatting in a kitty tab
--
-- Each H2 (except "Daily Note") becomes an idea the first time I press
-- <leader>aa under it: I pick the folder it works in, and a hidden line under
-- the heading keeps its Claude session, so every later summon continues the
-- same conversation (claude -p --resume) from that folder
--
--   ## Lua lesson 2 draft
--   <!-- claude session=3f2a... cwd=~/github/notes -->
--   @claude: write the first draft covering tables and loops
--
-- - "@claude:" lines (or the shorter "@cl;", also as a list item "- @cl; ...")
--   are the prompts. A prompt covers the lines right after it up to the first
--   blank line, the next prompt or a heading: its bullet group, sub-bullets
--   and images (prompt_reach, shown in the ;cl snippet), and the code blocks
--   right below it, blank lines between (sent.code_below). <leader>ar (reply)
--   adds one from normal mode below the cursor (prompt_below). A summon sends all pending ones in the section; lines written while Claude
--   works go out automatically when it finishes
-- - Claude edits the note in this buffer, inside its own section or one of my
--   own H2s (no hidden line, like a livestream guide; never another idea's,
--   see target_section), through
--   the MCP tools in ~/github/dotfiles-latest/claude/claude-ideas-mcp.py, so I
--   can keep typing elsewhere in the note. It never writes the note on disk.
--   Its reports (### headings) run newest first, under my own text
-- - Finished prompts move to a "### Claude log" at the end of the section,
--   the newest run at the top. An indented "- @cl; ..." under a log entry
--   is a follow-up: it's sent with the entry it answers and stays under it
-- - A dimmed tag naming its folder (the last part of cwd=) and the status go
--   on the blank line under the heading, folded or not (draw_tags), so the
--   heading stays plain. With no blank line there they go on the heading
-- - Questions, permission requests and Claude's answer when it finishes open
--   in a box by themselves (the cursor doesn't move), once I'm in normal mode
--   and no other box or picker is open. q leaves a question for <leader>aq.
--   A question still waiting when its run ends (ask_user gave up after 4 h,
--   overnight) stays: its box says "run ended", and answering it sends the
--   answer to the idea as a follow-up @cl; line, a new run of the same
--   conversation. A new run of the idea drops it (Claude asks again there)
--   When the run changed the note or files, V in a question shows the diff
--   (run_changes) in delta, side by side, full screen; q goes back to it.
--   The kitty tab shows the same dots as Claude tabs, through the
--   claude_ideas_* user vars that kitty/tab_bar.py reads
-- - Claude can rename its own heading when I ask it to (the hidden line and
--   the head extmark keep the idea attached)
-- - Work happens in today's daily note: an idea I summon in another day's
--   (or unarchive, or reply to with R in its answer box) moves to the end of
--   today's first, and the note it left
--   gets a "## Claude moved" link to it (moves.leave_link). Its hidden line
--   keeps started=<day it began>, <leader>ah shows it, and once it runs on
--   more than one day its log gets "- 2026-12-06" lines above each day's runs
-- - Done ideas move to an archive file next to the note with <leader>aA (all
--   of them) or <leader>au (this one, or back from the archive file), see
--   "archive" below. <leader>ah still lists them, tagged archived
-- - An idea whose last run ended "Result: Pending: ..." shows ◷ pending in
--   <leader>ah too, <leader>ap lists only those from every note, and the
--   kitty tab shows how many in yellow (claude_ideas_pending). Something
--   else can settle it with a newer log entry: Meeting Manager's <leader>mys
--   adds "- HH:MM Scheduled with `<leader>mys` → Livestream scheduled" to
--   the idea a livestream block sits in, and the reload clears the tag
-- - @cl; lines not sent yet count as pending too: <leader>ap lists their H2
--   with "✎ 2 not sent" (one row per idea, Enter on the first one), and
--   they count in the kitty tab (sent.waiting)
-- - A run that died before it finished (Neovim killed, claude failing) or
--   that I stopped shows ◷ pending too after a reload, from saved.runs_file
--   (see "runs that died"), and <leader>ap lists it, to resume it later
-- - K anywhere in an idea shows what it waits on and its last answer, with
--   R reply, C continue, D mark done and N a new idea linking it (see
--   "K: the idea box"). N in the answer box too, to start a new conversation
--   from an answer with this one as its context instead of replying with R.
--   Uppercase like C and D, so a stray r does nothing
-- - R in a question box opens "Type my own answer…" (the last option,
--   whatever its number) in one key, in a permission box "Deny and tell
--   Claude why…"

local M = {}

local api = vim.api
local bridge = vim.fn.expand("~/github/dotfiles-latest/claude/claude-ideas-mcp.py")
-- the marks on the prompts a run got (sent.mark, sent.reanchor), in a
-- table: the module is at Lua's limit of 200 locals
local sent = {}
local index_title = "Claude archive"
-- the helpers that move ideas between days, in a table: the module is at
-- Lua's limit of 200 locals
local moves = { title = "Claude moved" }
-- a new idea's heading until Claude names it
local new_title = "New idea"
-- not ideas: the note's own H2, the archive index (see "archive" below) and
-- the links to ideas that moved to another day (leave_link)
local skip_titles = { ["Daily Note"] = true, [index_title] = true, [moves.title] = true }
local meta_pattern = "^<!%-%- claude (.-) %-%->%s*$"
local log_heading = "### Claude log"

local ns_status = api.nvim_create_namespace("claude_ideas_status")
local ns_head = api.nvim_create_namespace("claude_ideas_head")
local ns_prompt = api.nvim_create_namespace("claude_ideas_prompt")
local ns_meta = api.nvim_create_namespace("claude_ideas_meta")
local ns_repo = api.nvim_create_namespace("claude_ideas_repo")
local ns_tags = api.nvim_create_namespace("claude_ideas_tags")
-- buf -> { [ns_repo mark on an idea's H2] = folder name }
local repo_tags = {}

-- session id -> idea { session, cwd, model, buf, note, title, head_mark,
-- status, started, finished, activity, job, inflight, result, partial }
local ideas = {}
-- questions and permission requests waiting for me, oldest first
local requests = {}
local server, server_path
local ticker
local focused = true
local unseen -- "done" or "error" finished while kitty showed another window
local unseen_title -- the idea that finished unseen, named in SketchyBar's row
-- the answer box or text box on screen, only one at a time
local box_win
-- boxes waiting to open by themselves, oldest first: { req = } or { idea = }
local queue = {}
local show_next
-- leaving insert or visual mode in a note, a flash jump, or closing a box
-- holds those boxes for QUIET_MS (doing it again restarts it), so a box
-- doesn't land while I'm still writing a prompt or thinking what's next
local QUIET_MS = 10000
local quiet_until = 0
local quiet_timer
-- the idea whose box closing started the wait: its next box (a follow-up
-- question) doesn't wait, other ideas' boxes do
local quiet_idea
-- the idea of the box on screen or the last one (every box is about one)
local box_idea
local flash_jumping = false
-- reply_to(idea, text): r in an answer box, defined after dispatch
local reply_to

-- ─── note structure ────────────────────────────────────────────────────────

local function lines_of(buf, first, last)
  return api.nvim_buf_get_lines(buf, first, last, false)
end

local function line_at(buf, row)
  return lines_of(buf, row, row + 1)[1]
end

local function blank(line)
  return line == nil or not line:match("%S")
end

-- A code fence line (``` or ~~~): @claude lines between two of them are text,
-- like an example in a report, never a request. On sent: the module is at
-- Lua's 200 locals
function sent.fence_line(line)
  return line ~= nil and (line:match("^%s*```") or line:match("^%s*~~~")) ~= nil
end

-- Headings of level 1 and 2 outside code fences: { row, level, title }
local function headings(buf)
  local out, fence = {}, false
  for i, line in ipairs(lines_of(buf, 0, -1)) do
    if line:match("^%s*```") or line:match("^%s*~~~") then
      fence = not fence
    elseif not fence then
      local hashes, title = line:match("^(#+)%s+(.-)%s*$")
      if hashes and #hashes <= 2 then
        table.insert(out, { row = i - 1, level = #hashes, title = title })
      end
    end
  end
  return out
end

local function parse_meta(text)
  local meta = {}
  for key, value in text:gmatch("(%w+)=(%S+)") do
    meta[key] = value
  end
  return meta
end

-- Sets key=value on the hidden line at row (replaces it when it's there)
function moves.set_meta(buf, row, key, value)
  local line = line_at(buf, row)
  local new, n = line:gsub("(%s" .. key .. "=)%S+", "%1" .. value)
  if n == 0 then
    new = line:gsub("%s*%-%->%s*$", " " .. key .. "=" .. value .. " -->")
  end
  api.nvim_buf_set_lines(buf, row, row + 1, false, { new })
end

-- The day of a daily note (2026-11-26-Thursday.md, its -archive.md too) from
-- its file name, nil for other notes
function moves.note_date(path)
  return vim.fn.fnamemodify(path, ":t"):match("^(%d%d%d%d%-%d%d%-%d%d)")
end

-- Once an idea runs on more than one day its Claude log gets day lines,
-- "- 2026-11-26" above the runs of that day (log_prompts), so the HH:MM of
-- each entry says when. An idea that never leaves its day has none
function moves.day_line(day)
  return "- " .. day
end

function moves.parse_day(line)
  return line and line:match("^[-*+]%s+(%d%d%d%d%-%d%d%-%d%d)%s*$")
end

-- The section of the H2 at head_row. Rows are 0-based and inclusive:
-- head, meta_row (hidden line), body_first..body_last, log_row, last
local function section(buf, head_row)
  local title = line_at(buf, head_row):match("^##%s+(.-)%s*$")
  if not title then
    return nil
  end
  local last = api.nvim_buf_line_count(buf) - 1
  for _, h in ipairs(headings(buf)) do
    if h.row > head_row then
      last = h.row - 1
      break
    end
  end
  local sec = { head = head_row, title = title, last = last }
  -- the hidden line is the first non-blank line, a formatter can put a blank
  -- line between it and the heading
  local row = head_row + 1
  while row <= last and blank(line_at(buf, row)) do
    row = row + 1
  end
  local meta_text = row <= last and line_at(buf, row):match(meta_pattern)
  if meta_text then
    sec.meta_row = row
    sec.meta = parse_meta(meta_text)
  end
  for row = (sec.meta_row or head_row) + 1, last do
    if line_at(buf, row) == log_heading then
      sec.log_row = row
      break
    end
  end
  sec.body_first = (sec.meta_row or head_row) + 1
  sec.body_last = (sec.log_row or last + 1) - 1
  return sec
end

local function section_at_cursor(buf)
  local row = api.nvim_win_get_cursor(0)[1] - 1
  local head
  for _, h in ipairs(headings(buf)) do
    if h.row > row then
      break
    end
    head = h
  end
  if not head or head.level ~= 2 then
    return nil
  end
  return section(buf, head.row)
end

-- A prompt starts with "@claude:" or the shorter "@cl;", at the start of a
-- line or of a list item: "- @cl; ...", "1. @cl; ...", "- [ ] @cl; ..."
local prompt_markers = { "^@claude:%s*", "^@cl;%s*" }

-- "@newcl; <request>" starts a new idea: <leader>aa on it moves it under a
-- new H2 at the end of the note, which Claude names first thing
local new_markers = { "^@newcl;%s*" }

-- For a line starting with one of the markers: its text after the marker,
-- and how deep its wrapped lines must be indented (deeper than a list item's
-- "-", so the next item isn't part of it). nil for any other line
local function parse_marked(line, markers)
  local indent, rest = line:match("^(%s*)(.-)$")
  local need = #indent
  local item = rest:match("^[-*+]%s+(.*)$") or rest:match("^%d+[.)]%s+(.*)$")
  if item then
    rest = item:gsub("^%[.%]%s+", "")
    need = #indent + 1
  end
  for _, marker in ipairs(markers) do
    local _, e = rest:find(marker)
    if e then
      return rest:sub(e + 1), need, #indent
    end
  end
end

-- Whether next_line still belongs to a prompt that started at indent with
-- this need: not blank, not another prompt or heading, indented enough, and
-- not a list item at the prompt's level (a plain "@cl;" line right above a
-- "- call mom" bullet must not take it along)
-- A divider line: ---, *** or ___ (three or more, spaces allowed)
local function divider(line)
  local chars = line:gsub("%s", "")
  return #chars >= 3 and (chars:match("^%-+$") or chars:match("^%*+$") or chars:match("^_+$")) ~= nil
end

local function continues(next_line, need, indent)
  if blank(next_line) or divider(next_line) or sent.fence_line(next_line) or next_line:match("^#") or #next_line:match("^%s*") < need then
    return false
  end
  local item_indent = next_line:match("^(%s*)[-*+]%s") or next_line:match("^(%s*)%d+[.)]%s")
  return not (item_indent and #item_indent <= indent)
end

local function parse_prompt(line)
  return parse_marked(line, prompt_markers)
end

local function parse_new(line)
  return parse_marked(line, new_markers)
end

local function is_prompt(line)
  return parse_prompt(line) ~= nil
end

local function squash(parts)
  return vim.trim((table.concat(parts, " "):gsub("%s+", " ")))
end

-- A list item, bullet or numbered, at any indent
function sent.item(line)
  return line:match("^%s*[-*+]%s") ~= nil or line:match("^%s*%d+[.)]%s") ~= nil
end

-- A request's lines as its Claude log entry at indent out: its own text in
-- one line, without the marker, and the bullets under it as lines nested
-- below the entry. The bullets next to a "- @cl; ..." go one level deeper,
-- the ones already under it keep their level. All of them used to be joined
-- with the text, "text - bullet - ![Image](...) - bullet" (2026-12-23)
function sent.entry(lines, out)
  local text, _, base = parse_prompt(lines[1])
  local head, i = { text or lines[1] }, 2
  while i <= #lines and not sent.item(lines[i]) do
    table.insert(head, lines[i])
    i = i + 1
  end
  base = base or 0
  -- "1. @cl; ..." followed by "2. ...": a list that doesn't start at 1 right
  -- under text is more text for Markdown, so those become bullets
  local number = (lines[i] or ""):match("^%s*(%d+)[.)]%s")
  local renumber = number and tonumber(number) ~= 1 and #lines[i]:match("^%s*")
  local rest, shift = {}, 0
  for j = i, #lines do
    local line = lines[j]
    local indent = #line:match("^%s*")
    local body = line:sub(indent + 1)
    if sent.item(line) then
      if indent <= base then
        base, shift = indent, 2
      end
      if indent == renumber then
        body = body:gsub("^%d+[.)]%s+", "- ")
      end
    end
    table.insert(rest, string.rep(" ", out + math.max(indent - base + shift, 2)) .. body)
  end
  return squash(head), rest
end

-- The code blocks under a request whose lines end at index i of lines. The
-- formatter always puts a blank line before and after a fence, so a code
-- block bridges them: a fence after only blank lines opens one, it goes whole
-- up to its closing fence, then the next group of lines after only blank
-- lines (a paragraph or a list, up to its next blank line) joins too, then
-- the next block below the same way. A group with no code block after it
-- ends the request. Returns their lines, without the blank lines between
-- them, and the request's new last index. An unclosed fence is left out
function sent.code_below(lines, i)
  local function ends(line)
    return blank(line) or divider(line) or sent.fence_line(line) or line:match("^#") or is_prompt(line) or parse_new(line)
  end
  local code = {}
  while true do
    local open = i + 1
    while open <= #lines and blank(lines[open]) do
      open = open + 1
    end
    if open > #lines or not sent.fence_line(lines[open]) then
      break
    end
    local close = open + 1
    while close <= #lines and not sent.fence_line(lines[close]) do
      close = close + 1
    end
    if close > #lines then
      break
    end
    vim.list_extend(code, lines, open, close)
    i = close
    local group = i + 1
    while group <= #lines and blank(lines[group]) do
      group = group + 1
    end
    -- a fence right there is the next block (the loop goes on), and the
    -- blank lines join only with a group after them
    if group <= #lines and not ends(lines[group]) then
      i = group - 1
    end
    while i < #lines do
      local next_line = lines[i + 1]
      if ends(next_line) then
        break
      end
      i = i + 1
      table.insert(code, next_line)
    end
  end
  return code, i
end

-- prompts in the body: { first, last, text }, then the follow-ups in the
-- Claude log: an indented "- @cl; ..." under a log entry, which also carry
-- the entry they answer (follows) and their indent, so they stay there as
-- its sub-entries (log_prompts). An "@cl;" at the log's top level is ignored
local function prompt_blocks(buf, sec)
  local blocks = {}
  -- Whether next_line still belongs to a request in the section's body: every
  -- line down to the first blank line, a --- line, a code fence or a heading,
  -- the sibling bullets of a "- @cl; ..." too. Its images and links reach that
  -- far and those lines move to the log with it, so the gray "sent" mark and
  -- the request text cover them as well (a plain "@cl;" right above a list
  -- takes the list along, a blank line between them keeps it out). The code
  -- blocks right below it are its too, verbatim in code (sent.code_below)
  local function reaches(next_line)
    return not (blank(next_line) or divider(next_line) or sent.fence_line(next_line) or next_line:match("^#"))
  end
  local lines = lines_of(buf, sec.body_first, sec.body_last + 1)
  local i, fence = 1, false
  while i <= #lines do
    local text
    if sent.fence_line(lines[i]) then
      fence = not fence
    elseif not fence then
      text = parse_prompt(lines[i])
    end
    if text then
      local first, parts = i, { text }
      while i < #lines do
        local next_line = lines[i + 1]
        if is_prompt(next_line) or parse_new(next_line) or not reaches(next_line) then
          break
        end
        i = i + 1
        table.insert(parts, next_line)
      end
      local code
      code, i = sent.code_below(lines, i)
      table.insert(blocks, {
        first = sec.body_first + first - 1,
        last = sec.body_first + i - 1,
        text = squash(parts),
        code = code,
      })
    end
    i = i + 1
  end
  if not sec.log_row then
    return blocks
  end
  local top = sec.log_row + 1
  local log = lines_of(buf, top, sec.last + 1)
  local entry, collecting
  i, fence = 1, false
  while i <= #log do
    local line = log[i]
    local text, need, indent
    if sent.fence_line(line) then
      fence = not fence
    elseif not fence then
      text, need, indent = parse_prompt(line)
    end
    if text and indent > 0 and entry then
      local first, parts = i, { text }
      while i < #log do
        local next_line = log[i + 1]
        if is_prompt(next_line) or not continues(next_line, need, indent) then
          break
        end
        i = i + 1
        table.insert(parts, next_line)
      end
      table.insert(blocks, {
        first = top + first - 1,
        last = top + i - 1,
        text = squash(parts),
        follows = squash(entry),
        indent = indent,
      })
      collecting = false
    elseif line:match("^[-*+]%s") then
      entry, collecting = { (line:gsub("^[-*+]%s+", "")) }, true
    elseif collecting and not blank(line) and not sent.item(line) then
      table.insert(entry, line)
    else
      collecting = false
    end
    i = i + 1
  end
  return blocks
end

-- ─── ideas ─────────────────────────────────────────────────────────────────

local function head_row(idea)
  if not api.nvim_buf_is_valid(idea.buf) then
    return nil
  end
  local pos = api.nvim_buf_get_extmark_by_id(idea.buf, ns_head, idea.head_mark, {})
  -- an edit that replaced the whole note (set_lines 0, -1) pushes the mark
  -- past the last line: that's no heading, restore_status anchors it again
  local line = pos[1] and line_at(idea.buf, pos[1])
  if not (line and line:match("^##%s")) then
    return nil
  end
  return pos[1]
end

local function idea_section(idea)
  local row = head_row(idea)
  return row and section(idea.buf, row)
end

local function mark_range(buf, ns, id)
  if not id then
    return nil
  end
  local pos = api.nvim_buf_get_extmark_by_id(buf, ns, id, { details = true })
  if not pos[1] then
    return nil
  end
  return pos[1], pos[3].end_row or pos[1]
end

-- The mark on a prompt the run got, rows first..last: shown "⇢ sent", and
-- log_prompts moves those rows to the Claude log when the run ends
function sent.mark(buf, first, last)
  return api.nvim_buf_set_extmark(buf, ns_prompt, first, 0, {
    end_row = last,
    end_col = #(line_at(buf, last) or ""),
    hl_group = "ClaudeIdeasSent",
    -- a line put right above it while Claude works (<leader>ar on the H2
    -- puts its @cl; line there) pushes it down instead of joining it: in
    -- the range it counted as sent, so it never went out and log_prompts
    -- deleted it with this one
    right_gravity = true,
    end_right_gravity = true,
    virt_text = { { " ⇢ sent", "ClaudeIdeasSent" } },
    virt_text_pos = "eol",
  })
end

local function inflight_starts(idea)
  local starts = {}
  for _, p in ipairs(idea.inflight) do
    local first = mark_range(idea.buf, ns_prompt, p.mark)
    if first then
      starts[first] = true
    end
  end
  return starts
end

local function pending_blocks(idea, sec)
  local busy = inflight_starts(idea)
  return vim.tbl_filter(function(b)
    return not busy[b.first]
  end, prompt_blocks(idea.buf, sec))
end

local function idea_requests(idea)
  return vim.tbl_filter(function(r)
    return r.idea == idea
  end, requests)
end

local function elapsed(seconds)
  return string.format("%d:%02d", math.floor(seconds / 60), seconds % 60)
end

-- What an idea is doing (text, highlight), shown after its heading, in the
-- sidebar's bar and in the ideas picker. nil before its first run
local function idea_status(idea)
  if #idea_requests(idea) > 0 then
    return "● question waiting", "ClaudeIdeasQuestion"
  elseif idea.job then
    local text = "◐ working " .. elapsed(os.time() - idea.started)
    if idea.lock_wait then
      -- its next file change waits for another idea of the repo (write lock)
      text = text .. " · ⏳ waiting to write after " .. idea.lock_wait
    elseif idea.activity then
      text = text .. " · " .. idea.activity
    end
    return text, "ClaudeIdeasWorking"
  elseif idea.status == "done" then
    return "✓ done " .. os.date("%H:%M", idea.finished), "ClaudeIdeasDone"
  elseif idea.status == "pending" then
    local text = "◷ pending " .. os.date("%H:%M", idea.finished)
    local why = idea.pending_why or ""
    if why ~= "" then
      -- what's left, as in its Claude log entry, shortened to fit on the heading
      text = text .. " · " .. (vim.fn.strchars(why) > 40 and vim.fn.strcharpart(why, 0, 39) .. "…" or why)
    end
    return text, "ClaudeIdeasPending"
  elseif idea.status == "error" then
    return "✗ failed " .. os.date("%H:%M", idea.finished), "ClaudeIdeasError"
  elseif idea.status == "stopped" then
    return "■ stopped " .. os.date("%H:%M", idea.finished), "ClaudeIdeasError"
  end
end

-- The idea's status is drawn with its folder tag by the decoration provider
-- (see draw_tags), this keeps the text and asks for a redraw
local function render(idea)
  if not api.nvim_buf_is_valid(idea.buf) then
    return
  end
  local text, hl = idea_status(idea)
  if text and hl == "ClaudeIdeasQuestion" then
    text = text .. "  <leader>aq"
  end
  idea.status_text, idea.status_hl = text, hl
  pcall(api.nvim__redraw, { buf = idea.buf, valid = false })
end

-- ─── kitty tab dot ─────────────────────────────────────────────────────────

-- The same vars put this Neovim window in SketchyBar's agent popup
-- (kitty/scripts/kitty-opencode-sessions.sh lists it as a CL row), with
-- claude_ideas_title naming the idea that needs me, finished or is working.
-- SketchyBar is told right away, as the Claude Code hook does.
-- claude_ideas_pending is how many ideas in my notes ended "Pending:" or
-- have lines not sent yet
-- (refresh_pending), tab_bar.py draws it in yellow on this tab.
-- One kitty @ at a time, the newest state sent last: separate ones raced,
-- and a cleared question could land before the question itself or fail
-- while kitty switched sessions, which left the "!" in SketchyBar with
-- nothing waiting (2026-12-10). sent is what kitty has (set only when kitty @
-- succeeds), want the state to send, busy while a kitty @ runs
local published = { sent = nil, want = nil, busy = false }
function published.send()
  local want = published.want
  if published.busy or not want or want.key == published.sent then
    return
  end
  published.busy = true
  local started = pcall(vim.system, want.cmd, { text = true }, function(res)
    vim.schedule(function()
      published.busy = false
      if res.code == 0 then
        published.sent = want.key
        pcall(vim.system, { "/opt/homebrew/bin/sketchybar", "--trigger", "opencode_update" })
      end
      -- a newer state came while this one ran; a failed one waits for the
      -- next change or focus instead of retrying in a loop
      if published.want ~= want then
        published.send()
      end
    end)
  end)
  if not started then
    published.busy = false
  end
end
-- ideas that wait on me (ended pending or have lines not sent yet), in
-- every note, set by refresh_pending
local pending_count = 0
local refresh_pending
-- force: send even if kitty should have it already (focus, a stale var)
local function publish(force)
  -- a question or answer shows in lualine now, not on its next 1 s refresh
  pcall(function()
    require("lualine").refresh()
  end)
  local wid, pid = vim.env.KITTY_WINDOW_ID, vim.env.KITTY_PID
  if not wid or not pid then
    return
  end
  local busy, waiting, reason, title = 0, 0, "none", nil
  for _, idea in pairs(ideas) do
    if idea.job then
      busy = 1
      title = title or idea.title
    end
  end
  if #requests > 0 then
    waiting, reason, title = 1, "question", requests[1].idea.title
  elseif unseen then
    waiting, reason, title = 1, unseen, unseen_title or title
  end
  local vars = {
    "claude_ideas_busy=" .. busy,
    "claude_ideas_waiting=" .. waiting,
    "claude_ideas_reason=" .. reason,
    "claude_ideas_title=" .. (title or ""),
    "claude_ideas_pending=" .. pending_count,
  }
  local key = table.concat(vars, " ")
  if force then
    published.sent = nil
  end
  local cmd = { "/Applications/kitty.app/Contents/MacOS/kitty", "@", "--to", "unix:/tmp/kitty-" .. pid, "set-user-vars", "--match", "id:" .. wid }
  vim.list_extend(cmd, vars)
  published.want = { key = key, cmd = cmd }
  published.send()
end

local function acknowledge()
  if unseen then
    unseen, unseen_title = nil, nil
    publish()
  end
end

-- ─── answer boxes ──────────────────────────────────────────────────────────

local function wrap(text, width, indent)
  local out = {}
  for _, para in ipairs(vim.split(text or "", "\n", { plain = true })) do
    local line = indent
    for word in para:gmatch("%S+") do
      if #line + #word + 1 > width and vim.trim(line) ~= "" then
        table.insert(out, line)
        line = indent
      end
      line = (vim.trim(line) == "" and indent or line .. " ") .. word
    end
    table.insert(out, line)
  end
  return out
end

-- A question's text as Markdown, the way Claude is told to write steps: a
-- bullet's wrapped lines hang under its text and keep its indent (wrap()
-- squeezed it to one space, so nested steps all read as one), a `code`
-- span never breaks across lines. Returns the lines and their marks for
-- md_marks: `code` and **bold** in the note's colors with the backticks and
-- stars hidden, the bullet markers colored
local function md_wrap(text, width)
  local out, marks = {}, {}
  local function scan(line)
    local row = #out - 1
    local s = 1
    while true do
      local a, b = line:find("`[^`]+`", s)
      if not a then
        break
      end
      table.insert(marks, { row, a, b - 1, "@markup.raw.markdown_inline" })
      table.insert(marks, { row, a - 1, a, conceal = true })
      table.insert(marks, { row, b - 1, b, conceal = true })
      s = b + 1
    end
    s = 1
    while true do
      local a, b = line:find("%*%*[^*`]+%*%*", s)
      if not a then
        break
      end
      table.insert(marks, { row, a + 1, b - 2, "@markup.strong" })
      table.insert(marks, { row, a - 1, a + 1, conceal = true })
      table.insert(marks, { row, b - 2, b, conceal = true })
      s = b + 1
    end
  end
  local dw = vim.fn.strdisplaywidth
  for _, para in ipairs(vim.split(text or "", "\n", { plain = true })) do
    local lead = para:match("^%s*"):gsub("\t", "  ")
    local body = vim.trim(para)
    local marker = body:match("^[-*+] ") or body:match("^%d+[.)] ") or ""
    -- the words, a `code span` with spaces kept as one
    local tokens, open = {}, false
    for word in body:sub(#marker + 1):gmatch("%S+") do
      if open then
        tokens[#tokens] = tokens[#tokens] .. " " .. word
      else
        table.insert(tokens, word)
      end
      if select(2, word:gsub("`", "")) % 2 == 1 then
        open = not open
      end
    end
    local prefix = " " .. lead .. marker
    if marker ~= "" then
      table.insert(marks, { #out, #prefix - #marker, #prefix - 1, "@markup.list" })
    end
    local hang = " " .. lead .. string.rep(" ", #marker)
    local line, empty = prefix, true
    for _, tok in ipairs(tokens) do
      if not empty and dw(line) + 1 + dw(tok) > width then
        table.insert(out, line)
        scan(line)
        line, empty = hang, true
      end
      line = line .. (empty and "" or " ") .. tok
      empty = false
    end
    table.insert(out, line)
    scan(line)
  end
  return out, marks
end

-- md_wrap's marks on buf, its lines starting at row 0. The window needs
-- conceallevel 2 to hide the backticks
local function md_marks(buf, ns, marks)
  for _, m in ipairs(marks) do
    pcall(api.nvim_buf_set_extmark, buf, ns, m[1], m[2], {
      end_col = m[3],
      hl_group = m[4],
      conceal = m.conceal and "" or nil,
    })
  end
end

-- the box hides md_wrap's backticks and stars, also on the cursor line
local function md_conceal(win)
  vim.wo[win].conceallevel = 2
  vim.wo[win].concealcursor = "nvic"
end

-- What a box is about, on its first lines: the idea's whole heading (the
-- box title cut a long one from the left, its start was lost), what I asked
-- in this run (asked, its @claude lines' text) on up to 2 lines, and a rule
-- before the box's own text. indent: the box text's left margin. Returns
-- the lines and { row, hl } for each
local function box_header(idea, asked, width, indent)
  local lines, hls = {}, {}
  for _, l in ipairs(wrap(idea.title or "?", width - 1, indent)) do
    table.insert(lines, l)
    table.insert(hls, { #lines - 1, "@markup.heading.2.markdown" })
  end
  local text = table.concat(asked or {}, " · ")
  -- an image is just [image], its path says nothing here
  text = vim.trim((text:gsub("!%b[]%b()", "[image]"):gsub("%s+", " ")))
  if text ~= "" then
    local said = wrap("You asked: " .. text, width - 1, indent)
    if #said > 2 then
      said = { said[1], vim.fn.strcharpart(said[2], 0, vim.fn.strchars(said[2]) - 1) .. "…" }
    end
    for _, l in ipairs(said) do
      table.insert(lines, l)
      table.insert(hls, { #lines - 1, "Comment" })
    end
  end
  table.insert(lines, indent .. string.rep("─", width - 1 - #indent))
  table.insert(hls, { #lines - 1, "Comment" })
  return lines, hls
end

local function header_marks(buf, ns, hls)
  for _, h in ipairs(hls) do
    pcall(api.nvim_buf_set_extmark, buf, ns, h[1], 0, { end_row = h[1] + 1, hl_group = h[2], priority = 200 })
  end
end

-- A rounded box centered over the whole editor, or with its top at row
local function open_box(buf, width, height, title, footer, row, marks)
  box_win = require("config.modules.float_keys").open(buf, true, {
    relative = "editor",
    width = width,
    height = math.max(1, math.min(height, vim.o.lines - 6)),
    row = row or math.max(1, math.floor((vim.o.lines - height) / 2) - 1),
    col = math.floor((vim.o.columns - width) / 2),
    style = "minimal",
    border = "rounded",
    title = " " .. title .. " ",
    title_pos = "left",
    footer = footer,
    footer_pos = "right",
    footer_marks = marks,
  })
  return box_win
end

-- A box to write my own answer in, as long as I want: the question on top,
-- an editor under it that starts in insert mode. Ctrl-s sends, q in normal
-- mode cancels. done(text) or done(nil) when cancelled. plain: the question
-- isn't Markdown (a permission request's command)
local function write_answer(title, question, done, cancel_hint, plain)
  local width = math.min(72, vim.o.columns - 8)
  local qlines, qmarks
  if plain then
    qlines, qmarks = wrap(question or "", width - 2, " "), {}
  else
    qlines, qmarks = md_wrap(question, width - 2)
  end
  local qheight = math.min(#qlines, math.max(3, vim.o.lines - 20))
  local eheight = math.max(5, math.min(12, vim.o.lines - qheight - 10))
  local top = math.max(1, math.floor((vim.o.lines - (qheight + eheight + 4)) / 2) - 1)
  local col = math.floor((vim.o.columns - width) / 2)

  local qbuf = api.nvim_create_buf(false, true)
  vim.bo[qbuf].bufhidden = "wipe"
  api.nvim_buf_set_lines(qbuf, 0, -1, false, qlines)
  md_marks(qbuf, ns_status, qmarks)
  vim.bo[qbuf].modifiable = false
  local qwin = api.nvim_open_win(qbuf, false, {
    relative = "editor",
    row = top,
    col = col,
    width = width,
    height = qheight,
    style = "minimal",
    border = "rounded",
    title = " " .. title .. " ",
    title_pos = "left",
    focusable = false,
  })
  vim.wo[qwin].wrap = false
  md_conceal(qwin)

  local ebuf = api.nvim_create_buf(false, true)
  vim.bo[ebuf].bufhidden = "wipe"
  vim.bo[ebuf].filetype = "markdown"
  local ewin = require("config.modules.float_keys").open(ebuf, true, {
    relative = "editor",
    row = top + qheight + 2,
    col = col,
    width = width,
    height = eheight,
    style = "minimal",
    border = "rounded",
    title = " Your answer ",
    title_pos = "left",
    footer = " Ctrl-s send · q (normal mode) " .. (cancel_hint or "back to the options") .. " ",
    footer_pos = "right",
  })
  box_win = ewin
  vim.wo[ewin].wrap = true
  vim.wo[ewin].linebreak = true
  -- markdown's textwidth would break the answer into lines mid sentence,
  -- the window wraps it on screen instead
  vim.bo[ebuf].textwidth = 0

  local finished = false
  local function finish(text)
    if finished then
      return
    end
    finished = true
    vim.cmd("stopinsert")
    for _, win in ipairs({ ewin, qwin }) do
      if api.nvim_win_is_valid(win) then
        api.nvim_win_close(win, true)
      end
    end
    done(text)
  end
  vim.keymap.set({ "n", "i" }, "<C-s>", function()
    local text = vim.trim(table.concat(api.nvim_buf_get_lines(ebuf, 0, -1, false), "\n"))
    finish(text ~= "" and text or nil)
  end, { buffer = ebuf, nowait = true })
  vim.keymap.set("n", "q", function()
    finish(nil)
  end, { buffer = ebuf, nowait = true })
  -- closed another way (:q), same as cancelling
  api.nvim_create_autocmd("WinClosed", {
    pattern = tostring(ewin),
    once = true,
    callback = function()
      vim.schedule(function()
        finish(nil)
      end)
    end,
  })
  vim.cmd("startinsert")
end

-- A box with a text and options, opened over the whole editor
-- o = { title, text, options = { { label, description } }, multi, custom,
-- on_goto, plain, idea, asked, custom_hint }; o.text is Markdown unless
-- plain; R opens o.custom (custom_hint names it in the footer); with
-- o.idea its heading and what I asked (o.asked) go on top, box_header;
-- done(nil) when closed for later, { label } / { labels } / { custom = text }
-- when answered
local function choose(o, done)
  local items = vim.deepcopy(o.options)
  if o.custom then
    table.insert(items, { label = o.custom, custom = true })
  end
  local width = math.min(72, vim.o.columns - 8)
  local sel, picked, rows = 1, {}, {}
  local buf = api.nvim_create_buf(false, true)
  vim.bo[buf].bufhidden = "wipe"
  -- its own filetype so stay-centered (skip_filetypes) leaves it alone: its
  -- zz on the first option scrolled the question's top out of the box
  vim.bo[buf].filetype = "claude_ideas_box"

  local head, head_hls = {}, {}
  if o.idea then
    head, head_hls = box_header(o.idea, o.asked, width, " ")
  end
  local function draw()
    local lines, desc, marks = vim.list_slice(head), {}, {}
    if o.plain then
      vim.list_extend(lines, wrap(o.text, width - 2, " "))
    else
      local text_lines
      text_lines, marks = md_wrap(o.text, width - 2)
      for _, m in ipairs(marks) do
        m[1] = m[1] + #head
      end
      vim.list_extend(lines, text_lines)
    end
    table.insert(lines, "")
    for i, item in ipairs(items) do
      local box = (o.multi and not item.custom) and (picked[i] and "[x] " or "[ ] ") or ""
      table.insert(lines, string.format(" %s %d. %s%s", i == sel and "›" or " ", i, box, item.label))
      rows[i] = #lines
      if item.description and item.description ~= "" then
        for _, l in ipairs(wrap(item.description, width - 2, "      ")) do
          table.insert(lines, l)
          desc[#lines] = true
        end
      end
    end
    vim.bo[buf].modifiable = true
    api.nvim_buf_set_lines(buf, 0, -1, false, lines)
    vim.bo[buf].modifiable = false
    api.nvim_buf_clear_namespace(buf, ns_status, 0, -1)
    for row in pairs(desc) do
      api.nvim_buf_set_extmark(buf, ns_status, row - 1, 0, { line_hl_group = "Comment" })
    end
    md_marks(buf, ns_status, marks)
    header_marks(buf, ns_status, head_hls)
    return #lines
  end

  local height = draw()
  -- Ctrl-s commits, not Enter or a digit: a box that opened by itself while
  -- I was typing would take the Enter I meant for the note as an answer
  local footer = o.multi and " j/k move · Space toggle · Ctrl-s send · q later "
    or " j/k move · Ctrl-s pick · q later "
  if o.custom then
    footer = footer:gsub(" $", " · R " .. (o.custom_hint or "own answer") .. " ")
  end
  if o.on_goto then
    footer = footer:gsub(" $", " · g heading ")
  end

  -- what the run changed so far (o.preview, diff lines): V shows it in delta,
  -- side by side like lazygit, in a float over the whole editor. It was a
  -- plain diff pane stacked above the box: hard to read, and two boxes
  local changes = o.preview and o.preview()
  if changes and #changes == 0 then
    changes = nil
  end
  if changes then
    footer = footer:gsub(" $", " · V changes ")
  end
  -- V in its own color: this question has a diff to show
  local win = open_box(buf, width, height, o.title, footer, nil, changes and { ["V changes"] = "FloatKeysMark" })
  vim.wo[win].cursorline = true
  vim.wo[win].wrap = false
  md_conceal(win)

  -- the option the cursor is on (its label or its description lines), nil
  -- in the question above them
  local function option_at(row)
    local at
    for i = 1, #items do
      if rows[i] <= row then
        at = i
      end
    end
    return at
  end
  local function move(to)
    -- a question taller than the box opens with the cursor on its first line:
    -- the first j/k only goes down to the picked option
    if option_at(api.nvim_win_get_cursor(win)[1]) ~= sel then
      to = sel
    end
    sel = math.max(1, math.min(#items, to))
    draw()
    api.nvim_win_set_cursor(win, { rows[sel], 0 })
  end
  -- a tap on the phone (mouse), a finger scroll, G or Ctrl-d move the cursor
  -- without j/k: the option it lands on becomes the picked one, so Ctrl-s
  -- sends the one › shows, not the first
  local function follow_cursor()
    if not api.nvim_win_is_valid(win) then
      return
    end
    local cur = api.nvim_win_get_cursor(win)
    local at = option_at(cur[1])
    if at and at ~= sel then
      sel = at
      draw()
      api.nvim_win_set_cursor(win, cur)
    end
  end
  api.nvim_create_autocmd("CursorMoved", { buffer = buf, callback = follow_cursor })
  local function close()
    if api.nvim_win_is_valid(win) then
      api.nvim_win_close(win, true)
    end
  end
  local function pick()
    follow_cursor()
    local item = items[sel]
    close()
    if item.custom then
      write_answer(o.title, o.text, function(text)
        if text then
          done({ custom = text })
        else
          -- cancelled: back to the options, the question still waits
          choose(o, done)
        end
      end, nil, o.plain)
    elseif o.multi then
      local labels = {}
      for i, it in ipairs(items) do
        if picked[i] then
          table.insert(labels, it.label)
        end
      end
      if #labels == 0 then
        labels = { item.label }
      end
      done({ labels = labels })
    else
      done({ label = item.label })
    end
  end

  -- a box that opened by itself ignores keys for half a second, so one that
  -- was already on its way can't do anything in it
  local ready_at = o.guard and (vim.uv.hrtime() / 1e6 + 500) or 0
  local function map(lhs, fn)
    vim.keymap.set("n", lhs, function()
      if vim.uv.hrtime() / 1e6 >= ready_at then
        fn()
      end
    end, { buffer = buf, nowait = true })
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
  for i = 1, #items do
    map(tostring(i), function()
      move(i)
    end)
  end
  map(" ", function()
    if o.multi and not items[sel].custom then
      picked[sel] = not picked[sel]
      move(sel)
    end
  end)
  if changes then
    map("V", function()
      require("config.modules.delta_view").open(changes, " What this run changed ", win)
    end)
  end
  map("<C-s>", pick)
  -- R writes my own answer whatever number its option has (the last one):
  -- the one I pick most, and one key on the phone too
  if o.custom then
    map("R", function()
      sel = #items
      api.nvim_win_set_cursor(win, { rows[sel], 0 })
      pick()
    end)
  end
  -- Enter does nothing here
  map("<CR>", function() end)
  for _, lhs in ipairs({ "q", "<Esc>" }) do
    map(lhs, function()
      close()
      done(nil)
    end)
  end
  if o.on_goto then
    map("g", function()
      close()
      done(nil)
      o.on_goto()
    end)
  end
  -- the box opens at its top so I start reading the question: on the first
  -- option when it all fits, on the first line when the question is taller
  if height <= api.nvim_win_get_height(win) then
    move(1)
  else
    api.nvim_win_set_cursor(win, { 1, 0 })
  end
  vim.fn.winrestview({ topline = 1 })
end

-- A box that shows a Markdown text, scrolls like a normal buffer
-- o = { title, text, on_goto, on_close, on_reply, guard, idea, asked, keys }
-- keys: more { lhs, label, fn } in the box and its footer (the K box's C, D, N);
-- done_mark: D done in its own color
-- with o.idea its heading and what I asked (o.asked) go on top, box_header
local function show_text(o)
  -- What's left for me to do, so I spot it in a wall of text (2026-12-12):
  -- Claude puts each step on its own line starting "You:" (its prompt rule),
  -- and a "Result: Pending:" or "◷ Pending:" line says what's left too. Those
  -- lines in ClaudeIdeasTodo (DiagnosticWarn, the yellow nothing else in the
  -- box uses), a "You:" line with an icon before it. Rows from first on. Kept
  -- inside show_text, the file is at Lua's limit of 200 top level locals
  local function todo_marks(buf, ns, first)
    for i, l in ipairs(api.nvim_buf_get_lines(buf, first, -1, false)) do
      local row = first + i - 1
      local you = l:match("^%s*[-*+]?%s*()%**You:%**%s")
      if you or l:match("^%s*%**Result:%**%s*Pending") or l:match("^%s*%**◷ Pending:") then
        pcall(api.nvim_buf_set_extmark, buf, ns, row, 0, {
          end_row = row + 1,
          hl_group = "ClaudeIdeasTodo",
          priority = 250,
        })
      end
      if you then
        pcall(api.nvim_buf_set_extmark, buf, ns, row, you - 1, {
          virt_text = { { " ", "ClaudeIdeasTodo" } },
          virt_text_pos = "inline",
        })
      end
    end
  end
  -- The "You:" steps first, the first thing I read (2026-12-13): Claude ends
  -- with them, under the whole report. They're taken out of where they were
  -- and go on top of the text, a blank line after them, blank lines left
  -- doubled where they were go to one. The note and the log keep them as is
  local function you_first(text)
    local you, rest = {}, {}
    for _, l in ipairs(vim.split(text, "\n", { plain = true })) do
      if l:match("^%s*[-*+]?%s*%**You:%**%s") then
        you[#you + 1] = l
      elseif not (l:match("^%s*$") and #rest > 0 and rest[#rest]:match("^%s*$")) then
        rest[#rest + 1] = l
      end
    end
    if #you == 0 then
      return vim.split(text, "\n", { plain = true })
    end
    while #rest > 0 and rest[1]:match("^%s*$") do
      table.remove(rest, 1)
    end
    while #rest > 0 and rest[#rest]:match("^%s*$") do
      table.remove(rest)
    end
    if #rest > 0 then
      you[#you + 1] = ""
    end
    return vim.list_extend(you, rest)
  end
  local width = math.min(90, vim.o.columns - 8)
  local head, head_hls = {}, {}
  if o.idea then
    head, head_hls = box_header(o.idea, o.asked, width, "")
  end
  local lines = vim.list_extend(vim.list_slice(head), you_first(o.text))
  local buf = api.nvim_create_buf(false, true)
  vim.bo[buf].bufhidden = "wipe"
  api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.bo[buf].filetype = "markdown"
  vim.bo[buf].modifiable = false
  header_marks(buf, ns_status, head_hls)
  todo_marks(buf, ns_status, #head)
  -- rows the text takes once wrapped
  local height = 0
  for _, l in ipairs(lines) do
    height = height + math.max(1, math.ceil(vim.fn.strdisplaywidth(l) / width))
  end
  -- gh, a plain g would block gg
  local footer = (o.on_reply and " R reply ·" or "")
  for _, k in ipairs(o.keys or {}) do
    footer = footer .. " " .. k[1] .. " " .. k[2] .. " ·"
  end
  footer = footer .. (o.on_goto and " q close · gh heading " or " q close ")
  -- D done in its own color when the idea is pending (o.done_mark), like
  -- V changes in a question box but not its green: DiagnosticInfo
  local marks
  if o.done_mark then
    api.nvim_set_hl(0, "ClaudeIdeasDoneKey", { link = "DiagnosticInfo", default = true })
    marks = { ["D done"] = "ClaudeIdeasDoneKey" }
  end
  local win = open_box(buf, width, height, o.title, footer, nil, marks)
  vim.wo[win].wrap = true
  vim.wo[win].linebreak = true
  if o.on_close then
    -- however it closes (q, :q, another window), the buffer is wiped with it
    api.nvim_create_autocmd("BufWipeout", { buffer = buf, once = true, callback = o.on_close })
  end
  local ready_at = o.guard and (vim.uv.hrtime() / 1e6 + 500) or 0
  local function close()
    if api.nvim_win_is_valid(win) and vim.uv.hrtime() / 1e6 >= ready_at then
      api.nvim_win_close(win, true)
      return true
    end
  end
  for _, lhs in ipairs({ "q", "<Esc>" }) do
    vim.keymap.set("n", lhs, close, { buffer = buf, nowait = true })
  end
  if o.on_goto then
    vim.keymap.set("n", "gh", function()
      if close() then
        o.on_goto()
      end
    end, { buffer = buf, nowait = true })
  end
  if o.on_reply then
    -- uppercase like the K box's C and D, so a stray r does nothing
    vim.keymap.set("n", "R", function()
      if close() then
        o.on_reply()
      end
    end, { buffer = buf, nowait = true })
  end
  for _, k in ipairs(o.keys or {}) do
    vim.keymap.set("n", k[1], function()
      -- k.check (D's done_check) false keeps the box open
      if k.check and vim.uv.hrtime() / 1e6 >= ready_at and not k.check() then
        return
      end
      if close() then
        k[3]()
      end
    end, { buffer = buf, nowait = true })
  end
end

-- Things kept on disk (run diffs, runs, saved questions), declared here so
-- remove_request can use it (one table: the file is at Lua's 200 locals limit)
local saved = {
  dir = vim.fn.stdpath("state") .. "/claude-ideas-diffs",
  keep_days = 90,
  max_write = 300,
  name_format = "%Y-%m-%d_%H-%M-%S",
}

-- ─── requests from Claude ──────────────────────────────────────────────────

local function remove_request(req)
  for i, r in ipairs(requests) do
    if r == req then
      table.remove(requests, i)
      break
    end
  end
  if req.kind == "ask" then
    saved.set_question(req.idea.session, nil)
  end
  render(req.idea)
  publish()
end

local function goto_idea(idea)
  local row = head_row(idea)
  if not row then
    return
  end
  for _, win in ipairs(api.nvim_list_wins()) do
    if api.nvim_win_get_buf(win) == idea.buf then
      api.nvim_set_current_win(win)
      api.nvim_win_set_cursor(win, { row + 1, 0 })
      return true
    end
  end
  api.nvim_set_current_buf(idea.buf)
  api.nvim_win_set_cursor(0, { row + 1, 0 })
  return true
end

local function describe_permission(params)
  local input = params.input or {}
  local name = params.tool_name or "a tool"
  if name == "Bash" then
    return "Claude wants to run:\n"
      .. (input.command or "")
      .. (input.description and ("\n\n" .. input.description) or "")
  elseif input.file_path then
    return string.format("Claude wants to use %s on:\n%s", name, vim.fn.fnamemodify(input.file_path, ":~"))
  elseif input.url then
    return string.format("Claude wants to use %s on:\n%s", name, input.url)
  end
  local json = vim.json.encode(input)
  if #json > 400 then
    json = json:sub(1, 400) .. "…"
  end
  return string.format("Claude wants to use %s:\n%s", name, json)
end

-- What the idea's run changed so far, as diff lines for V in its questions
-- (delta_view): its own section against that section in the snapshot taken
-- when the run started (other sections that changed meanwhile, another run's
-- report or my typing there, left out; <leader>ad shows the whole note), with
-- @@ line numbers of the whole note, then its edits in other sections of the
-- note (my own H2s, target_section), then each Edit,
-- MultiEdit and Write to other files from the run's tool calls (on_event), so
-- a commit in between doesn't hide them. Edits made with Bash (sed, scripts)
-- don't show. nil when nothing changed. max_write: at most that many lines
-- of a file Written whole (the saved diffs for <leader>ag)
local function run_changes(idea, max_write)
  local out = {}
  -- shift: rows above the diffed text in the old and new file, added to the
  -- hunk headers so they show the file's line numbers
  local function add(header, before, after, shift)
    local d = vim.diff(before, after, { result_type = "unified", ctxlen = 3 })
    if d ~= "" then
      vim.list_extend(out, { "--- " .. header, "+++ " .. header })
      for _, l in ipairs(vim.split(vim.trim(d), "\n", { plain = true })) do
        if shift then
          l = l:gsub("^@@ %-(%d+)(,?%d*) %+(%d+)(,?%d*) @@", function(a, b, c, e)
            return string.format("@@ -%d%s +%d%s @@", a + shift[1], b, c + shift[2], e)
          end)
        end
        table.insert(out, l)
      end
      table.insert(out, "")
    end
  end
  local function text(s)
    s = s or ""
    return s:sub(-1) == "\n" and s or s .. "\n"
  end
  local snap = idea.snapshot
  local sec = snap and snap.first and idea_section(idea)
  if sec then
    add(
      vim.fn.fnamemodify(idea.note, ":~"),
      text(table.concat(vim.list_slice(snap.lines, snap.first + 1, snap.last + 1), "\n")),
      text(table.concat(lines_of(idea.buf, sec.head, sec.last + 1), "\n")),
      { snap.first, sec.head }
    )
  end
  for _, e in ipairs(idea.edits or {}) do
    local input = e.input or {}
    -- label: an edit in another section of the note (handlers.edit)
    local path = e.label or vim.fn.fnamemodify(input.file_path or "?", ":~")
    if e.name == "Write" then
      local content = input.content or ""
      if max_write then
        local all = vim.split((content:gsub("\n$", "")), "\n", { plain = true })
        if #all > max_write then
          content = table.concat(vim.list_slice(all, 1, max_write), "\n")
            .. string.format("\n… %d more lines not saved", #all - max_write)
        end
      end
      add(path .. " (written whole)", "", text(content))
    elseif e.name == "MultiEdit" then
      for _, m in ipairs(input.edits or {}) do
        add(path, text(m.old_string), text(m.new_string))
      end
    else
      add(path, text(input.old_string), text(input.new_string))
    end
  end
  return #out > 0 and out or nil
end

-- Each run's run_changes, saved when it ends so <leader>ag shows it later,
-- after a restart too: one file per run, named by when it started, in a
-- folder per session (it stays when the heading is renamed or archived).
-- Files older than saved.keep_days go at startup (saved.prune_run_diffs)
-- (in saved, declared above remove_request)

function saved.save_run_diff(idea)
  local snap = idea.snapshot
  if not (snap and idea.session) then
    return
  end
  local ok, out = pcall(run_changes, idea, saved.max_write)
  if not (ok and out) then
    return
  end
  local dir = saved.dir .. "/" .. idea.session
  vim.fn.mkdir(dir, "p")
  vim.fn.writefile(out, string.format("%s/%s.diff", dir, os.date(saved.name_format, snap.at)))
end

-- A question waiting for my answer, written here when it arrives and taken
-- out when I answer it or the idea's next run starts, so it outlives Neovim
-- (quit, crash, kitty window closed): after a reload restore_status brings
-- it back as a timed-out question, <leader>aq asks it and the answer starts
-- the next run (2026-12-15, before this it was in memory only and after a
-- restart <leader>aq showed the last answer, the question was lost)
saved.questions_file = vim.fn.stdpath("state") .. "/claude-ideas-questions.json"

-- session -> { questions, asked, at }, read fresh: another Neovim writes it too
function saved.questions()
  local ok, data = pcall(function()
    return vim.json.decode(table.concat(vim.fn.readfile(saved.questions_file), "\n"))
  end)
  return ok and type(data) == "table" and data or {}
end

function saved.set_question(session, q)
  if not session then
    return
  end
  local all = saved.questions()
  if all[session] == nil and q == nil then
    return
  end
  all[session] = q
  -- one whose section is gone would stay forever
  for s, old in pairs(all) do
    if type(old) ~= "table" or (tonumber(old.at) or 0) < os.time() - saved.keep_days * 86400 then
      all[s] = nil
    end
  end
  if next(all) == nil then
    pcall(vim.uv.fs_unlink, saved.questions_file)
  else
    pcall(vim.fn.writefile, { vim.json.encode(all) }, saved.questions_file)
  end
end

function saved.prune_run_diffs()
  if not vim.uv.fs_stat(saved.dir) then
    return
  end
  local cutoff = os.time() - saved.keep_days * 86400
  for session, kind in vim.fs.dir(saved.dir) do
    if kind == "directory" then
      local dir = saved.dir .. "/" .. session
      for name in vim.fs.dir(dir) do
        local stat = vim.uv.fs_stat(dir .. "/" .. name)
        if stat and stat.mtime.sec < cutoff then
          os.remove(dir .. "/" .. name)
        end
      end
      pcall(vim.uv.fs_rmdir, dir) -- only goes when it's empty
    end
  end
end

-- What I already have on screen doesn't open again by itself when its box
-- closes: a question (req) or an idea's answer leaves the queue. Read or
-- answered with K, <leader>aq or <leader>af during the quiet wait it still
-- popped up up to 10 s later, also after I had replied (2026-12-23)
function saved.unqueue(idea, req)
  for i = #queue, 1, -1 do
    local item = queue[i]
    if req and item.req == req or not req and item.idea == idea then
      table.remove(queue, i)
    end
  end
end

-- The K box and the <leader>af float show the idea's answer and its waiting
-- questions: none of them opens again (a question stays waiting, on its
-- heading and in <leader>aq) and lualine stops showing the answer as done
function saved.saw(idea)
  saved.unqueue(idea)
  for _, req in ipairs(idea_requests(idea)) do
    saved.unqueue(idea, req)
  end
  if idea.last and not idea.last.seen then
    idea.last.seen = true
    publish()
  end
end

-- auto = it opened by itself, its first box ignores keys for half a second.
-- on_cancel: called when I close a question box without answering (dispatch)
local function open_request(req, auto, on_cancel)
  local idea = req.idea
  box_idea = idea
  saved.unqueue(idea, req)
  local on_goto = function()
    goto_idea(idea)
  end
  if req.kind == "permission" then
    choose({
      title = "Permission",
      idea = idea,
      asked = idea.asked,
      text = describe_permission(req.params),
      -- a command, not Markdown: its backticks and ** stay as they are
      plain = true,
      options = {
        { label = "Allow", description = "Run it this once" },
        { label = "Deny", description = "Claude gets told you said no" },
      },
      custom = "Deny and tell Claude why…",
      custom_hint = "deny why",
      on_goto = on_goto,
      guard = auto,
    }, function(answer)
      if not answer then
        return
      end
      if answer.label == "Allow" then
        req.respond({ allow = true })
      else
        req.respond({
          allow = false,
          message = answer.custom and ("The user denied this: " .. answer.custom) or nil,
        })
      end
      remove_request(req)
    end)
    return
  end

  local questions = req.params.questions or {}
  local answers = {}
  local function ask(i)
    if i > #questions then
      remove_request(req)
      if not req.expired then
        req.respond(answers)
        return
      end
      -- its run is gone: the answer goes as a follow-up, the new run sees
      -- the timed-out question in its transcript, so the header is enough
      local parts = {}
      for _, q in ipairs(questions) do
        if answers[q.question] then
          table.insert(parts, string.format("%s: %s", q.header or q.question, answers[q.question]))
        end
      end
      reply_to(idea, "my answer to your question that timed out, " .. table.concat(parts, "; "))
      return
    end
    local q = questions[i]
    local title = "Question"
    if #questions > 1 then
      title = string.format("%s (%d/%d)", title, i, #questions)
    end
    if req.expired then
      title = title .. " · run ended, answer starts a new one"
    end
    choose({
      title = title,
      idea = idea,
      asked = idea.asked,
      text = q.question,
      options = q.options or {},
      multi = q.multiSelect,
      custom = "Type my own answer…",
      on_goto = on_goto,
      preview = function()
        return run_changes(idea)
      end,
      guard = auto and i == 1,
    }, function(answer)
      if not answer then
        if on_cancel then
          on_cancel()
        end
        return -- stays waiting, <leader>aq asks again from the first question
      end
      answers[q.question] = answer.custom or answer.label or table.concat(answer.labels, ", ")
      ask(i + 1)
    end)
  end
  ask(1)
end

-- With no question waiting it shows Claude's last answer again (M.result),
-- so I can still reply in the box with R after closing it
-- A question from another day's note counts too, also when I haven't opened
-- that note since Neovim started (saved.load_questions)
function M.answer()
  acknowledge()
  saved.load_questions()
  if #requests == 0 then
    M.result()
  elseif #requests == 1 then
    open_request(requests[1])
  else
    vim.ui.select(requests, {
      prompt = "Claude questions waiting",
      format_item = function(r)
        return string.format("%s · %s", r.idea.title, r.kind == "permission" and "permission" or "question")
      end,
    }, function(req)
      if req then
        open_request(req)
      end
    end)
  end
end

local function show_result(idea, auto)
  box_idea = idea
  -- this answer is on screen now: a copy still queued (its run ended during
  -- the quiet wait and I opened it with <leader>aq) would open again on close
  saved.unqueue(idea)
  local last = idea.last
  -- the heading goes on the box's first lines, the title only says how it ended
  show_text({
    title = string.format(
      "%s %s",
      last.failed and "Failed" or last.pending and "Pending" or "Done",
      os.date("%H:%M", last.at)
    ),
    idea = idea,
    asked = last.asked,
    text = last.text,
    guard = auto,
    on_goto = function()
      goto_idea(idea)
    end,
    -- r: answer it in place, the reply goes to that idea as an @cl; line
    on_reply = function()
      -- the question it ended with, the "Result:" line left out
      local paragraphs = vim.split(vim.trim((last.text:gsub("\n%**Result:%**[^\n]*%s*$", ""))), "\n%s*\n")
      write_answer(idea.title, vim.trim(paragraphs[#paragraphs] or ""), function(text)
        if text then
          reply_to(idea, text)
        end
      end, "cancels")
    end,
    keys = {
      {
        "N",
        "new linked",
        -- N: a new idea linking this one as context, <leader>aN from its H2
        function()
          if goto_idea(idea) then
            M.new_linked()
          end
        end,
      },
      -- H: hand it off, like <leader>aH from its H2
      {
        "H",
        "handoff",
        function()
          if goto_idea(idea) then
            M.new_linked({ handoff = true })
          end
        end,
      },
      -- D: a pending answer marked done, like D in the K box (what's
      -- still left listed first, D again marks it done anyway)
      last.pending and {
        "D",
        "done",
        function()
          saved.done_key(idea, "Marked done with `D`")
        end,
        check = function()
          return saved.done_check(idea)
        end,
      } or nil,
    },
    done_mark = last.pending,
    -- lualine stops showing it as done once I closed the box
    on_close = function()
      last.seen = true
      publish()
    end,
  })
end

local function start_quiet(idea)
  quiet_until = vim.uv.hrtime() / 1e6 + QUIET_MS
  quiet_idea = idea
  quiet_timer = quiet_timer or vim.uv.new_timer()
  quiet_timer:stop()
  quiet_timer:start(QUIET_MS, 0, vim.schedule_wrap(function()
    -- the loop clock can run a hair behind hrtime: the wait is over now
    quiet_until, quiet_idea = 0, nil
    if #queue > 0 then
      show_next()
    end
  end))
end

-- A box opens by itself only in plain normal mode with no other box, picker
-- or input focused, so it never lands in the middle of typing, and not
-- during the quiet wait. Returns the queue index of the first one that can
local function next_showable()
  if #queue == 0 or flash_jumping then
    return nil
  end
  if box_win and api.nvim_win_is_valid(box_win) then
    return nil
  end
  local mode = api.nvim_get_mode()
  if mode.mode ~= "n" or mode.blocking or api.nvim_win_get_config(0).relative ~= "" then
    return nil
  end
  if vim.uv.hrtime() / 1e6 >= quiet_until then
    return 1
  end
  for i, item in ipairs(queue) do
    if quiet_idea and (item.idea or item.req.idea) == quiet_idea then
      return i
    end
  end
end

show_next = function()
  while true do
    local i = next_showable()
    if not i then
      return
    end
    local item = table.remove(queue, i)
    if item.req then
      -- skip one already answered with <leader>aq or ended with its run
      if vim.tbl_contains(requests, item.req) then
        open_request(item.req, true)
      end
    else
      show_result(item.idea, true)
    end
  end
end

local function enqueue(item)
  table.insert(queue, item)
  show_next()
end

-- After a restart Neovim no longer has an idea's last answer (idea.last):
-- its last message from the transcript instead, nil when it has none
function saved.load_last(idea)
  if idea.last then
    return idea.last
  end
  local transcript = require("config.modules.claude_transcript")
  local path = transcript.path(idea.session)
  local state = path and transcript.new(path)
  if not state then
    return nil
  end
  transcript.update(state)
  for i = #state.items, 1, -1 do
    if state.items[i].kind == "claude" then
      idea.last = {
        text = state.items[i].text,
        at = idea.finished or vim.fn.getftime(path),
        pending = idea.status == "pending",
        failed = idea.status == "error",
        -- an old answer I'm opening now, not a new one for lualine
        seen = true,
      }
      return idea.last
    end
  end
end

-- Claude's last answer again, for the idea under the cursor or the newest one.
-- After a restart Neovim no longer has it, the idea under the cursor gets its
-- last message from the transcript (the newest one is only from this Neovim)
function M.result()
  acknowledge()
  local buf = api.nvim_get_current_buf()
  local sec = vim.bo[buf].filetype == "markdown" and section_at_cursor(buf)
  if sec and sec.meta and sec.meta.session then
    saved.load_last(M._idea_for(buf, sec))
  end
  local pick
  for _, idea in pairs(ideas) do
    if idea.last then
      if sec and idea.buf == buf and head_row(idea) == sec.head then
        pick = idea
        break
      end
      if not pick or idea.last.at > pick.last.at then
        pick = idea
      end
    end
  end
  if pick then
    show_result(pick)
  else
    vim.notify("No Claude answer yet", vim.log.levels.INFO, { title = "Claude" })
  end
end

-- ─── note edits from Claude ────────────────────────────────────────────────

local function numbered(buf, first, last)
  local out = {}
  for i, line in ipairs(lines_of(buf, first, last + 1)) do
    table.insert(out, string.format("%d: %s", first + i, line))
  end
  return table.concat(out, "\n")
end

-- After deleting rows at row, keep a single blank line there
local function squeeze_blank(buf, row)
  local function is_blank(r)
    local line = line_at(buf, r)
    return r >= 0 and line ~= nil and blank(line)
  end
  local first, last = row, row - 1
  while is_blank(first - 1) do
    first = first - 1
  end
  while is_blank(last + 1) do
    last = last + 1
  end
  if last > first then
    api.nvim_buf_set_lines(buf, first + 1, last + 1, false, {})
  end
end

-- Insert lines after the last non-blank line of first..last (or after the
-- row before first), with blank lines around them
local function insert_after_text(buf, first, last, new)
  local row = last
  while row >= first and blank(line_at(buf, row)) do
    row = row - 1
  end
  local insert = {}
  if not blank(line_at(buf, row)) then
    table.insert(insert, "")
  end
  vim.list_extend(insert, new)
  local next_line = line_at(buf, row + 1)
  if next_line ~= nil and not blank(next_line) then
    table.insert(insert, "")
  end
  api.nvim_buf_set_lines(buf, row + 1, row + 1, false, insert)
end

local function split_text(text)
  local new = vim.split(text, "\n", { plain = true })
  while #new > 0 and blank(new[#new]) do
    table.remove(new)
  end
  return new
end

local handlers = {}

function handlers.read(idea, params)
  local sec = assert(idea_section(idea), "Your heading is gone from the note")
  if params.whole_note then
    return "Whole note (you can change your own section and the user's own H2s, the ones with no hidden claude line):\n"
      .. numbered(idea.buf, 0, api.nvim_buf_line_count(idea.buf) - 1)
  end
  local head = numbered(idea.buf, sec.head, sec.head)
  if sec.body_last < sec.body_first then
    return head .. "\n(the section is empty)"
  end
  return head .. "\n" .. numbered(idea.buf, sec.body_first, sec.body_last)
end

-- The first H3 (or deeper) of the section's body, outside code blocks: the
-- newest one Claude wrote, they run newest first
local function first_subheading(buf, sec)
  local fence = false
  for i, line in ipairs(lines_of(buf, sec.body_first, sec.body_last + 1)) do
    if line:match("^%s*```") or line:match("^%s*~~~") then
      fence = not fence
    elseif not fence and line:match("^###+%s") then
      return sec.body_first + i - 1
    end
  end
end

-- edit and append share target_section, in a do block: the file is at Lua's
-- limit of 200 top level locals
do
  -- The section an edit or append goes to: its own, or the plain H2 named
  -- in params.section. Plain means no hidden claude line, so no agent owns
  -- it: my own text, like the guide I wrote for a livestream. On 2026-12-13
  -- the Justin deck idea couldn't put the multicursor code block in
  -- "## Neovim 0.13 with Justin guide" and handed it to me to paste. Other
  -- ideas' sections stay off limits, their run may be writing there and its
  -- next report would land in a section that changed under it. Returns the
  -- section and its title when it's another one
  local function target_section(idea, params)
    local own = assert(idea_section(idea), "Your heading is gone from the note")
    local title = vim.trim((params.section or ""):gsub("^#+%s*", ""))
    if title == "" or title == own.title then
      return own
    end
    local row
    for _, h in ipairs(headings(idea.buf)) do
      if h.level == 2 and h.title == title then
        assert(not row, "Two headings are called ## " .. title .. ", I can't tell which one")
        row = h.row
      end
    end
    assert(row, "There's no ## " .. title .. " in the note, read_note with whole_note=true shows the headings")
    assert(not skip_titles[title], "## " .. title .. " is off limits")
    local sec = section(idea.buf, row)
    assert(not moves.unstarted(sec), "## " .. title .. " is an idea that hasn't started yet")
    assert(
      not sec.meta_row,
      "## " .. title .. " is another idea's section, its own Claude writes there. Tell the user what to change instead"
    )
    return sec, title
  end

  -- for V in its questions and <leader>ag (run_changes), like its file edits
  local function remember(idea, title, old, new)
    idea.edits = idea.edits or {}
    table.insert(idea.edits, {
      name = "Edit",
      label = vim.fn.fnamemodify(idea.note, ":~") .. " (## " .. title .. ")",
      input = { old_string = old, new_string = new },
    })
  end

  function handlers.edit(idea, params)
    local old, new = params.old_string or "", params.new_string or ""
    assert(old ~= "", "old_string is empty, use append_to_note_section to add text")
    local sec, other = target_section(idea, params)
    -- In my own H2s a request line can go: the agent answers it with new
    -- text there, so the request isn't needed anymore (2026-12-13). It
    -- deletes the whole bullet, its continuation lines too. It can't write
    -- one, so a request line in new_string is refused. In its own section
    -- they stay, Neovim moves them to the log when the run ends
    for line in ((other and new or old) .. "\n"):gmatch("(.-)\n") do
      assert(
        not is_prompt(line),
        other and "new_string has an @claude line, write the text without the marker"
          or "old_string includes an @claude line, edit around it"
      )
    end
    local lines = lines_of(idea.buf, sec.body_first, sec.body_last + 1)
    local text = table.concat(lines, "\n")
    local s, e = text:find(old, 1, true)
    assert(s, "old_string was not found in the section, read_note shows it as it is now")
    assert(not text:find(old, e + 1, true), "old_string appears more than once, include more context")
    -- 1-based byte offset in text -> 0-based row and column in the buffer
    local function pos(offset)
      local acc = 0
      for i, l in ipairs(lines) do
        if offset <= acc + #l + 1 then
          return sec.body_first + i - 1, offset - acc - 1
        end
        acc = acc + #l + 1
      end
    end
    local srow, scol = pos(s)
    local erow, ecol = pos(e + 1)
    api.nvim_buf_set_text(idea.buf, srow, scol, erow, ecol, vim.split(new, "\n", { plain = true }))
    if other then
      remember(idea, other, old, new)
      return "Edited ## " .. other
    end
    return "Edited the note"
  end

  -- Text that starts with a heading goes above the section's first H3, so the
  -- newest report is on top under my own text and @claude lines; anything else
  -- goes at the end of the body. In another section it always goes at the end,
  -- its H3s are my own (the guide's run in show order)
  function handlers.append(idea, params)
    local new = split_text(params.text or "")
    while #new > 0 and blank(new[1]) do
      table.remove(new, 1)
    end
    assert(#new > 0, "text is empty")
    local sec, other = target_section(idea, params)
    if other then
      for _, line in ipairs(new) do
        assert(not is_prompt(line), "text has an @claude line, write it without the marker")
      end
      insert_after_text(idea.buf, sec.body_first, sec.body_last, new)
      remember(idea, other, "", table.concat(new, "\n"))
      return "Added to the end of ## " .. other
    end
    local row = new[1]:match("^###+%s") and first_subheading(idea.buf, sec)
    if row then
      local insert = vim.list_extend(vim.deepcopy(new), { "" })
      if row > 0 and not blank(line_at(idea.buf, row - 1)) then
        table.insert(insert, 1, "")
      end
      api.nvim_buf_set_lines(idea.buf, row, row, false, insert)
      return "Added to the note, above the section's newest heading (line " .. (row + 1) .. ")"
    end
    insert_after_text(idea.buf, sec.body_first, sec.body_last, new)
    return "Added to the note"
  end
end

-- Only the text after "## " changes, so the head extmark stays on the line
function handlers.rename(idea, params)
  local title = vim.trim(params.title or ""):gsub("^#+%s*", "")
  assert(title ~= "" and not title:find("\n"), "title must be one line of text")
  assert(not skip_titles[title], '"' .. title .. '" is reserved')
  local sec = assert(idea_section(idea), "Your heading is gone from the note")
  for _, h in ipairs(headings(idea.buf)) do
    assert(h.row == sec.head or h.title ~= title, "Another heading in the note is already called " .. title)
  end
  local line = line_at(idea.buf, sec.head)
  api.nvim_buf_set_text(idea.buf, sec.head, #line:match("^##%s+"), sec.head, #line, { title })
  idea.title = title
  render(idea)
  -- links to the placeholder (the "### Handoff" <leader>aH leaves in the old
  -- idea) follow the name Claude gave it
  if vim.startswith(sec.title, new_title) then
    local path = api.nvim_buf_get_name(idea.buf)
    pcall(moves.relink, path, path, sec.title, title)
  end
  return "Renamed the heading to: ## " .. title
end

-- Claude's edits to a note (its section, the log at the end of a run) are
-- written right after: auto-save only saves the note in the window I'm in, on
-- TextChanged in Normal mode, so while I was in another note or a picker
-- (<leader>ah) the note stayed [+] with Claude's text in it (2026-12-06).
-- Not while I'm typing or selecting in that note: auto-save writes it when
-- I leave Insert or Visual. 300 ms after the last edit, so a burst of edits
-- runs the formatter once. In saved, the file is at Lua's 200 locals limit
do
  local save_timers = {}
  function saved.claude_edits(buf)
    if save_timers[buf] then
      save_timers[buf]:stop()
    else
      save_timers[buf] = vim.uv.new_timer()
    end
    save_timers[buf]:start(
      300,
      0,
      vim.schedule_wrap(function()
        save_timers[buf]:close()
        save_timers[buf] = nil
        if not (api.nvim_buf_is_valid(buf) and api.nvim_buf_is_loaded(buf) and vim.bo[buf].modified) then
          return
        end
        if buf == api.nvim_get_current_buf() and vim.fn.mode() ~= "n" then
          return
        end
        api.nvim_buf_call(buf, function()
          vim.cmd("silent! update")
        end)
      end)
    )
  end
end

local function on_request(client, line)
  local function respond(result, err)
    if client:is_closing() then
      return
    end
    client:write(vim.json.encode({ result = result, error = err }) .. "\n", function()
      client:close()
    end)
  end
  local ok, req = pcall(vim.json.decode, line)
  local idea = ok and ideas[req.idea]
  if not idea then
    return respond(nil, "This Claude run is not connected to an open note")
  end
  if req.method == "ask" or req.method == "permission" then
    local entry = { idea = idea, kind = req.method, params = req.params or {}, respond = respond }
    table.insert(requests, entry)
    if req.method == "ask" then
      saved.set_question(idea.session, { questions = entry.params.questions or {}, asked = idea.asked, at = os.time() })
    end
    render(idea)
    publish()
    enqueue({ req = entry })
    return
  end
  local handler = handlers[req.method]
  if not handler then
    return respond(nil, "Unknown method " .. tostring(req.method))
  end
  local checked = req.method == "edit" or req.method == "append" or req.method == "rename"
  local old = checked and api.nvim_buf_get_lines(idea.buf, 0, -1, false)
  -- each edit, append or rename is one undo step of its own, and u skips it
  -- (agent_undo.lua)
  local good, result = pcall(function()
    if not checked then
      return handler(idea, req.params or {})
    end
    return require("config.modules.agent_undo").wrap(idea.buf, function()
      return handler(idea, req.params or {})
    end)
  end)
  if good and checked then
    -- Harper's warnings on the lines that changed go back with the answer,
    -- so Claude fixes its own mistakes before it finishes
    local new = api.nvim_buf_get_lines(idea.buf, 0, -1, false)
    local top, bottom = 0, 0
    while top < #old and top < #new and old[top + 1] == new[top + 1] do
      top = top + 1
    end
    while bottom < #old - top and bottom < #new - top and old[#old - bottom] == new[#new - bottom] do
      bottom = bottom + 1
    end
    require("config.modules.harper").report(idea.buf, top, #new - bottom - 1, function(lines)
      -- after Harper read the lines, a save can format them
      saved.claude_edits(idea.buf)
      if not lines then
        respond(result)
      elseif #lines == 0 then
        respond(result .. "\nHarper: no warnings on the lines you changed")
      else
        respond(
          result
            .. "\nHarper warnings on the lines you changed, fix them (or tell the user if Harper is wrong):\n"
            .. table.concat(lines, "\n")
        )
      end
    end)
  elseif good then
    respond(result)
  else
    respond(nil, tostring(result):gsub("^.-:%d+: ", ""))
  end
end

local function start_server()
  if server then
    return true
  end
  -- macOS caps socket paths at 104 bytes, so not under stdpath("run")
  local dir = "/tmp/claude-ideas-" .. vim.uv.getuid()
  vim.fn.mkdir(dir, "p", "0700")
  server_path = string.format("%s/nvim-%d.sock", dir, vim.fn.getpid())
  pcall(vim.uv.fs_unlink, server_path)
  server = vim.uv.new_pipe(false)
  local ok, err = server:bind(server_path)
  if not ok then
    vim.notify("Claude ideas: socket failed: " .. tostring(err), vim.log.levels.ERROR)
    server = nil
    return false
  end
  server:listen(16, function()
    local client = vim.uv.new_pipe(false)
    server:accept(client)
    local data = ""
    client:read_start(function(_, chunk)
      if not chunk then
        return
      end
      data = data .. chunk
      local line = data:match("^(.-)\n")
      if line then
        client:read_stop()
        vim.schedule(function()
          on_request(client, line)
        end)
      end
    end)
  end)
  return true
end

-- ─── running Claude ────────────────────────────────────────────────────────

-- A placeholder heading no other heading of the note has
local function unique_new_title(buf)
  local taken = {}
  for _, h in ipairs(headings(buf)) do
    taken[h.title] = true
  end
  local title, n = new_title, 1
  while taken[title] do
    n = n + 1
    title = new_title .. " " .. n
  end
  return title
end

-- <leader>aH names the new idea itself, the old title with the next part
-- ("X" -> "X (part 2)", "X (part 2)" -> "X (part 3)"), one no other heading
-- of the note has. Claude named it after its first request, so the
-- continuation of a deck came as "Remove leftover cl tags from the guide"
-- and I couldn't tell which idea it was (2026-12-13)
function moves.part_title(buf, old)
  local taken = {}
  for _, h in ipairs(headings(buf)) do
    taken[h.title] = true
  end
  local base, n = old:match("^(.-)%s*%(part (%d+)%)$")
  base, n = base or old, tonumber(n) or 1
  local title
  repeat
    n = n + 1
    title = string.format("%s (part %d)", base, n)
  until not taken[title]
  return title
end

-- A heading that hasn't started its idea yet: a "New idea" placeholder, or
-- a handed-off "(part N)" with no hidden claude line. Its first run is a new
-- conversation, no picker
function moves.unstarted(sec)
  return vim.startswith(sec.title, new_title) or (not sec.meta and sec.title:match("%(part %d+%)$") ~= nil)
end

-- Copies of the images a prompt shows, in one folder Claude may read
-- (--add-dir), AVIF and HEIC converted to PNG since Claude doesn't read those
local image_dir = vim.fn.stdpath("cache") .. "/claude-ideas-images"

local function readable_image(path)
  local stat = vim.uv.fs_stat(path)
  if not stat then
    return nil
  end
  vim.fn.mkdir(image_dir, "p")
  local name = vim.fn.fnamemodify(path, ":t:r") .. "-" .. stat.mtime.sec
  local ext = vim.fn.fnamemodify(path, ":e"):lower()
  local convert = ext == "avif" or ext == "heic" or ext == "heif"
  local out = string.format("%s/%s.%s", image_dir, name, convert and "png" or ext)
  if not vim.uv.fs_stat(out) then
    if convert then
      vim.fn.system({ "sips", "-s", "format", "png", path, "--out", out })
      if vim.v.shell_error ~= 0 then
        return nil
      end
    elseif not vim.uv.fs_copyfile(path, out) then
      return nil
    end
  end
  return out
end

-- The images linked in lines, ![alt](path) or ![[path]], paths relative to
-- the note; at most 5
local function prompt_images(note, lines)
  local dir, out, seen = vim.fs.dirname(note), {}, {}
  local function add(target)
    target = vim.trim(target):gsub("^<(.*)>$", "%1")
    if #out >= 5 or target:match("^%a+://") then
      return
    end
    local path = target:match("^[/~]") and vim.fn.expand(target) or (dir .. "/" .. target)
    path = vim.fs.normalize(path)
    if not seen[path] then
      seen[path] = true
      local image = readable_image(path)
      if image then
        table.insert(out, image)
      end
    end
  end
  for _, line in ipairs(lines) do
    for target in line:gmatch("!%[[^%]]*%]%(([^)]+)%)") do
      add(target)
    end
    for target in line:gmatch("!%[%[([^%]|]+)") do
      add(target)
    end
  end
  return out
end

-- The sections a request links to as context, [[note#Heading]] (what
-- <leader>aN puts under a new idea's request): a line for the run's prompt
-- with the file each is in and, when it's an idea, its conversation's
-- transcript, and the folders Claude needs to read them (--add-dir). The
-- note with the link's name first; when the heading isn't there (the idea
-- was archived or moved to another day) any note under the notes root with
-- that H2 (or H3: <leader>aN links a news radar story's H3). Images
-- (![[...]]) and links to a whole note are left out. In
-- sent: the module is at Lua's limit of 200 locals
function sent.links(note, lines)
  local root = vim.fs.root(note, ".git") or vim.fs.dirname(note)
  local function lines_from(file)
    local path = vim.uv.fs_realpath(file)
    for _, buf in ipairs(api.nvim_list_bufs()) do
      if api.nvim_buf_is_loaded(buf) and vim.uv.fs_realpath(api.nvim_buf_get_name(buf)) == path then
        return lines_of(buf, 0, -1)
      end
    end
    return vim.fn.readfile(file)
  end
  local out, seen = {}, {}
  for _, line in ipairs(lines) do
    for bang, target in line:gmatch("(!?)%[%[([^%]|]+)") do
      local stem, title = target:match("^%s*(.-)%s*#%s*(.-)%s*$")
      local link = "[[" .. target .. "]]"
      if bang == "" and stem and title ~= "" and not seen[link] then
        seen[link] = true
        local files = vim
          .system({
            "rg",
            "--files-with-matches",
            "--no-ignore",
            "--glob",
            "*.md",
            "-x",
            "-F",
            "-e",
            "## " .. title,
            "-e",
            "### " .. title,
            root,
          }, {
            text = true,
          })
          :wait().stdout or ""
        local found = {}
        for file in files:gmatch("[^\n]+") do
          local first = vim.fn.fnamemodify(file, ":t:r") == stem
          table.insert(found, first and 1 or #found + 1, file)
        end
        local file, session = found[1], nil
        if file then
          local note_text = lines_from(file)
          for row, text in ipairs(note_text) do
            if text:match("^###?%s+(.-)%s*$") == title then
              local next_row = row + 1
              while note_text[next_row] and blank(note_text[next_row]) do
                next_row = next_row + 1
              end
              local meta_text = note_text[next_row] and note_text[next_row]:match(meta_pattern)
              session = meta_text and parse_meta(meta_text).session
              break
            end
          end
        end
        local entry = { dirs = {} }
        if not file then
          entry.text = "Linked: " .. link .. " (no note under " .. root .. " has that heading)"
        elseif vim.uv.fs_realpath(file) == vim.uv.fs_realpath(note) then
          entry.text = "Linked: " .. link .. " is a section of your note: read_note with whole_note=true"
        else
          entry.text = "Linked: " .. link .. " is in " .. file
          table.insert(entry.dirs, vim.fs.dirname(file))
        end
        local path = session and require("config.modules.claude_transcript").path(session)
        if path then
          entry.text = entry.text .. ", its conversation's transcript: " .. path
          table.insert(entry.dirs, vim.fs.dirname(path))
        end
        table.insert(out, entry)
      end
    end
  end
  return out
end

local function system_prompt(idea)
  local naming = ""
  if vim.startswith(idea.title, new_title) then
    naming = "\n- Your heading is a placeholder. Before anything else, rename it with"
      .. " mcp__ideas__rename_section_heading to a short title the user can search for later:"
      .. " 8 to 14 words, descriptive enough to recognize later, the subject first,"
      .. " the words they would search for, no date, not 'New idea'."
  end
  local text = table.concat({
    string.format(
      'You were summoned from the user\'s daily note in Neovim. You own the section "## %s" of %s.',
      idea.title,
      idea.note
    ),
    'The user writes instructions there as lines starting with "@claude:" or "@cl;", also as a list item'
      .. ' like "- @cl; ..." (all of these are @claude lines). Each run lists the ones to do now,'
      .. " where one sits in the note is part of what it's about."
      .. " Do only those: other @claude lines you see are still being written and come in a later run.",
    "- The note is open in the user's editor while you work. Never use Read, Edit or Write on that file:"
      .. " use mcp__ideas__read_note, mcp__ideas__edit_note_section and mcp__ideas__append_to_note_section."
      .. " Change your own section, or one of the user's own H2s (no hidden '<!-- claude ... -->' line,"
      .. " like a guide) when a request asks for it: pass its heading as section to those two tools."
      .. " There, when you answer an @claude line in place, delete its whole bullet (the line and"
      .. " the lines under it) with edit_note_section and put your text where it was."
      .. " Say in your final message which H2 you changed. Never change another idea's section,"
      .. " a hidden '<!-- claude ... -->' line, the '### Claude log', or an @claude line in your own"
      .. " section (Neovim moves those to the log when you finish)."
      .. " Never write an @claude: or @cl; line yourself, not even as an example: show the request's"
      .. " text without the marker."
      .. " Rename its heading only when the user asks, with mcp__ideas__rename_section_heading."
      .. naming,
    "- Your work folder is "
      .. idea.cwd
      .. ". When an instruction is about files there, work on those files; the note is where the user steers you.",
    "- To ask the user anything, call mcp__ideas__ask_user and wait for the answer"
      .. " (AskUserQuestion is not available). Ask one question at a time. If it times out, the question"
      .. " stays open in Neovim and the user's answer comes as your next run: end with Result: Pending,"
      .. " no need to ask for a new @cl; line.",
    "- Write an ask_user question so it's easy to follow: one short line saying what it's about, then"
      .. " the steps as - bullets, one action each, details nested two spaces under the step they belong"
      .. " to, and the question itself last on its own line. Put names the user types, taps or reads"
      .. " (buttons, menu items, settings, variables, files, commands, values) in `inline code`, and"
      .. " **bold** only the one thing not to miss. The box shows that Markdown in color.",
    "- Before you write or copy a draft, outline or script, restructure a section, or change code,"
      .. " ask the user what they want with mcp__ideas__ask_user first, one question at a time,"
      .. " even when the instruction looks clear. Small, clear fixes (like 'split this example in two') just get done.",
    "- The lines right after an @claude line, up to the first blank line, a --- line, the next @claude line or a heading"
      .. " (usually the rest of its bullet group: details, examples, images), and the code blocks right below them"
      .. " with the group of lines after each (only blank lines between), go with that request: read them in"
      .. " place with read_note. Where the line sits tells you what 'this' or 'the line above' means. Images"
      .. " listed with a prompt were copied where you can read them: look at them with Read.",
    "- A [[note#Heading]] wikilink in a request points to another section of the user's notes, usually"
      .. " another idea, as context for it: read that section first (the run lists where it is). When it"
      .. " lists the linked idea's conversation transcript (JSONL), search it with grep or jq for what the"
      .. " section doesn't say; don't read it whole, it can be huge.",
    "- Do the work yourself: read the code, files and images you need, build and change things in this"
      .. " conversation, which knows what the user already decided. Use a subagent (Agent tool) only for"
      .. " reading that's big and comes back small: transcripts (JSONL), logs, long git history, long"
      .. " command output, web research (web-fetch for pages). Pass model \"sonnet\" (web-fetch as it is)."
      .. " Never hand a subagent building, writing or changing files, and never run several agents at once,"
      .. " even when a skill suggests parallel agents: each starts with no context, rereads the same files"
      .. " and costs a lot. Give it a clear brief (the goal, where to look, what you already know, what to"
      .. " report back) and ask for a short report. Run it in the foreground (run_in_background false):"
      .. " this run ends with your reply and takes a background agent with it. Agents don't touch the note"
      .. " or ask the user: you write their findings in the note and ask the questions.",
    '- Never end your final message with a question or an offer ("Want me to...?"): if you need a decision'
      .. " or would offer more work, call mcp__ideas__ask_user before you finish and act on the answer.",
    "- Match the Markdown style of the user's note. When a quote or code block belongs to a bullet,"
      .. " indent it under that bullet so the list stays one list.",
    "- An email you draft goes in the note inside a ```txt code block (subject line first, one line per"
      .. " paragraph) so the user can copy it from Neovim, and you also copy that same text to the system"
      .. " clipboard with pbcopy.",
    "- Your H3s in the section run newest first: a new report starts with its ### heading in"
      .. " mcp__ideas__append_to_note_section, which puts it above the section's first H3 (the user's own"
      .. " text stays on top). Update an existing H3 in place with mcp__ideas__edit_note_section instead.",
    "- Every step left for the user to do (restart Neovim, reload or test something, record, send or"
      .. ' pick something) goes in your final message on its own line starting with "You: ", one step'
      .. " per line, so Neovim shows them in their own color. Only the user's steps, never what you did,"
      .. " and none when nothing is left for them.",
    '- End every final message (not the note) with one line:'
      .. ' "Result: <what you did, at most 12 words>".',
    '- When the request isn\'t finished, that line is "Result: Pending: <what\'s left, at most 12 words>",'
      .. " so its heading shows pending, not done. Not finished means anything is still left to happen:"
      .. " it is paused or blocked, it waits on something outside this run, work you started is still running"
      .. " when you reply (a render, a deploy, a background job), or the user still has to wait for a result or"
      .. " check one before it is done. The idea's goal counts, not just this step: a project whose end"
      .. " product isn't out yet stays pending, even when your part is finished (a video still to record,"
      .. " edit or upload, a draft still to send, a pick the user still has to make), with what's left"
      .. ' named, like "Result: Pending: you record it, then editing". Done means nothing is left to happen.',
  }, "\n")
  return text
end

local function session_exists(session)
  return vim.fn.glob(vim.fn.expand("~/.claude/projects") .. "/*/" .. session .. ".jsonl") ~= ""
end

-- Session ids of the Claude processes running right now (an interactive tab,
-- or a run of mine), from Claude Code's ~/.claude/sessions/<pid>.json
local function open_sessions()
  local open = {}
  for _, file in ipairs(vim.fn.glob(vim.fn.expand("~/.claude/sessions") .. "/*.json", false, true)) do
    local pid = tonumber(vim.fn.fnamemodify(file, ":t:r"))
    local ok, info = pcall(vim.json.decode, table.concat(vim.fn.readfile(file), "\n"))
    -- signal 0 only checks that the process is alive
    if pid and ok and type(info) == "table" and info.sessionId and vim.uv.kill(pid, 0) == 0 then
      open[info.sessionId] = pid
    end
  end
  return open
end

local function describe_tool(name, input)
  input = input or {}
  local short = name:gsub("^mcp__ideas__", "")
  if name == "Bash" then
    local cmd = (input.command or ""):gsub("%s+", " ")
    return "running " .. (#cmd > 30 and cmd:sub(1, 30) .. "…" or cmd)
  elseif input.file_path then
    return short:lower() .. " " .. vim.fn.fnamemodify(input.file_path, ":t")
  elseif short == "edit_note_section" or short == "append_to_note_section" then
    return "writing in the note"
  elseif short == "read_note" then
    return "reading the note"
  elseif short == "ask_user" or short == "permission_prompt" then
    return "asking you"
  end
  return short
end

local function on_event(idea, ev)
  if ev.type == "assistant" and ev.message and ev.message.content then
    for _, item in ipairs(ev.message.content) do
      if item.type == "tool_use" then
        idea.activity = describe_tool(item.name, item.input)
        render(idea)
        -- file edits for V in its questions (run_changes)
        if item.name == "Edit" or item.name == "MultiEdit" or item.name == "Write" then
          idea.edits = idea.edits or {}
          table.insert(idea.edits, { id = item.id, name = item.name, input = item.input })
        end
      end
    end
  elseif ev.type == "user" and ev.message and type(ev.message.content) == "table" then
    -- a denied or failed edit didn't change the file
    for _, item in ipairs(ev.message.content) do
      if item.type == "tool_result" and item.is_error then
        for i, e in ipairs(idea.edits or {}) do
          if e.id == item.tool_use_id then
            table.remove(idea.edits, i)
            break
          end
        end
      end
    end
  elseif ev.type == "result" then
    idea.result = ev.result
    idea.result_error = ev.is_error
  end
end

local dispatch

local function summary_of(result)
  local summary
  for line in (result or ""):gmatch("[^\n]+") do
    summary = line:match("^%**Result:%**%s*(.-)%s*$") or summary
  end
  if not summary then
    summary = vim.trim((result or ""):match("^[^\n]*") or "")
    if #summary > 80 then
      summary = summary:sub(1, 80) .. "…"
    end
  end
  return summary ~= "" and summary or "done"
end

-- A run that ends with "Result: Pending: ..." left the request unfinished
local function is_pending(summary)
  -- the colon too: a result that only starts with the word ("Pending ideas
  -- warning on ...") is a done run talking about pending things
  return summary:lower():match("^pending%s*:") ~= nil
end

-- What's left of a pending run: its "Pending: ..." result without the word
local function pending_why(summary)
  return is_pending(summary) and vim.trim((summary:gsub("^%a+%s*:", ""))) or nil
end

local function clear_inflight(idea)
  for _, p in ipairs(idea.inflight) do
    pcall(api.nvim_buf_del_extmark, idea.buf, ns_prompt, p.mark)
  end
  idea.inflight = {}
end

-- The Claude log newest first. Logs written before 2026-11-25 run oldest
-- first: the first time one is written to, its runs are put in reverse order
-- (a run is the entries up to the one with the "→ result"; follow-ups move
-- with their entry) and the hidden line gets log=newest, so it happens once
local function newest_first(idea, sec)
  if not (sec.meta_row and sec.meta) or sec.meta.log == "newest" then
    return
  end
  if sec.log_row then
    local top = sec.log_row + 1
    local rows = lines_of(idea.buf, top, sec.last + 1)
    local last = #rows
    while last > 0 and blank(rows[last]) do
      last = last - 1
    end
    local runs, run, item, own = {}, {}, nil, nil
    local function close_item()
      if item then
        table.insert(run, item)
        -- the entry's own lines, not its follow-ups' results
        if table.concat(item, " ", 1, own):find("→", 1, true) then
          table.insert(runs, run)
          run = {}
        end
      end
      item = nil
    end
    for i = 1, last do
      local line = rows[i]
      if line:match("^[-*+]%s") then
        close_item()
        item, own = { line }, 1
      elseif item and not blank(line) then
        table.insert(item, line)
        if own == #item - 1 and not sent.item(line) then
          own = #item
        end
      end
    end
    close_item()
    if #run > 0 then
      table.insert(runs, run)
    end
    if #runs > 1 then
      local out = { "" }
      for r = #runs, 1, -1 do
        for _, it in ipairs(runs[r]) do
          vim.list_extend(out, it)
        end
      end
      api.nvim_buf_set_lines(idea.buf, top, top + last, false, out)
    end
  end
  local meta_line = line_at(idea.buf, sec.meta_row)
  api.nvim_buf_set_lines(idea.buf, sec.meta_row, sec.meta_row + 1, false, {
    (meta_line:gsub("%s*%-%->%s*$", " log=newest -->")),
  })
end

-- The newest day line of the section's Claude log (the first, newest first)
-- and its row, and whether the log has any entries
function moves.log_day(buf, sec)
  if not sec.log_row then
    return nil, nil, false
  end
  local entries = false
  for row = sec.log_row + 1, sec.last do
    local line = line_at(buf, row)
    local day = moves.parse_day(line)
    if day then
      return day, row, true
    end
    entries = entries or line:match("^[-*+]%s") ~= nil
  end
  return nil, nil, entries
end

-- Row where a new run goes in the log: right under the heading and its blank
-- line (with the lines to put first when that blank line is missing)
function moves.log_top(buf, sec)
  local row = sec.log_row + 1
  if blank(line_at(buf, row) or "") then
    return row + 1, {}
  end
  return row, { "" }
end

-- The runs already in the log get the day they ran on when they don't have
-- one, before the idea moves to another day's note (that day is lost there)
function moves.date_log(buf, sec, day)
  local dated, _, entries = moves.log_day(buf, sec)
  if dated or not entries then
    return
  end
  local row, insert = moves.log_top(buf, sec)
  table.insert(insert, moves.day_line(day))
  api.nvim_buf_set_lines(buf, row, row, false, insert)
end

-- A run's entries at the top of the section's Claude log (the log turned
-- newest first if it isn't yet), under the day line of the day it ended (at)
function moves.log_entries(idea, entries, at)
  local sec = idea_section(idea)
  if not sec then
    return
  end
  newest_first(idea, sec)
  if #entries == 0 then
    return
  end
  sec = idea_section(idea)
  if sec.log_row then
    -- right under the heading and its blank line, no blank line between
    -- this run and the one below
    local row, insert = moves.log_top(idea.buf, sec)
    -- a run on another day than the newest one gets its day line; runs
    -- without one in another day's daily note ran on that day
    local today = os.date("%F", at)
    local day, day_row, any = moves.log_day(idea.buf, sec)
    local older
    if not day and any then
      day = moves.note_date(api.nvim_buf_get_name(idea.buf))
      older = day and day ~= today and moves.day_line(day) or nil
    end
    if day and day ~= today then
      table.insert(insert, moves.day_line(today))
    elseif day and day_row == row then
      -- today's runs go under today's line
      row = row + 1
    end
    vim.list_extend(insert, entries)
    if older then
      table.insert(insert, older)
    end
    local next_line = line_at(idea.buf, row)
    if next_line ~= nil and (blank(next_line) == false) and next_line:match("^#") then
      table.insert(insert, "")
    end
    api.nvim_buf_set_lines(idea.buf, row, row, false, insert)
  else
    local new = { log_heading, "" }
    vim.list_extend(new, entries)
    insert_after_text(idea.buf, sec.body_first, sec.last, new)
  end
end

-- Move the prompts that were sent to the Claude log, the newest run at the
-- top; a follow-up written in the log stays under the entry it answers
local function log_prompts(idea, summary)
  -- the rows to move are the prompts' own, even after a reload from disk
  sent.reanchor(idea)
  local body, replies, lost = {}, {}, {}
  for _, p in ipairs(idea.inflight) do
    local first, last = mark_range(idea.buf, ns_prompt, p.mark)
    if first then
      local done = { first = first, last = last, text = p.text, indent = p.indent }
      table.insert(p.follows and replies or body, done)
    else
      -- not in the note anymore: its text is logged, no rows are deleted
      table.insert(lost, { text = p.text, extra = {} })
    end
  end
  clear_inflight(idea)
  local function by_row(a, b)
    return a.first < b.first
  end
  table.sort(body, by_row)
  table.sort(replies, by_row)
  -- the lines that go with a prompt (its images and bullet group, up to the
  -- first blank line, a --- line, the next prompt or a heading) move with it,
  -- nested under its log entry, so they aren't left in the body by themselves
  local body_last = (idea_section(idea) or {}).body_last or -1
  for _, p in ipairs(body) do
    p.extra = {}
    -- its code blocks are in its own rows, after its text (sent.code_below):
    -- they go whole, without the blank lines between them
    local fence, code, own = false, false, {}
    for r = p.first, p.last do
      local line = line_at(idea.buf, r) or ""
      local is_fence = sent.fence_line(line)
      code = code or is_fence
      if code and (fence or is_fence or not blank(line)) then
        table.insert(p.extra, blank(line) and "" or "  " .. line)
      elseif not code and not blank(line) then
        table.insert(own, line)
      end
      if is_fence then
        fence = not fence
      end
    end
    -- its bullets stay bullets, under its text
    if own[1] and is_prompt(own[1]) then
      local rest
      p.text, rest = sent.entry(own, 0)
      p.extra = vim.list_extend(rest, p.extra)
    end
    local row = p.last + 1
    while row <= body_last do
      local line = line_at(idea.buf, row)
      if not line or blank(line) or divider(line) or line:match("^#") or is_prompt(line) or parse_new(line) then
        break
      end
      -- a code block under the request moves whole, up to its closing fence
      -- (blank lines in it too), so no fence is left alone on either side.
      -- An @claude line inside a code block is never a request, so a fence
      -- here always opens one
      local close = nil
      if sent.fence_line(line) then
        close = row + 1
        while close <= body_last and not sent.fence_line(line_at(idea.buf, close)) do
          close = close + 1
        end
        if close > body_last then
          break
        end
      end
      for r = row, close or row do
        table.insert(p.extra, "  " .. line_at(idea.buf, r))
      end
      row = (close or row) + 1
    end
    p.last = row - 1
  end
  local stamp = os.date("%H:%M", idea.finished)
  -- the log is under the body: its follow-ups first, bottom up, so the rows
  -- above them stay put
  for i = #replies, 1, -1 do
    local p = replies[i]
    local own = vim.tbl_filter(function(l)
      return not blank(l)
    end, lines_of(idea.buf, p.first, p.last + 1))
    local text, rest = p.text, {}
    if own[1] and is_prompt(own[1]) then
      text, rest = sent.entry(own, p.indent)
    end
    local line = string.format("%s- %s %s", string.rep(" ", p.indent), stamp, text)
    if i == #replies then
      line = line .. " → " .. summary
    end
    api.nvim_buf_set_lines(idea.buf, p.first, p.last + 1, false, vim.list_extend({ line }, rest))
  end
  for i = #body, 1, -1 do
    api.nvim_buf_set_lines(idea.buf, body[i].first, body[i].last + 1, false, {})
    squeeze_blank(idea.buf, body[i].first)
  end
  local entries = {}
  local items = vim.list_extend(lost, body)
  for i, p in ipairs(items) do
    table.insert(entries, string.format("- %s %s%s", stamp, p.text, i == #items and (" → " .. summary) or ""))
    vim.list_extend(entries, p.extra)
  end
  moves.log_entries(idea, entries, idea.finished)
end

-- The repo an idea works in (git root of its folder, the folder itself
-- outside git); its ideas write there one at a time (write lock below)
local repo_roots = {}
local function repo_of(cwd)
  if not repo_roots[cwd] then
    local root = vim.fn.systemlist({ "git", "-C", cwd, "rev-parse", "--show-toplevel" })[1]
    repo_roots[cwd] = (vim.v.shell_error == 0 and root and root ~= "") and vim.fs.normalize(root) or cwd
  end
  return repo_roots[cwd]
end

-- Write lock: ideas of one repo all start right away, so one can read,
-- investigate and ask me things while another works there, but only one
-- changes files at a time. The PreToolUse hook claude-ideas-write-lock.py
-- (passed with --settings on every run) takes the repo's lock on a run's
-- first write, makes another idea's write wait for it ("waiting to write
-- after <idea>" on its heading, from <lock>.wait/<session>), and finish
-- releases it when the run ends
local write_hook = vim.fn.expand("~/github/dotfiles-latest/claude/claude-ideas-write-lock.py")
local lock_root = vim.fn.stdpath("cache") .. "/claude-ideas-locks"
local function write_lock(root)
  return lock_root .. "/" .. vim.fn.fnamemodify(root, ":t") .. "-" .. vim.fn.sha256(root):sub(1, 12)
end

-- The idea whose write this run is waiting behind, nil when it isn't waiting
local function lock_waiting_for(idea)
  if not idea.lock then
    return nil
  end
  local f = io.open(idea.lock .. ".wait/" .. idea.session)
  if not f then
    return nil
  end
  local holder = f:read("*l")
  f:close()
  -- the holder's heading as it is now: the hook only knows the title its run
  -- started with, "New idea" before Claude renamed it (2026-12-08)
  local owner = io.open(idea.lock .. "/owner")
  if owner then
    local held = ideas[owner:read("*l") or ""]
    owner:close()
    if held and held.title then
      return held.title
    end
  end
  return holder ~= "" and holder or "another idea"
end

-- The run ended: its lock goes, and a wait file its hook left behind
local function release_lock(idea)
  if not idea.lock then
    return
  end
  local f = io.open(idea.lock .. "/owner")
  if f then
    local owner = f:read("*l")
    f:close()
    if owner == idea.session then
      vim.fn.delete(idea.lock, "rf")
    end
  end
  os.remove(idea.lock .. ".wait/" .. idea.session)
  idea.lock_wait = nil
end

-- The writer lock (obs-meeting-manager scripts/issue-workflow-lock.sh) this run
-- took in its repo and never released: the run ended while its work was still
-- going (claude -p exits when Claude ends its reply, even with an agent or a
-- render still running), so the idea is not done. The lock's path, or nil.
local function lock_left(idea)
  if not idea.root or not idea.started then
    return nil
  end
  local out = vim.fn.systemlist({ "git", "-C", idea.root, "rev-parse", "--path-format=absolute", "--git-common-dir" })
  if vim.v.shell_error ~= 0 or not out[1] then
    return nil
  end
  local lock = out[1] .. "/opencode-issue-workflow-main.lock"
  local stat = vim.uv.fs_stat(lock)
  if stat and stat.type == "directory" and stat.mtime.sec >= idea.started then
    return lock
  end
end

local function finish(idea, code, stderr)
  idea.job = nil
  -- a run that failed or that I stopped has no log entry: it stays in the
  -- runs file, so after a reload its heading shows pending, not nothing, and
  -- <leader>ap lists it until I run it again or archive it (stopped ones were
  -- missing from it, 2026-12-08)
  local failed = not idea.stopping and not (code == 0 and not idea.result_error)
  saved.set_run(
    idea.session,
    (failed and { started = idea.started, failed = true })
      or (idea.stopping and { started = idea.started, stopped = true })
      or nil
  )
  -- before log_prompts moves my @claude lines, so that move isn't in it
  saved.save_run_diff(idea)
  idea.finished = os.time()
  idea.activity = nil
  -- another idea of the repo waiting to write goes on now
  release_lock(idea)
  for _, req in ipairs(idea_requests(idea)) do
    if not req.expired then
      req.respond(nil, "The run ended")
    end
    -- a question the run stopped waiting for (ask_user's 4 h timeout, see
    -- mcp_config) stays answerable, its answer starts a new run. Not when I
    -- stopped the run, and permissions go: their tool call is over
    if req.kind == "ask" and not idea.stopping then
      req.expired = true
      render(idea)
      publish()
    else
      remove_request(req)
    end
  end
  local ok = code == 0 and not idea.result_error
  -- <leader>ai: send the interrupted lines and the new ones right away
  local resend = idea.stopping and idea.resend
  idea.resend = nil
  if idea.stopping then
    idea.stopping = nil
    idea.status = "stopped"
    clear_inflight(idea)
  elseif ok then
    local summary = summary_of(idea.result)
    local lock = lock_left(idea)
    if lock then
      summary = "Pending: the run ended with its writer lock still held"
    end
    idea.status = is_pending(summary) and "pending" or "done"
    idea.pending_why = pending_why(summary)
    -- a compaction during the run goes on its log line ("compacted 968k →
    -- 9k"), so I can see where a heading's context reset when it starts
    -- forgetting things. From the transcript's compact_boundary entries
    -- written since the run started
    local compacted = {}
    local path = vim.fn.glob(vim.fn.expand("~/.claude/projects") .. "/*/" .. idea.session .. ".jsonl", false, true)[1]
    local stat = path and vim.uv.fs_stat(path)
    local from = math.min(idea.transcript_from or 0, stat and stat.size or 0)
    local fd = stat and stat.size > from and vim.uv.fs_open(path, "r", 438)
    if fd then
      local data = vim.uv.fs_read(fd, stat.size - from, from) or ""
      vim.uv.fs_close(fd)
      for line in data:gmatch("[^\n]+") do
        if line:find('"compact_boundary"', 1, true) then
          local okj, d = pcall(vim.json.decode, line)
          local m = okj and type(d) == "table" and d.subtype == "compact_boundary" and d.compactMetadata
          if type(m) == "table" and tonumber(m.preTokens) and tonumber(m.postTokens) then
            table.insert(compacted, string.format("%dk → %dk", math.floor(m.preTokens / 1000 + 0.5), math.floor(m.postTokens / 1000 + 0.5)))
          end
        end
      end
    end
    -- one undo step u skips, like Claude's edits (agent_undo.lua)
    require("config.modules.agent_undo").wrap(idea.buf, function()
      log_prompts(idea, #compacted > 0 and (summary .. " (compacted " .. table.concat(compacted, ", ") .. ")") or summary)
    end)
    local text = idea.result or "Done"
    if lock then
      text = "⚠ The run ended but the writer lock it took is still held (" .. lock
        .. "): its work isn't finished. Run the idea again to finish it and release the lock.\n\n" .. text
    end
    idea.last = { text = text, at = idea.finished, pending = idea.status == "pending", asked = idea.asked }
    enqueue({ idea = idea })
  else
    idea.status = "error"
    clear_inflight(idea)
    local msg = idea.result or vim.trim(stderr or "")
    idea.last = {
      text = msg ~= "" and msg
        or (code > 128 and "claude was killed by signal " .. (code - 128) or "claude exited with " .. code),
      at = idea.finished,
      failed = true,
      asked = idea.asked,
    }
    enqueue({ idea = idea })
  end
  if not focused then
    unseen = ok and "done" or "error"
    unseen_title = idea.title
  end
  -- the @claude lines it moved to the log
  if idea.buf and api.nvim_buf_is_valid(idea.buf) then
    saved.claude_edits(idea.buf)
  end
  render(idea)
  publish()
  refresh_pending()

  if resend then
    dispatch(idea)
    return
  end

  -- @claude lines written while Claude worked go out now, or once I stop typing
  local sec = ok and idea_section(idea)
  if sec and #pending_blocks(idea, sec) > 0 then
    if vim.fn.mode():match("^[iR]") then
      api.nvim_create_autocmd("InsertLeave", {
        once = true,
        callback = function()
          dispatch(idea)
        end,
      })
    else
      dispatch(idea)
    end
  end
end

local function tick()
  local working = false
  for _, idea in pairs(ideas) do
    if idea.job then
      working = true
      idea.lock_wait = lock_waiting_for(idea)
      render(idea)
    end
  end
  if not working and ticker then
    ticker:stop()
    ticker:close()
    ticker = nil
  end
end

local function claude_env()
  local env = vim.fn.environ()
  -- the Claude hooks would paint this Neovim window as a Claude tab
  env.KITTY_WINDOW_ID, env.KITTY_PID = nil, nil
  -- an idea's conversation compacts a bit before 500k tokens instead of near
  -- the 1M window: every call re-reads all of it, and headings sat at 450k to
  -- 880k for many runs, using up the 5-hour limit (Claude Code's own window
  -- setting; a value already in my shell wins)
  env.CLAUDE_CODE_AUTO_COMPACT_WINDOW = env.CLAUDE_CODE_AUTO_COMPACT_WINDOW or "500000"
  return env
end

local function mcp_config(idea)
  return vim.json.encode({
    mcpServers = {
      ideas = {
        command = "python3",
        args = { bridge },
        env = { CLAUDE_IDEAS_SOCK = server_path, CLAUDE_IDEAS_IDEA = idea.session },
        -- ask_user waits for my answer and sends nothing meanwhile: Claude
        -- Code gives up on a silent tool after 30 min, so a question I answer
        -- later the same day still gets through. Past that the run ends
        -- "Result: Pending", shows in <leader>ap and the question stays
        -- answerable (finish), the answer starting a new run
        timeout = 4 * 3600 * 1000,
      },
    },
  })
end

-- Network mounts (the storage3 NFS shares under /System/Volumes/Data/mnt)
-- stay out of the folder picker's zoxide list. Checking that they exist
-- means a stat, and when storage3 is asleep or unreachable the hard
-- automount makes that stat wait on the network, freezing Neovim for seconds
-- (the list is inside the function: the module is at Lua's limit of 200 locals)
local function on_network(path)
  for _, root in ipairs({ "/System/Volumes/Data/mnt", "/Volumes", "/Network", "/mnt" }) do
    if path == root or vim.startswith(path, root .. "/") then
      return true
    end
  end
  return false
end

-- When an idea last did real work: the time of the last user or assistant
-- message in its transcript, for scan_ideas' order (<leader>ah). Not the
-- file's mtime: Claude Code writes bookkeeping lines to it that aren't work.
-- Transcripts only grow, so the first time reads the last 256 KB and then
-- only what was added
local turns = {} -- path -> { size = bytes read up to the last full line, at }

-- "2026-12-06T15:53:46.609Z" (UTC) -> os.time()
local function utc_time(ts)
  local y, mo, d, h, mi, s = (ts or ""):match("^(%d+)-(%d+)-(%d+)T(%d+):(%d+):(%d+)")
  if not y then
    return os.time()
  end
  -- os.time reads the fields as local time: add the zone's offset back
  local t = os.time({ year = y, month = mo, day = d, hour = h, min = mi, sec = s })
  return t + os.difftime(t, os.time(os.date("!*t", t)))
end

local function last_turn(path, stat)
  local c = turns[path]
  if c and c.size == stat.size then
    return c.at
  end
  local grown = c and c.size < stat.size
  local from = grown and c.size or math.max(0, stat.size - 262144)
  local fd = vim.uv.fs_open(path, "r", 438)
  local data = fd and vim.uv.fs_read(fd, stat.size - from, from) or ""
  if fd then
    vim.uv.fs_close(fd)
  end
  -- a line still being written waits for the next read
  local last_nl = data:match(".*()\n")
  if not last_nl then
    return c and c.at or stat.mtime.sec
  end
  local at = grown and c.at or nil
  -- escaped quotes inside a tool result don't match, only the record's own
  for line in data:sub(1, last_nl):gmatch("[^\n]+") do
    if line:find('"role":"user"', 1, true) or line:find('"role":"assistant"', 1, true) then
      local ts = line:match('"timestamp":"(%d+%-%d+%-%d+T[%d:%.]+Z)"')
      at = ts and utc_time(ts) or at
    end
  end
  at = at or stat.mtime.sec
  turns[path] = { size = from + last_nl, at = at }
  return at
end

dispatch = function(idea, quiet)
  if idea.job then
    if not quiet then
      vim.notify(idea.title .. ": still working, new @claude lines go out when it finishes", vim.log.levels.INFO, {
        title = "Claude",
      })
    end
    return
  end
  local sec = idea_section(idea)
  if not sec then
    return
  end
  local blocks = pending_blocks(idea, sec)
  if #blocks == 0 then
    vim.notify("No @claude lines under " .. idea.title, vim.log.levels.WARN, { title = "Claude" })
    return
  end
  -- a question left from an ended run (it timed out, or Neovim quit while
  -- it waited and restore_status brought it back) opens first, so I answer
  -- it instead of the new run asking it again: the answer goes out as an
  -- @cl; line (open_request → reply_to) together with my new lines. Closed
  -- without an answer, my lines go out alone and the new run asks again if
  -- it still needs it (2026-12-15: I wrote "continue" after a restart and
  -- got the same question a second time)
  for _, req in ipairs(idea_requests(idea)) do
    if req.expired and req.kind == "ask" then
      open_request(req, false, function()
        remove_request(req)
        dispatch(idea)
      end)
      return
    end
  end
  for _, req in ipairs(idea_requests(idea)) do
    if req.expired then
      remove_request(req)
    end
  end
  saved.set_question(idea.session, nil)
  local exe = vim.fn.exepath("claude")
  if exe == "" then
    vim.notify("claude is not in PATH", vim.log.levels.ERROR, { title = "Claude" })
    return
  end
  if vim.fn.isdirectory(idea.cwd) == 0 then
    vim.notify(idea.title .. ": folder not found: " .. idea.cwd, vim.log.levels.ERROR, { title = "Claude" })
    return
  end
  -- another idea working in the same repo doesn't hold this one back, only
  -- their writes take turns (write lock)
  idea.root = repo_of(idea.cwd)
  idea.lock = write_lock(idea.root)
  -- two processes on one session both write its transcript and lose messages
  local pid = open_sessions()[idea.session]
  if pid then
    vim.notify(
      idea.title .. ": this conversation is open in another Claude (pid " .. pid .. "), close it there first",
      vim.log.levels.WARN,
      { title = "Claude" }
    )
    return
  end
  if not start_server() then
    return
  end

  -- the note as it was before this run, for <leader>ad
  -- its own section's rows too (0-based, inclusive), so V in its
  -- questions shows only that section and not the rest of the note
  local snap_sec = idea_section(idea)
  idea.snapshot = {
    lines = lines_of(idea.buf, 0, -1),
    at = os.time(),
    first = snap_sec and snap_sec.head,
    last = snap_sec and snap_sec.last,
  }
  idea.edits = {} -- this run's file edits, for V in its questions

  local listed, with_images, link_dirs = {}, false, {}
  -- what I asked in this run, for the top of its boxes (box_header)
  idea.asked = {}
  for i, b in ipairs(blocks) do
    local mark = sent.mark(idea.buf, b.first, b.last)
    table.insert(idea.inflight, { mark = mark, text = b.text, follows = b.follows, indent = b.indent })
    table.insert(idea.asked, b.text)
    if b.follows then
      table.insert(
        listed,
        string.format(
          '%d. (line %d, in the Claude log: read_note with whole_note=true shows it) a follow-up to the log entry "%s": %s',
          i,
          b.first + 1,
          b.follows,
          b.text
        )
      )
    else
      table.insert(listed, string.format("%d. (line %d) %s", i, b.first + 1, b.text))
    end
    -- its code blocks, as they are in the note (sent.code_below)
    if b.code and #b.code > 0 then
      table.insert(listed, "   Code blocks under it and the lines after them (part of this request):")
      for _, line in ipairs(b.code) do
        table.insert(listed, "   " .. line)
      end
    end
    -- the images in it and in its group: the lines right after it up to the
    -- first blank line, the next prompt or a heading (prompt_reach); a
    -- follow-up in the log only has its own lines
    local last = b.follows and b.last or (blocks[i + 1] and blocks[i + 1].first - 1 or sec.body_last)
    for row = b.last + 1, last do
      local line = line_at(idea.buf, row)
      if blank(line) or divider(line) or line:match("^#") then
        last = row - 1
        break
      end
    end
    local images = prompt_images(idea.note, lines_of(idea.buf, b.first, last + 1))
    if #images > 0 then
      with_images = true
      table.insert(listed, "   Images: " .. table.concat(images, ", "))
    end
    -- the sections it links to as context (<leader>aN)
    for _, link in ipairs(sent.links(idea.note, lines_of(idea.buf, b.first, last + 1))) do
      table.insert(listed, "   " .. link.text)
      for _, dir in ipairs(link.dirs) do
        link_dirs[dir] = true
      end
    end
  end
  local prompt = "Pending @claude lines in your section (line numbers of the note right now):\n"
    .. table.concat(listed, "\n")
    .. "\n\nCall read_note to see them in place, then do what they ask."

  local mcp = mcp_config(idea)
  local note_rule = "/" .. idea.note -- //absolute/path in permission rules
  local cmd = {
    exe,
    "-p",
    prompt,
    "--output-format",
    "stream-json",
    "--verbose",
    "--mcp-config",
    mcp,
    "--permission-prompt-tool",
    "mcp__ideas__permission_prompt",
    "--permission-mode",
    "auto",
    "--append-system-prompt",
    system_prompt(idea),
    "--allowedTools",
    "mcp__ideas",
    "--disallowedTools",
    "AskUserQuestion",
    "Read(" .. note_rule .. ")",
    "Edit(" .. note_rule .. ")",
    "Write(" .. note_rule .. ")",
  }
  -- the session's first run creates it with the id already in the note
  vim.list_extend(
    cmd,
    session_exists(idea.session) and { "--resume", idea.session } or { "--session-id", idea.session }
  )
  if idea.model then
    vim.list_extend(cmd, { "--model", idea.model })
  end
  if with_images then
    vim.list_extend(cmd, { "--add-dir", image_dir })
  end
  for dir in pairs(link_dirs) do
    vim.list_extend(cmd, { "--add-dir", dir })
  end
  -- the write lock's hook, with a timeout past its own 3500 s wait: a hook
  -- that times out lets the tool run anyway
  vim.list_extend(cmd, {
    "--settings",
    vim.json.encode({
      hooks = {
        PreToolUse = {
          {
            matcher = "Edit|Write|MultiEdit|NotebookEdit|Bash",
            hooks = { { type = "command", command = "python3 -I " .. vim.fn.shellescape(write_hook), timeout = 3600 } },
          },
        },
      },
    }),
  })
  local env = claude_env()
  env.CLAUDE_IDEAS_LOCK = idea.lock
  env.CLAUDE_IDEAS_TITLE = idea.title
  env.CLAUDE_IDEAS_ROOT = idea.root
  -- what the hook lists as changed by the idea it waited for
  local head = vim.fn.systemlist({ "git", "-C", idea.root, "rev-parse", "HEAD" })[1]
  env.CLAUDE_IDEAS_HEAD = vim.v.shell_error == 0 and head or ""

  idea.started = os.time()
  -- where this run's part of the transcript starts: finish logs the
  -- compactions after it
  local transcript = vim.fn.glob(vim.fn.expand("~/.claude/projects") .. "/*/" .. idea.session .. ".jsonl", false, true)[1]
  local tstat = transcript and vim.uv.fs_stat(transcript)
  idea.transcript_from = tstat and tstat.size or 0
  idea.status = "working"
  idea.result, idea.result_error, idea.partial = nil, nil, {}
  local stderr = {}
  local ok, job = pcall(vim.system, cmd, {
    cwd = idea.cwd,
    env = env,
    clear_env = true,
    text = true,
    stdout = function(_, data)
      if not data then
        return
      end
      -- Only the new chunk is searched, and the unfinished line is kept in
      -- pieces: an image Claude reads comes back as one ~1.3 MB line, and
      -- rescanning it with a pattern for every 64 KB chunk froze Neovim
      local start = 1
      while true do
        local newline = data:find("\n", start, true)
        if not newline then
          break
        end
        table.insert(idea.partial, data:sub(start, newline - 1))
        local line = table.concat(idea.partial)
        idea.partial = {}
        start = newline + 1
        -- tool results (the user records) aren't used, they hold the images
        if not line:match('^{"type":"user"') then
          local good, ev = pcall(vim.json.decode, line)
          if good and type(ev) == "table" then
            vim.schedule(function()
              on_event(idea, ev)
            end)
          end
        end
      end
      if start <= #data then
        table.insert(idea.partial, data:sub(start))
      end
    end,
    stderr = function(_, data)
      if data then
        table.insert(stderr, data)
      end
    end,
  }, function(obj)
    vim.schedule(function()
      -- killed from outside (kill, out of memory) it has code 0 and a signal,
      -- which logged the run as done (2026-12-23): 128 + signal, like a shell
      finish(idea, obj.signal ~= 0 and 128 + obj.signal or obj.code, table.concat(stderr))
    end)
  end)
  if not ok then
    clear_inflight(idea)
    idea.status = "error"
    vim.notify("Could not start claude: " .. tostring(job), vim.log.levels.ERROR, { title = "Claude" })
    return
  end
  idea.job = job
  saved.set_run(idea.session, { pid = job.pid, started = idea.started })
  render(idea)
  publish()
  if not ticker then
    ticker = vim.uv.new_timer()
    ticker:start(1000, 1000, vim.schedule_wrap(tick))
  end
end

-- ─── summoning ─────────────────────────────────────────────────────────────

-- Which heading of a handoff is the old one and which goes on, after
-- <leader>aH: both have the same title and only "(part N)" at the end told them
-- apart (2026-12-23). The old idea (its "### Handoff" links to the next part)
-- gets "⏹ OLD, continued in part 2" before its title, the last part "▶ CURRENT,
-- part 2". Worked out from the note's text, so earlier handoffs have them too.
-- Drawn, not an emoji in the heading: markdown-oxide follows links with
-- emojis, but one added to the old heading breaks every link to it. Inline
-- text, which Neovim still draws on a closed fold
moves.ns_parts = api.nvim_create_namespace("claude_ideas_parts")
function moves.mark_parts(buf)
  api.nvim_buf_clear_namespace(buf, moves.ns_parts, 0, -1)
  local lines = lines_of(buf, 0, -1)
  local heads = headings(buf)
  for i, h in ipairs(heads) do
    if h.level == 2 and not skip_titles[h.title] then
      local last = heads[i + 1] and heads[i + 1].row or #lines
      local idea, next_link, fence = false, nil, false
      for r = h.row + 2, last do
        local line = lines[r]
        if line:match("^%s*```") or line:match("^%s*~~~") then
          fence = not fence
        elseif line == log_heading then
          break
        elseif not fence then
          -- one handed off but not started has no hidden line yet, only the
          -- Context link to the old one
          idea = idea or line:match(meta_pattern) ~= nil or line:match("^%s+- Context: %[%[") ~= nil
          if not next_link and line == "### Handoff" then
            -- the formatter puts a long link on the line after "Continued in"
            local text = table.concat(vim.list_slice(lines, r + 1, math.min(r + 4, last)), " ")
            next_link = text:match("^%s*Continued in%s+%[%[(.-)%]%]")
          end
        end
      end
      local label, hl
      if idea and next_link then
        local part = next_link:match("%(part (%d+)%)$")
        label, hl = "⏹ OLD, continued in " .. (part and "part " .. part or "another idea"), "ClaudeIdeasOld"
      elseif idea and h.title:match("%(part %d+%)$") then
        label, hl = "▶ CURRENT, part " .. h.title:match("%(part (%d+)%)$"), "ClaudeIdeasCurrent"
      end
      if label then
        api.nvim_buf_set_extmark(buf, moves.ns_parts, h.row, #lines[h.row + 1]:match("^##%s+"), {
          virt_text = { { label, { "Headline2Bg", hl } }, { "  ", "Headline2Bg" } },
          virt_text_pos = "inline",
          right_gravity = false,
        })
      end
    end
  end
end

-- Hides the hidden lines and tags each idea's H2 with its folder and how full
-- its conversation is, so I can tell which repo an idea works in and when to
-- start a new one without unfolding it
-- (context_tokens lives inside it: the module is at Lua's limit of 200
-- locals)
local conceal_meta = (function()
  -- How full an idea's conversation is: the tokens its last reply was sent
  -- (input + cache read + cache write), or what a compaction after it left,
  -- and what that last reply ran on ("Opus 5.5 high": its model and effort).
  -- From the end of its transcript, read again only when the file changed
  local context_cache = {} -- path -> { size, mtime, tokens, model }
  local function model_label(id, effort)
    if type(id) ~= "string" or id == "" or id:sub(1, 1) == "<" then
      return nil
    end
    -- claude-opus-5-5 -> Opus 5.5, claude-sonnet-4-5-20250929 -> Sonnet 4.5
    local name, major, minor = id:match("^claude%-(%a+)%-(%d+)%-(%d%d?)%f[^%d]")
    local label = name and (name:sub(1, 1):upper() .. name:sub(2) .. " " .. major .. "." .. minor)
      or id:gsub("^claude%-", "")
    return type(effort) == "string" and effort ~= "" and (label .. " " .. effort) or label
  end
  local function context_tokens(session)
    local path = session
      and vim.fn.glob(vim.fn.expand("~/.claude/projects") .. "/*/" .. session .. ".jsonl", false, true)[1]
    local stat = path and vim.uv.fs_stat(path)
    if not stat then
      return nil
    end
    local hit = context_cache[path]
    if hit and hit.size == stat.size and hit.mtime == stat.mtime.sec then
      return hit.tokens, hit.model
    end
    local fd = vim.uv.fs_open(path, "r", 438)
    if not fd then
      return nil
    end
    local tokens, model
    -- the last 256 KB, all of it when a pasted image or a long result pushes
    -- the last reply further back
    for _, want in ipairs({ 262144, stat.size }) do
      local from = math.max(0, stat.size - want)
      local data = vim.uv.fs_read(fd, stat.size - from, from) or ""
      local lines = vim.split(data, "\n", { plain = true })
      for i = #lines, (from > 0 and 2 or 1), -1 do
        local line = lines[i]
        if line:find('"compact_boundary"', 1, true) then
          local ok, d = pcall(vim.json.decode, line)
          local post = ok and type(d) == "table" and type(d.compactMetadata) == "table" and d.compactMetadata.postTokens
          if type(post) == "number" and not tokens then
            tokens = post
          end
        elseif line:find('"type":"assistant"', 1, true) and line:find('"usage"', 1, true) then
          local ok, d = pcall(vim.json.decode, line)
          local u = ok and type(d) == "table" and not d.isSidechain and type(d.message) == "table" and d.message.usage
          if type(u) == "table" then
            local sent = (tonumber(u.input_tokens) or 0)
              + (tonumber(u.cache_read_input_tokens) or 0)
              + (tonumber(u.cache_creation_input_tokens) or 0)
            if sent > 0 then
              tokens = tokens or sent
              model = model_label(d.message.model, d.effort or d.perTurnEffort)
            end
          end
        end
        if tokens and model then
          break
        end
      end
      if tokens and model or from == 0 then
        break
      end
    end
    vim.uv.fs_close(fd)
    context_cache[path] = { size = stat.size, mtime = stat.mtime.sec, tokens = tokens, model = model }
    return tokens, model
  end

  return function(buf)
    if not api.nvim_buf_is_valid(buf) then
      return
    end
    api.nvim_buf_clear_namespace(buf, ns_meta, 0, -1)
    api.nvim_buf_clear_namespace(buf, ns_repo, 0, -1)
    moves.mark_parts(buf)
    repo_tags[buf] = {}
    local lines = lines_of(buf, 0, -1)
    for i, line in ipairs(lines) do
      local meta_text = line:match(meta_pattern)
      if meta_text then
        api.nvim_buf_set_extmark(buf, ns_meta, i - 1, 0, { conceal_lines = "" })
        -- its heading: the line above, past the blank lines a formatter adds
        local h = i - 1
        while h > 0 and blank(lines[h]) do
          h = h - 1
        end
        local hashes = h > 0 and lines[h]:match("^(##)%s+%S")
        if hashes then
          local meta = parse_meta(meta_text)
          local cwd = meta.cwd or vim.fs.dirname(api.nvim_buf_get_name(buf))
          local folder = vim.fn.fnamemodify(vim.fs.normalize(cwd), ":t")
          local tokens, model = context_tokens(meta.session)
          -- on the H2's render-markdown background (Headline2Bg), the tag's own
          -- group only sets the text color
          -- only an anchor on the heading, draw_tags shows it
          local mark = api.nvim_buf_set_extmark(buf, ns_repo, h - 1, 0, {})
          -- with its size in its own color (draw_tags)
          repo_tags[buf][mark] = tokens and { folder, math.floor(tokens / 1000 + 0.5) .. "k", model } or folder
        end
      end
    end
    -- the archive index (rebuild_index) and the moved links (leave_link) are
    -- one folded line each: how many they list
    local lists = { ["## " .. index_title] = "archived idea", ["## " .. moves.title] = "moved idea" }
    local counts, index_row = {}, nil
    for i, line in ipairs(lines) do
      if line:match("^##%s") or line:match("^#%s") then
        index_row = lists[line] and i - 1 or nil
        if index_row then
          counts[index_row] = { what = lists[line], n = 0 }
        end
      elseif index_row and line:match("^%s*[-*+]%s+%[%[") then
        counts[index_row].n = counts[index_row].n + 1
      end
    end
    for row, c in pairs(counts) do
      if c.n > 0 then
        local mark = api.nvim_buf_set_extmark(buf, ns_repo, row, 0, {})
        repo_tags[buf][mark] = c.n .. " " .. c.what .. (c.n == 1 and "" or "s")
      end
    end
    -- Harper's end-of-line messages again, so nvim-lspconfig.lua's filter
    -- (none on an idea heading or a blank line) checks each one on the row
    -- it's on now. It only ran when Harper sent them, and a row that changed
    -- after that kept its message: 2026-12-07 'Did you mean to spell ar' sat
    -- on the blank line above the ar heading, over the status of the folded
    -- idea above it
    for _, client in ipairs(vim.lsp.get_clients({ bufnr = buf, name = "harper_ls" })) do
      pcall(vim.diagnostic.show, vim.lsp.diagnostic.get_namespace(client.id), buf)
    end
  end
end)()

-- A line hidden by conceal_lines (the meta line, gapless fold spacing)
local function concealed(buf, row)
  for _, m in ipairs(api.nvim_buf_get_extmarks(buf, -1, { row, 0 }, { row, 0 }, { details = true })) do
    if m[4].conceal_lines then
      return true
    end
  end
  return false
end

-- Each idea's folder tag and status go on the blank line right under its H2
-- as I see it: the line after the heading when the section is open, the gap
-- line before the next heading when it's folded. Which one depends on the
-- window's folds, so it's worked out on every redraw (ephemeral extmarks from
-- a decoration provider, no fold event needed). With no blank line there
-- (the last idea in the note, gapless spacing) they go on the heading itself,
-- as inline text, which Neovim still draws on a closed fold. Inline text
-- can't be ephemeral, so those are real extmarks, set after the redraw when
-- they change (ns_tag_head)
local ns_tag_head = api.nvim_create_namespace("claude_ideas_tag_head")
local head_tags = {} -- buf -> what's on the headings now, to skip unchanged
local function draw_tags(win, buf)
  local items = {}
  for _, m in ipairs(api.nvim_buf_get_extmarks(buf, ns_repo, 0, -1, {})) do
    local tag = repo_tags[buf] and repo_tags[buf][m[1]]
    if tag then
      items[m[2]] = type(tag) == "table" and { folder = tag[1], tokens = tag[2], model = tag[3] } or { folder = tag }
    end
  end
  for _, idea in pairs(ideas) do
    if idea.buf == buf and idea.status_text then
      local row = head_row(idea)
      if row then
        items[row] = items[row] or {}
        items[row].text, items[row].hl = idea.status_text, idea.status_hl
      end
    end
  end
  -- an idea heading that lost its hidden line (saved.heal)
  for _, m in ipairs(api.nvim_buf_get_extmarks(buf, api.nvim_create_namespace("claude_ideas_orphan"), 0, -1, {})) do
    items[m[2]] = items[m[2]] or {}
    items[m[2]].text, items[m[2]].hl = "⚠ disconnected · <leader>aa to reconnect", "ClaudeIdeasError"
  end
  local count = api.nvim_buf_line_count(buf)
  local on_heading = {}
  api.nvim_win_call(win, function()
    for row, item in pairs(items) do
      local closed = vim.fn.foldclosed(row + 1)
      -- skip a heading hidden inside a closed parent fold, and a mark past the
      -- last line, which would stop the tags of every idea in the note
      if row < count and (closed == -1 or closed == row + 1) then
        local below = closed == -1 and row + 1 or vim.fn.foldclosedend(row + 1)
        -- past the hidden meta line: a new idea has it right under its heading
        -- until the formatter adds a blank line between them
        while below < count and line_at(buf, below):match(meta_pattern) do
          below = below + 1
        end
        local heading = line_at(buf, row)
        local indent = #(heading:match("^#+%s+") or "")
        if below < count and blank(line_at(buf, below)) and not concealed(buf, below) then
          local chunks = { { string.rep(" ", indent) } }
          if item.folder then
            table.insert(chunks, { item.folder, "ClaudeIdeasRepo" })
          end
          if item.tokens then
            table.insert(chunks, { " " .. item.tokens, "ClaudeIdeasTokens" })
          end
          if item.model then
            table.insert(chunks, { " " .. item.model, "ClaudeIdeasModel" })
          end
          if item.text then
            table.insert(chunks, { (item.folder and " · " or "") .. item.text, item.hl })
          end
          api.nvim_buf_set_extmark(buf, ns_tags, below, 0, {
            ephemeral = true,
            virt_text = chunks,
            virt_text_pos = "overlay",
          })
        else
          table.insert(on_heading, { row = row, indent = indent, width = #heading, item = item })
        end
      end
    end
  end)
  -- one window decides what goes on the headings (the current one, else the
  -- first showing the note), so two windows folded differently don't keep
  -- redrawing each other
  local cur = api.nvim_get_current_win()
  if win ~= (api.nvim_win_get_buf(cur) == buf and cur or vim.fn.win_findbuf(buf)[1]) then
    return
  end
  table.sort(on_heading, function(x, y)
    return x.row < y.row
  end)
  local key = vim.inspect(on_heading)
  if head_tags[buf] == key then
    return
  end
  head_tags[buf] = key
  vim.schedule(function()
    if not api.nvim_buf_is_valid(buf) then
      return
    end
    api.nvim_buf_clear_namespace(buf, ns_tag_head, 0, -1)
    for _, h in ipairs(on_heading) do
      if h.item.folder then
        -- on the H2's render-markdown background (Headline2Bg), the tag's own
        -- group only sets the text color
        pcall(api.nvim_buf_set_extmark, buf, ns_tag_head, h.row, h.indent, {
          virt_text = (function()
            local chunks = { { h.item.folder, { "Headline2Bg", "ClaudeIdeasRepo" } } }
            if h.item.tokens then
              table.insert(chunks, { " " .. h.item.tokens, { "Headline2Bg", "ClaudeIdeasTokens" } })
              if h.item.model then
                table.insert(chunks, { " " .. h.item.model, { "Headline2Bg", "ClaudeIdeasModel" } })
              end
            end
            table.insert(chunks, { " ", "Headline2Bg" })
            return chunks
          end)(),
          virt_text_pos = "inline",
          right_gravity = false,
        })
      end
      if h.item.text then
        pcall(api.nvim_buf_set_extmark, buf, ns_tag_head, h.row, h.width, {
          virt_text = { { "  " .. h.item.text, h.item.hl } },
          virt_text_pos = "inline",
        })
      end
    end
  end)
end

api.nvim_set_decoration_provider(ns_tags, {
  on_win = function(_, win, buf)
    if repo_tags[buf] then
      pcall(draw_tags, win, buf)
    end
    return false
  end,
})

-- An idea's H2 (it has a folder tag, or the disconnected warning), whose
-- Harper messages nvim-lspconfig.lua leaves out of the end-of-line text: a
-- folded idea's status goes on the gap line above the next heading, and that
-- heading's Harper text landed there too and covered it. Its squiggles stay
function M.idea_heading(buf, row)
  for _, m in ipairs(api.nvim_buf_get_extmarks(buf, ns_repo, { row, 0 }, { row, -1 }, {})) do
    if repo_tags[buf] and repo_tags[buf][m[1]] then
      return true
    end
  end
  local orphan = api.nvim_create_namespace("claude_ideas_orphan")
  return #api.nvim_buf_get_extmarks(buf, orphan, { row, 0 }, { row, -1 }, {}) > 0
end

local function idea_for(buf, sec)
  local session = sec.meta.session
  local idea = ideas[session]
  if idea and idea.buf == buf and head_row(idea) == sec.head then
    idea.title = sec.title
    return idea
  end
  idea = idea or { session = session, inflight = {} }
  if idea.buf and idea.buf ~= buf then
    clear_inflight(idea)
  end
  idea.buf = buf
  idea.note = api.nvim_buf_get_name(buf)
  idea.title = sec.title
  -- vim.fs.normalize expands ~ on the string alone: vim.fn.expand stats the
  -- path, and a cwd= on the NFS mount while its server is down waited 5 s
  -- each time, on opening a note with such an idea (2026-12-18)
  idea.cwd = vim.fs.normalize(sec.meta.cwd or vim.fs.dirname(idea.note))
  idea.model = sec.meta.model
  if idea.head_mark then
    pcall(api.nvim_buf_del_extmark, buf, ns_head, idea.head_mark)
  end
  idea.head_mark = api.nvim_buf_set_extmark(buf, ns_head, sec.head, 0, {})
  ideas[session] = idea
  -- an earlier session of this heading whose hidden line I deleted to start
  -- over (stopped it after starting it in the wrong folder) is forgotten, or
  -- its "■ stopped" could still be drawn here instead of this one's status
  for other_session, other in pairs(ideas) do
    if other ~= idea and other.buf == buf and not other.job and head_row(other) == sec.head then
      pcall(api.nvim_buf_del_extmark, buf, ns_head, other.head_mark)
      clear_inflight(other)
      ideas[other_session] = nil
    end
  end
  return idea
end

-- M.result is above idea_for, and the module is at Lua's limit of 200 locals
M._idea_for = idea_for

-- After a restart Neovim no longer knows how each idea's last run ended, so
-- its status comes from the Claude log: the newest entry with a "→ result"
-- (any level, a follow-up can be newer than the entries above it) gives the
-- time, and a result that starts with "Pending:" shows as pending
-- The newest entry with a "→ result" in the lines under a "### Claude log":
-- { hh, mm, summary }, nil when no run has finished. An entry's day is the
-- "- YYYY-MM-DD" day line above it (entries above the first day line, or in a
-- log without any, take the first one's day). Two top-level entries on the
-- same day go by their place (the top one in a log=newest log, newest_first,
-- the bottom one otherwise): Meeting Manager's "Scheduled with <leader>mys"
-- entry the morning after a run that ended "Pending:" in the evening must
-- still win. Everything else goes by day and time. A follow-up sits under the
-- entry it answers, after the ones before it, so one whose time is earlier
-- than the entry above it in that thread ran on a later day (2026-12-10: a
-- "10:50 continue → Video public" under a run from the evening before lost to
-- that run's "21:40 → Pending:" follow-up, and so did "Marked done with K")
local function newest_result(log_lines, newest_first)
  local function day_number(day)
    local y, m, d = day:match("^(%d+)%-(%d+)%-(%d+)$")
    return math.floor(os.time({ year = tonumber(y), month = tonumber(m), day = tonumber(d), hour = 12 }) / 86400)
  end
  local day = 0
  for _, line in ipairs(log_lines) do
    local found = moves.parse_day(line)
    if found then
      day = day_number(found)
      break
    end
  end
  local best
  local item
  -- when the thread's last entry ran, a follow-up can't be older
  local thread = 0
  local function newer(a, b)
    if a.top and b.top and a.day == b.day then
      return not newest_first
    end
    return a.stamp > b.stamp
  end
  local function close()
    if item and item.text:find("→", 1, true) and (not best or newer(item, best)) then
      best = item
    end
  end
  for _, line in ipairs(log_lines) do
    local indent, hh, mm, rest = line:match("^(%s*)[-*+]%s+(%d%d?):(%d%d)%s+(.*)$")
    local day_line = not hh and moves.parse_day(line)
    if hh then
      close()
      local top = indent == ""
      local stamp = day * 1440 + tonumber(hh) * 60 + tonumber(mm)
      if not top then
        while stamp < thread do
          stamp = stamp + 1440
        end
      end
      thread = stamp
      item = {
        stamp = stamp,
        day = day,
        hh = tonumber(hh),
        mm = tonumber(mm),
        text = rest,
        top = top,
      }
    elseif item and not blank(line) and not sent.item(line) then
      item.text = item.text .. " " .. vim.trim(line)
    else
      close()
      item = nil
      if day_line then
        day = day_number(day_line)
      end
    end
  end
  close()
  -- without the "(compacted 968k → 9k)" finish adds, which isn't the result
  local summary = best and (best.text:match("→%s*(.*)$") or ""):gsub("%s*%(compacted [^)]*%)%s*$", "")
  return best and { hh = best.hh, mm = best.mm, summary = vim.trim(summary) }
end

-- ─── lost hidden lines ──────────────────────────────────────────────────────
-- An idea is its hidden line: without it the heading has no folder, status,
-- pending or kitty count, and nothing says so (2026-12-06 a reload bug deleted
-- 3, see sent.reanchor). So each idea's hidden line is remembered with its
-- heading's title (saved.known_file, session -> { title, line }), and an idea
-- heading that lost it (an H2 with a "### Claude log" and no hidden line) gets
-- it back when exactly one remembered idea has that title and isn't under
-- another heading. One it can't match shows "⚠ disconnected" on its heading,
-- and <leader>aa there reconnects it with the folder and conversation pickers
saved.known_file = vim.fn.stdpath("state") .. "/claude-ideas-known.json"

function saved.known()
  if not saved.known_ideas then
    local ok, data = pcall(function()
      return vim.json.decode(table.concat(vim.fn.readfile(saved.known_file), "\n"))
    end)
    saved.known_ideas = ok and type(data) == "table" and data or {}
  end
  return saved.known_ideas
end

-- true when it wrote a hidden line back
function saved.heal(buf)
  local known = saved.known()
  local secs, here, learned, healed = {}, {}, false, false
  for _, h in ipairs(headings(buf)) do
    local sec = h.level == 2 and section(buf, h.row)
    if sec and not skip_titles[sec.title] then
      table.insert(secs, sec)
      local session = sec.meta and sec.meta.session
      if session then
        here[session] = true
        local line = line_at(buf, sec.meta_row)
        local k = known[session]
        if not (k and k.title == sec.title and k.line == line) then
          known[session] = { title = sec.title, line = line }
          learned = true
        end
      end
    end
  end
  local ns = api.nvim_create_namespace("claude_ideas_orphan")
  api.nvim_buf_clear_namespace(buf, ns, 0, -1)
  -- bottom up, so the rows above stay put
  for i = #secs, 1, -1 do
    local sec = secs[i]
    if not (sec.meta and sec.meta.session) and sec.log_row then
      local match
      for session, k in pairs(known) do
        local elsewhere = ideas[session] and ideas[session].buf ~= buf and head_row(ideas[session])
        if k.title == sec.title and not here[session] and not elsewhere then
          -- two with this title: can't tell which
          match = match == nil and session or false
        end
      end
      if match then
        api.nvim_buf_set_lines(buf, sec.head + 1, sec.head + 1, false, { "", known[match].line })
        here[match], healed = true, true
        vim.notify("Reconnected " .. sec.title .. " to its conversation", vim.log.levels.INFO, { title = "Claude" })
      else
        api.nvim_buf_set_extmark(buf, ns, sec.head, 0, {})
      end
    end
  end
  if learned then
    pcall(vim.fn.writefile, { vim.json.encode(known) }, saved.known_file)
  end
  return healed
end

-- ─── runs that died ─────────────────────────────────────────────────────────
-- A run that ends without finish logging it (Neovim killed or its kitty
-- window closed, so VimLeavePre never ran, or claude failing) has no Claude
-- log entry, and after a reload its heading had no status at all (2026-12-07,
-- a run waiting for a show to end died at 07:12 with exit 137). So each run
-- is written down in saved.runs_file when it starts and taken out when it
-- ends; one that failed stays, marked failed. A run still in the file whose
-- claude is gone shows ◷ pending after a reload, in <leader>ap and the kitty
-- count, until the idea's next run ends (its @claude lines are still in the
-- section, so <leader>aa sends them again)
saved.runs_file = vim.fn.stdpath("state") .. "/claude-ideas-runs.json"

-- session -> { pid, started, failed }, read fresh: another Neovim writes it too
function saved.runs()
  local ok, data = pcall(function()
    return vim.json.decode(table.concat(vim.fn.readfile(saved.runs_file), "\n"))
  end)
  return ok and type(data) == "table" and data or {}
end

function saved.set_run(session, run)
  local runs = saved.runs()
  if runs[session] == nil and run == nil then
    return
  end
  runs[session] = run
  if next(runs) == nil then
    pcall(vim.uv.fs_unlink, saved.runs_file)
  else
    pcall(vim.fn.writefile, { vim.json.encode(runs) }, saved.runs_file)
  end
end

-- The run of session that stopped before it finished, nil when its last run
-- ended or is still going (here or in another Neovim). runs: saved.runs()
function saved.dead_run(session, runs)
  local idea = ideas[session]
  local run = (runs or saved.runs())[session]
  if (idea and idea.job) or type(run) ~= "table" then
    return nil
  end
  local pid = tonumber(run.pid)
  if pid and vim.uv.kill(pid, 0) == 0 then
    -- a pid the system gave to something else isn't the run
    local comm = vim.fn.system({ "ps", "-p", tostring(pid), "-o", "comm=" })
    if comm:find("claude", 1, true) then
      return nil
    end
  end
  return run
end

-- What's left of a dead run, as a pending idea's reason
function saved.dead_why(run)
  if run.stopped then
    return "you stopped the run, <leader>aa runs it again"
  end
  return (run.failed and "the run failed" or "the run stopped") .. " before it finished, <leader>aa runs it again"
end

local function restore_status(buf)
  if not api.nvim_buf_is_valid(buf) then
    return
  end
  local runs = saved.runs()
  local questions = saved.questions()
  if saved.heal(buf) then
    conceal_meta(buf)
    refresh_pending()
  end
  for _, h in ipairs(headings(buf)) do
    local sec = h.level == 2 and section(buf, h.row)
    local known = sec and sec.meta and sec.meta.session and ideas[sec.meta.session]
    -- an idea whose anchor left its heading gets it back here, or its folder
    -- tag and status stay blank until a restart
    if known and known.buf == buf and head_row(known) ~= sec.head then
      known = idea_for(buf, sec)
    end
    -- a pending or done idea this Neovim knows follows its log too, which
    -- something else can add to (Meeting Manager's <leader>mys scheduling a
    -- livestream block in it); stopped, error and running ones keep their status
    local settled = known and not known.job and (known.status == "pending" or known.status == "done")
    local dead = sec
      and sec.meta
      and sec.meta.session
      and (settled or not (known and known.status))
      and saved.dead_run(sec.meta.session, runs)
    if dead then
      local idea = idea_for(buf, sec)
      local why = saved.dead_why(dead)
      if not (idea.status == "pending" and idea.pending_why == why) then
        idea.status, idea.pending_why = "pending", why
        idea.finished = tonumber(dead.started) or os.time()
        render(idea)
      end
    elseif sec and sec.meta and sec.meta.session and sec.log_row and (settled or not (known and known.status)) then
      local best = newest_result(lines_of(buf, sec.log_row + 1, sec.last + 1), sec.meta.log == "newest")
      local changed = best
        and not (
          settled
          and known.status == (is_pending(best.summary) and "pending" or "done")
          and known.pending_why == pending_why(best.summary)
        )
      if changed then
        local idea = idea_for(buf, sec)
        local t = os.date("*t")
        idea.status = is_pending(best.summary) and "pending" or "done"
        idea.pending_why = pending_why(best.summary)
        idea.finished = os.time({ year = t.year, month = t.month, day = t.day, hour = best.hh, min = best.mm })
        render(idea)
      end
    end
    -- a question saved before Neovim quit (saved.questions_file) waits again:
    -- ● question waiting on the heading, <leader>aq asks it, its run is gone
    -- so the answer starts the next one. Not while its run still goes here or
    -- in another Neovim, that one has it
    local session = sec and sec.meta and sec.meta.session
    local q = session and questions[session]
    local live = (known and known.job) or (type(runs[session]) == "table" and not saved.dead_run(session, runs))
    if type(q) == "table" and not live then
      local idea = idea_for(buf, sec)
      if #idea_requests(idea) == 0 then
        idea.asked = idea.asked or q.asked
        table.insert(requests, {
          idea = idea,
          kind = "ask",
          params = { questions = q.questions or {} },
          respond = function() end,
          expired = true,
        })
        render(idea)
        publish()
      end
    end
  end
end

local function folders(note)
  local items = {}
  local notes_root = require("config.modules.daily_note").notes_root(note) or vim.fs.dirname(note)
  table.insert(items, { label = "This note only", path = notes_root })
  -- network folders I work in are always listed, without a stat: the blog
  -- lives on storage3 (the blogpost kitty session and tmux C-o open it there,
  -- not cd, so zoxide doesn't know it). Picking it while storage3 sleeps
  -- makes only that run wait (2026-12-07)
  for _, path in ipairs({ "/System/Volumes/Data/mnt/github_nfs/linkarzu.github.io" }) do
    table.insert(items, { label = vim.fn.fnamemodify(path, ":t") .. " (nfs)", path = path })
  end
  local work = require("config.modules.daily_note").read_work_env_path("WORK_MAIN_DIR")
  -- --all: zoxide doesn't stat the folders itself (it would touch the NFS
  -- ones), isdirectory below checks only the ones that are left
  for _, path in ipairs(vim.fn.systemlist({ "zoxide", "query", "-l", "--all" })) do
    local inside_work = work and (path == work or vim.startswith(path, work .. "/"))
    if path ~= "" and not inside_work and not on_network(path) and vim.fn.isdirectory(path) == 1 then
      table.insert(items, { label = vim.fn.fnamemodify(path, ":t"), path = path })
    end
  end
  return items
end

-- The first thing I typed in a session transcript
local function first_prompt(file)
  local count = 0
  for line in io.lines(file) do
    count = count + 1
    if count > 200 then
      break
    end
    local ok, ev = pcall(vim.json.decode, line)
    if ok and type(ev) == "table" and ev.type == "user" and ev.message then
      local content = ev.message.content
      if type(content) == "table" then
        for _, item in ipairs(content) do
          if type(item) == "table" and item.type == "text" then
            content = item.text
            break
          end
        end
      end
      if type(content) == "string" and not content:match("^%s*<") then
        return vim.trim(content:gsub("%s+", " "))
      end
    end
  end
end

-- A session's name: the one I gave with /rename (customTitle) wins over the
-- one Claude Code generates (aiTitle). The transcript repeats them every turn
-- and the last one is current, so only its end is read (transcripts get big)
local function session_title(file)
  local fd = vim.uv.fs_open(file, "r", 438)
  if not fd then
    return nil
  end
  local size = vim.uv.fs_fstat(fd).size
  local tail_bytes = math.min(size, 262144)
  local data = vim.uv.fs_read(fd, tail_bytes, size - tail_bytes) or ""
  vim.uv.fs_close(fd)
  local titles = {}
  for kind, json in data:gmatch('"(%a+Title)":("[^"\\]*")') do
    titles[kind] = json
  end
  for _, kind in ipairs({ "customTitle", "aiTitle" }) do
    local ok, title = pcall(vim.json.decode, titles[kind] or "")
    if ok and type(title) == "string" and title ~= "" then
      return title
    end
  end
end

-- Recent Claude conversations of a folder, newest first, without the runs
-- that ideas started (they begin with "Pending @claude lines")
local function conversations(path)
  local real = vim.uv.fs_realpath(path) or path
  local dir = vim.fn.expand("~/.claude/projects") .. "/" .. real:gsub("[^%w%-]", "-")
  local files = {}
  for _, file in ipairs(vim.fn.glob(dir .. "/*.jsonl", false, true)) do
    local stat = vim.uv.fs_stat(file)
    if stat then
      table.insert(files, { file = file, mtime = stat.mtime.sec })
    end
  end
  table.sort(files, function(a, b)
    return a.mtime > b.mtime
  end)
  local open = open_sessions()
  local items = {}
  for _, f in ipairs(files) do
    local prompt = first_prompt(f.file)
    if prompt and not prompt:match("^Pending @claude lines") then
      local session = vim.fn.fnamemodify(f.file, ":t:r")
      table.insert(items, { session = session, file = f.file, mtime = f.mtime, prompt = prompt, open = open[session] })
      if #items >= 20 then
        break
      end
    end
  end

  for _, item in ipairs(items) do
    item.title = session_title(item.file)
  end
  return items
end

-- Typing only filters, matches keep the list's order (most used folders,
-- newest conversations), like fzf --no-sort in the ctrl+cmd+f7 zoxide picker.
-- Matches are exact substrings, fuzzy let "obs" match d-o-tfiles ~/github/dotfile-s
local pick_order = {}
pick_order.keep = { sort = { fields = { "idx" } }, matcher = { fuzzy = false } }

-- The folder pickers: folders whose name has every word I typed go first,
-- the ones that match only in their path after them, both in zoxide order.
-- "dot" put obs-meeting-manager (~/github/dotfiles-private/...) above
-- dotfiles-latest, it was higher in zoxide
-- (fields of one table: the file is at Lua's 200 top-level locals)
pick_order.folders = {
  sort = { fields = { "name_hit:desc", "idx" } },
  matcher = {
    fuzzy = false,
    on_match = function(matcher, item)
      local name = ((item.item or item).label or ""):lower()
      local hit = matcher.pattern:find("%S") ~= nil
      for word in matcher.pattern:lower():gmatch("%S+") do
        -- snacks search syntax: 'exact ^start end$, !not doesn't count
        word = word:gsub("^['^]+", ""):gsub("%$$", "")
        if word:sub(1, 1) ~= "!" and word ~= "" and not name:find(word, 1, true) then
          hit = false
        end
      end
      item.name_hit = hit and 1 or 0
    end,
  },
}

-- New conversation, or continue one of the folder's recent conversations
local function pick_conversation(path, title, done)
  local items = { { label = "New conversation" } }
  vim.list_extend(items, conversations(path))
  vim.ui.select(items, {
    prompt = 'Which conversation does "' .. title .. '" continue?',
    snacks = pick_order.keep,
    format_item = function(item)
      if item.label then
        return item.label
      end
      -- the name first, the first message after it as a hint (both searchable)
      local prompt = #item.prompt > 60 and item.prompt:sub(1, 60) .. "…" or item.prompt
      return string.format(
        "%s%s  %s",
        os.date("%m-%d %H:%M", item.mtime),
        item.open and " (open in a tab)" or "",
        item.title and (item.title .. "  ·  " .. prompt) or prompt
      )
    end,
  }, function(choice)
    if not choice then
      return done(nil)
    end
    done(choice.session or vim.fn.system({ "uuidgen" }):lower():gsub("%s", ""))
  end)
end

-- The @newcl; block the cursor is on: { first, last, text }, 0-based rows
local function new_block_at_cursor(buf)
  local row = api.nvim_win_get_cursor(0)[1] - 1
  local start = row
  while start >= 0 do
    local line = line_at(buf, start)
    if parse_new(line) then
      break
    end
    if blank(line) or line:match("^#") or is_prompt(line) then
      return nil
    end
    start = start - 1
  end
  if start < 0 then
    return nil
  end
  local text, need, indent = parse_new(line_at(buf, start))
  local parts, last, count = { text }, start, api.nvim_buf_line_count(buf)
  while last + 1 < count do
    local next_line = line_at(buf, last + 1)
    if is_prompt(next_line) or parse_new(next_line) or not continues(next_line, need, indent) then
      break
    end
    last = last + 1
    table.insert(parts, next_line)
  end
  if row > last then
    return nil
  end
  return { first = start, last = last, text = vim.trim((table.concat(parts, " "):gsub("%s+", " "))) }
end

-- ─── new ideas go to today's daily note ────────────────────────────────────

-- Today's daily note when buf is another day's daily note (same daily
-- folder, personal, private or work); nil for today's note and for other notes
local function today_note_for(buf)
  local path = vim.fs.normalize(api.nvim_buf_get_name(buf))
  if not vim.fn.fnamemodify(path, ":t"):match("^%d%d%d%d%-%d%d%-%d%d") then
    return nil
  end
  local daily_note = require("config.modules.daily_note")
  local function check(dir)
    dir = dir and vim.fs.normalize(dir)
    if dir and vim.startswith(path, dir .. "/") then
      local today = vim.fs.normalize(daily_note.today_path(dir))
      return today ~= path and today or false
    end
  end
  local found = check(daily_note.personal_dir)
  if found == nil then
    found = check(daily_note.private_dir)
  end
  if found == nil then
    found = check(daily_note.read_work_env_path("WORK_DAILY_NOTE_DIR"))
  end
  return found or nil
end

-- path relative to dir, "./" or "../" first like img-clip writes them
local function relative_to(dir, path)
  local a = vim.split(dir, "/", { trimempty = true })
  local b = vim.split(path, "/", { trimempty = true })
  local i = 1
  while i <= #a and i <= #b and a[i] == b[i] do
    i = i + 1
  end
  local parts = {}
  for _ = i, #a do
    table.insert(parts, "..")
  end
  for j = i, #b do
    table.insert(parts, b[j])
  end
  local rel = table.concat(parts, "/")
  return vim.startswith(rel, "../") and rel or ("./" .. rel)
end

-- Image links of lines moving to a note in another folder (another month),
-- so they still point at the same files
local function rebase_images(lines, from_dir, to_dir)
  if from_dir == to_dir then
    return lines
  end
  return vim.tbl_map(function(line)
    return (
      line:gsub("(!%[[^%]]*%]%()([^)%s]+)", function(prefix, target)
        if target:match("^%a+://") or target:match("^[/~]") then
          return prefix .. target
        end
        return prefix .. relative_to(to_dir, vim.fs.normalize(from_dir .. "/" .. target))
      end)
    )
  end, lines)
end

-- A note in a buffer (today's is made from the daily skeleton if missing)
local function load_note(path)
  require("config.modules.daily_note").ensure(path)
  local buf = vim.fn.bufadd(path)
  vim.fn.bufload(buf)
  vim.bo[buf].buflisted = true
  return buf
end

-- Lines at the end of a note after one blank line; the 0-based row of the first
local function append_to_note(buf, new)
  local row = api.nvim_buf_line_count(buf) - 1
  while row > 0 and blank(line_at(buf, row)) do
    row = row - 1
  end
  -- ends in a blank line, as the formatter leaves a note: a folded last idea
  -- draws its tag and status there (draw_tags) before the note is saved
  api.nvim_buf_set_lines(buf, row + 1, -1, false, vim.list_extend(vim.list_extend({ "" }, new), { "" }))
  return row + 2
end

local function save_note(buf)
  api.nvim_buf_call(buf, function()
    vim.cmd("silent! update")
  end)
end

-- The note in this window on a heading, unfolded
local function show_heading(buf, row)
  api.nvim_win_set_buf(0, buf)
  api.nvim_win_set_cursor(0, { row + 1, 0 })
  vim.cmd("normal! zvzt")
end

-- A new idea in another day's daily note moves to the end of today's before
-- its first run, the idea starts today. Returns where it is now
local function move_to_today(buf, sec)
  local today = today_note_for(buf)
  if not today then
    return buf, sec
  end
  local last = sec.last
  while last > sec.head and blank(line_at(buf, last)) do
    last = last - 1
  end
  local from_dir = vim.fs.dirname(api.nvim_buf_get_name(buf))
  local lines = rebase_images(lines_of(buf, sec.head, last + 1), from_dir, vim.fs.dirname(today))
  local target = load_note(today)
  -- the placeholder stays unique in today's note, Claude renames it anyway
  lines[1] = "## " .. unique_new_title(target)
  api.nvim_buf_set_lines(buf, sec.head, last + 1, false, {})
  squeeze_blank(buf, math.min(sec.head, api.nvim_buf_line_count(buf) - 1))
  save_note(buf)
  local head = append_to_note(target, lines)
  save_note(target)
  show_heading(target, head)
  vim.notify("Moved to today's note, " .. vim.fn.fnamemodify(today, ":t:r"), vim.log.levels.INFO, { title = "Claude" })
  return target, section(target, head)
end

-- ─── archive ───────────────────────────────────────────────────────────────
--
-- Finished ideas clutter the daily note, so they move to an archive file next
-- to it (2026-11-26-Thursday-archive.md), the same folder so image links
-- still work. Their hidden line goes with them, so <leader>ah still finds
-- them (tagged archived). <leader>aA archives every done idea of the note,
-- <leader>au archives the idea under the cursor, or in the archive file puts
-- it back at the end of its note. A new @cl; in an archived idea moves it
-- back before it runs (M.summon), live work is always in the daily note

local archive_suffix = "-archive.md"

local function is_archive(path)
  return vim.endswith(path, archive_suffix)
end

local function archive_of(note)
  return note:gsub("%.md$", "") .. archive_suffix
end

local function note_of(archive)
  return archive:sub(1, -#archive_suffix - 1) .. ".md"
end

-- The idea's section in a note by its session, wherever its heading is now
local function find_section(buf, session)
  for _, h in ipairs(headings(buf)) do
    local sec = h.level == 2 and section(buf, h.row)
    if sec and sec.meta and sec.meta.session == session then
      return sec
    end
  end
end

-- A reload from disk (autocmds.lua's checktime timer, after voice-inbox
-- added a task from my phone) puts the note back without moving extmarks:
-- with lines added above an idea, a sent prompt's mark stays on its old rows,
-- now the lines above the prompt. When the run ended log_prompts deleted
-- those: the idea's hidden line and the first lines of its prompt, so 3
-- ideas lost their repo and status (2026-12-06). So a mark that isn't on the
-- first line of a prompt anymore goes back to its prompt, found by its text
-- (the nearest one with it), and follows its length. One that's gone from
-- the note (or I edited it while Claude worked) loses its mark: log_prompts
-- logs the text it was sent with without deleting anything, and an edited
-- one goes out again as a new prompt when the run ends
function sent.reanchor(idea)
  if #idea.inflight == 0 or not (idea.buf and api.nvim_buf_is_valid(idea.buf)) then
    return
  end
  local sec = find_section(idea.buf, idea.session)
  -- its heading's mark went off it the same way (restore_status puts it back
  -- too, but log_prompts finds the section by it right after this)
  if sec and head_row(idea) ~= sec.head then
    pcall(api.nvim_buf_del_extmark, idea.buf, ns_head, idea.head_mark)
    idea.head_mark = api.nvim_buf_set_extmark(idea.buf, ns_head, sec.head, 0, {})
  end
  local blocks = sec and prompt_blocks(idea.buf, sec) or {}
  local starts, taken, found = {}, {}, {}
  for _, p in ipairs(idea.inflight) do
    starts[p] = mark_range(idea.buf, ns_prompt, p.mark)
  end
  -- 1. still on its prompt; 2. its prompt elsewhere, the nearest one
  local function match(p, ok)
    local first, best = starts[p], nil
    for i, b in ipairs(blocks) do
      if
        not taken[i]
        and (b.follows ~= nil) == (p.follows ~= nil)
        and ok(b, first)
        and (not best or math.abs(b.first - (first or 0)) < math.abs(blocks[best].first - (first or 0)))
      then
        best = i
      end
    end
    if best then
      taken[best], found[p] = true, blocks[best]
    end
  end
  for pass = 1, 2 do
    for _, p in ipairs(idea.inflight) do
      if p.mark and not found[p] then
        match(p, function(b, first)
          return b.text == p.text and (pass == 2 or b.first == first)
        end)
      end
    end
  end
  for _, p in ipairs(idea.inflight) do
    local b = found[p]
    local first, last = mark_range(idea.buf, ns_prompt, p.mark)
    if p.mark and not (b and b.first == first and b.last == last) then
      pcall(api.nvim_buf_del_extmark, idea.buf, ns_prompt, p.mark)
      p.mark = b and sent.mark(idea.buf, b.first, b.last) or nil
    end
  end
end

-- Why an idea can't move now, nil when it can. all: only done ones
local function cant_move(buf, sec, all)
  local idea = ideas[sec.meta.session]
  if idea and idea.job then
    return "running"
  elseif idea and #idea_requests(idea) > 0 then
    return "question waiting"
  elseif #prompt_blocks(buf, sec) > 0 then
    return "@cl; lines not sent"
  elseif all and not (idea and idea.status == "done") then
    return "not done"
  end
end

-- Takes the section out of the note, its lines without the trailing blanks
local function cut_section(buf, sec)
  local last = sec.last
  while last > sec.head and blank(line_at(buf, last)) do
    last = last - 1
  end
  local lines = lines_of(buf, sec.head, last + 1)
  api.nvim_buf_set_lines(buf, sec.head, last + 1, false, {})
  squeeze_blank(buf, math.min(sec.head, api.nvim_buf_line_count(buf) - 1))
  return lines
end

-- The ideas known to Neovim follow their sections to the other note, the
-- head extmark left behind would point at whatever moved into its row
local function follow(sessions, from, to)
  for _, session in ipairs(sessions) do
    local idea = ideas[session]
    local sec = find_section(to, session)
    if idea and sec then
      if idea.head_mark and api.nvim_buf_is_valid(idea.buf) then
        pcall(api.nvim_buf_del_extmark, idea.buf, ns_head, idea.head_mark)
      end
      idea.head_mark = nil
      idea_for(to, sec)
      render(idea)
    end
  end
  conceal_meta(from)
  conceal_meta(to)
end

local function load_archive(note)
  local path = archive_of(note)
  if vim.fn.filereadable(path) == 0 then
    vim.fn.writefile({ "# " .. vim.fn.fnamemodify(path, ":t:r"), "" }, path)
  end
  local buf = vim.fn.bufadd(path)
  vim.fn.bufload(buf)
  return buf
end

-- Lines after the note's "## Daily Note" section (after its H1 without one)
function moves.insert_after_daily(note, lines)
  local first, last = 0, -1
  for _, h in ipairs(headings(note)) do
    if h.level == 2 and h.title == "Daily Note" then
      local sec = section(note, h.row)
      first, last = sec.head, sec.last
      break
    elseif h.level == 1 and last < 0 then
      first, last = h.row, h.row
    end
  end
  if last < 0 then
    api.nvim_buf_set_lines(note, 0, 0, false, vim.list_extend(lines, { "" }))
  else
    insert_after_text(note, first, last, lines)
  end
end

-- The "## Claude archive" H2 of the daily note: a wiki link to each idea in
-- the archive file, so the note shows what was worked on that day and
-- markdown-oxide can jump there. Always rebuilt from the archive's H2s, never
-- edited line by line, and gone with the last archived idea. It goes right
-- after "## Daily Note" (new ideas go to the end of the note)
local function rebuild_index(note, archive)
  for _, h in ipairs(headings(note)) do
    if h.level == 2 and h.title == index_title then
      cut_section(note, section(note, h.row))
      break
    end
  end
  local stem = vim.fn.fnamemodify(api.nvim_buf_get_name(archive), ":t:r")
  local lines = {}
  for _, h in ipairs(api.nvim_buf_is_valid(archive) and headings(archive) or {}) do
    if h.level == 2 then
      table.insert(lines, "- [[" .. stem .. "#" .. h.title .. "]]")
    end
  end
  if #lines == 0 then
    return
  end
  table.insert(lines, 1, "## " .. index_title)
  table.insert(lines, 2, "")
  moves.insert_after_daily(note, lines)
end

-- Ideas that moved to another day's note (an old idea I summon, or unarchive,
-- goes to today's) leave a wiki link in a "## Claude moved" H2 of the note
-- they left, so that day still shows what I worked on and markdown-oxide
-- jumps to where it went. Each move leaves one, the trail goes back to the
-- day it started (started= on its hidden line)
function moves.leave_link(note, title, target_path)
  local link = "- [[" .. vim.fn.fnamemodify(target_path, ":t:r") .. "#" .. title .. "]]"
  for _, h in ipairs(headings(note)) do
    if h.level == 2 and h.title == moves.title then
      -- under the last link, no blank line between them
      local sec = section(note, h.row)
      local row = sec.last
      while row > sec.head and blank(line_at(note, row)) do
        row = row - 1
      end
      local insert = row == sec.head and { "", link } or { link }
      if not blank(line_at(note, row + 1) or "") then
        table.insert(insert, "")
      end
      api.nvim_buf_set_lines(note, row + 1, row + 1, false, insert)
      return
    end
  end
  moves.insert_after_daily(note, { "## " .. moves.title, "", link })
end

-- Links to an idea follow it when it moves to another file (archived, back
-- from the archive, or to today's note): every [[old#Title]] or
-- [[old#Title|alias]] under the notes root becomes [[new#Title...]], so
-- markdown-oxide's gd still lands on it (2026-12-07, <leader>aN links ideas
-- that get archived later). Open notes change in their buffer and are
-- saved, the others on disk. Runs after the archive index is rebuilt, so the
-- index keeps what rebuild_index wrote
--
-- to_title: the heading was renamed instead, [[note#Old]] becomes
-- [[note#New]] (a placeholder Claude named, handlers.rename)
function moves.relink(old_path, new_path, title, to_title)
  local old = vim.fn.fnamemodify(old_path, ":t:r")
  local new = vim.fn.fnamemodify(new_path, ":t:r")
  to_title = to_title or title
  if old == new and title == to_title then
    return
  end
  local root = vim.fs.root(new_path, ".git") or vim.fs.dirname(new_path)
  local needle = "[[" .. old .. "#" .. title
  local found = vim
    .system({ "rg", "--files-with-matches", "--no-ignore", "--glob", "*.md", "-F", needle, root }, { text = true })
    :wait().stdout or ""
  local pattern = vim.pesc(needle) .. "([%]|])"
  local replacement = ("[[" .. new .. "#" .. to_title):gsub("%%", "%%%%") .. "%1"
  -- the rows that changed, so an open note keeps the marks on its other
  -- lines (headings, sent prompts)
  local function rewrite(lines)
    local changed = {}
    for i, line in ipairs(lines) do
      local new_line, n = line:gsub(pattern, replacement)
      if n > 0 then
        lines[i] = new_line
        table.insert(changed, i)
      end
    end
    return #changed > 0 and changed or nil
  end
  -- a request Claude is working on keeps the text it was sent with, and
  -- sent.reanchor finds it by that text when the run ends: a link in it
  -- rewritten here made it look edited, so it was logged and sent again
  -- (2026-12-13, archiving part 1 while part 2's request with its Context
  -- link was out). Its saved text follows the link too
  for _, idea in pairs(ideas) do
    for _, p in ipairs(idea.inflight or {}) do
      p.text = p.text:gsub(pattern, replacement)
    end
  end
  for file in found:gmatch("[^\n]+") do
    -- real paths: a buffer's name and rg's can differ by a symlink
    local path, buf = vim.uv.fs_realpath(file), nil
    for _, b in ipairs(api.nvim_list_bufs()) do
      if api.nvim_buf_is_loaded(b) and vim.uv.fs_realpath(api.nvim_buf_get_name(b)) == path then
        buf = b
        break
      end
    end
    if buf then
      local lines = lines_of(buf, 0, -1)
      local changed = rewrite(lines)
      if changed then
        for _, i in ipairs(changed) do
          api.nvim_buf_set_text(buf, i - 1, 0, i - 1, #line_at(buf, i - 1), { lines[i] })
        end
        save_note(buf)
      end
    else
      local lines = vim.fn.readfile(file)
      if rewrite(lines) then
        vim.fn.writefile(lines, file)
      end
    end
  end
end

-- Bookkeeping once an idea is in another day's note: its start date (the
-- note it left, for ideas from before started=), the day of the runs it
-- already has, and the link in the note it left (own: that daily note)
function moves.after_move(own, target, target_path, session, title)
  local day = moves.note_date(api.nvim_buf_get_name(own))
  local sec = find_section(target, session)
  if day and sec and sec.meta_row then
    if not sec.meta.started then
      moves.set_meta(target, sec.meta_row, "started", day)
    end
    moves.date_log(target, section(target, sec.head), day)
  end
  moves.leave_link(own, title, target_path)
end

-- Moves the sections (the note's order) to the end of the archive file
local function archive_sections(buf, secs)
  local note = api.nvim_buf_get_name(buf)
  local archive = load_archive(note)
  local moved, sessions, titles = {}, {}, {}
  table.sort(secs, function(a, b)
    return a.head > b.head
  end)
  -- bottom up, so the rows above don't shift
  for _, sec in ipairs(secs) do
    table.insert(moved, 1, cut_section(buf, sec))
    table.insert(sessions, sec.meta.session)
    table.insert(titles, sec.title)
  end
  local lines = {}
  for i, block in ipairs(moved) do
    if i > 1 then
      table.insert(lines, "")
    end
    vim.list_extend(lines, block)
  end
  append_to_note(archive, lines)
  rebuild_index(buf, archive)
  save_note(archive)
  save_note(buf)
  for _, title in ipairs(titles) do
    moves.relink(note, api.nvim_buf_get_name(archive), title)
  end
  follow(sessions, buf, archive)
end

-- Puts the archived section at the end of today's daily note, where I work
-- now (its own note when it isn't a daily note), with its image links
-- rewritten for that folder. Its own day's index drops it, <leader>ah still
-- finds it. Returns the target buffer and the section there
local function unarchive_section(archive, sec)
  local path = api.nvim_buf_get_name(archive)
  local own = vim.fn.bufadd(note_of(path))
  vim.fn.bufload(own)
  local target_path = today_note_for(archive) or note_of(path)
  local target = target_path == note_of(path) and own or load_note(target_path)
  local lines = rebase_images(cut_section(archive, sec), vim.fs.dirname(path), vim.fs.dirname(target_path))
  append_to_note(target, lines)
  rebuild_index(own, archive)
  if own ~= target then
    moves.after_move(own, target, target_path, sec.meta.session, sec.title)
  end
  save_note(target)
  save_note(own)
  save_note(archive)
  moves.relink(path, target_path, sec.title)
  follow({ sec.meta.session }, archive, target)
  if own ~= target then
    conceal_meta(own)
  end
  return target, find_section(target, sec.meta.session)
end

-- The archive file goes once its last idea is back in the note
local function drop_if_empty(archive, note)
  for _, h in ipairs(headings(archive)) do
    if h.level == 2 then
      return
    end
  end
  for _, win in ipairs(vim.fn.win_findbuf(archive)) do
    api.nvim_win_set_buf(win, note)
  end
  vim.fn.delete(api.nvim_buf_get_name(archive))
  pcall(api.nvim_buf_delete, archive, { force = true })
end

-- Unarchives and shows the idea in its note, nil when it can't move
local function unarchive(archive, sec)
  local why = cant_move(archive, sec, false)
  -- an archived idea with new @cl; lines goes back to run them
  if why and why ~= "@cl; lines not sent" then
    vim.notify(sec.title .. ": " .. why, vim.log.levels.WARN, { title = "Claude" })
    return nil
  end
  local note, moved = unarchive_section(archive, sec)
  if not moved then
    return nil
  end
  show_heading(note, moved.head)
  drop_if_empty(archive, note)
  return note, moved
end

-- An idea I summon in another day's daily note moves to the end of today's
-- first, so the work I do today is in today's note and I don't jump between
-- notes. The note it left keeps a link to it (after_move). A running idea,
-- or one with a question waiting, runs where it is. stay: the window keeps
-- what it shows (a reply from the answer box). Returns where it is now
function moves.live_to_today(buf, sec, stay)
  local today = today_note_for(buf)
  local why = today and cant_move(buf, sec, false)
  if not today or (why and why ~= "@cl; lines not sent") then
    return buf, sec
  end
  local session, title = sec.meta.session, sec.title
  local from_dir = vim.fs.dirname(api.nvim_buf_get_name(buf))
  local lines = rebase_images(cut_section(buf, sec), from_dir, vim.fs.dirname(today))
  local target = load_note(today)
  append_to_note(target, lines)
  moves.after_move(buf, target, today, session, title)
  save_note(buf)
  save_note(target)
  moves.relink(api.nvim_buf_get_name(buf), today, title)
  follow({ session }, buf, target)
  local moved = find_section(target, session)
  if not moved then
    return buf, sec
  end
  if not stay then
    show_heading(target, moved.head)
  end
  vim.notify(title .. ": moved to today's note, " .. vim.fn.fnamemodify(today, ":t:r"), vim.log.levels.INFO, { title = "Claude" })
  return target, moved
end

-- <leader>aA: every done idea of this note to its archive file
function M.archive_all()
  local buf = api.nvim_get_current_buf()
  local path = api.nvim_buf_get_name(buf)
  if vim.bo[buf].filetype ~= "markdown" or path == "" or is_archive(path) then
    vim.notify("Archive from a daily note", vim.log.levels.WARN, { title = "Claude" })
    return
  end
  if vim.bo[buf].modified then
    vim.cmd("silent! write")
  end
  restore_status(buf)
  -- the ideas that stay, by why (cant_move), so the note says it: "1 not
  -- done stay" hid that a stopped idea marked done still had its @cl; line
  -- (2026-12-16)
  local secs, kept, whys = {}, 0, {}
  for _, h in ipairs(headings(buf)) do
    local sec = h.level == 2 and section(buf, h.row)
    if sec and sec.meta and sec.meta.session then
      local why = cant_move(buf, sec, true)
      if why then
        kept = kept + 1
        whys[why] = (whys[why] or 0) + 1
      else
        table.insert(secs, sec)
      end
    end
  end
  local stay = {}
  for _, why in ipairs({ "not done", "running", "question waiting", "@cl; lines not sent" }) do
    if whys[why] then
      table.insert(stay, string.format("%d %s", whys[why], why))
    end
  end
  stay = table.concat(stay, ", ")
  if #secs == 0 then
    -- archives from before the index get theirs here
    if vim.fn.filereadable(archive_of(path)) == 1 then
      rebuild_index(buf, load_archive(path))
      save_note(buf)
      conceal_meta(buf)
    end
    vim.notify("No done ideas to archive" .. (kept > 0 and " (stay: " .. stay .. ")" or ""), vim.log.levels.INFO, {
      title = "Claude",
    })
    return
  end
  archive_sections(buf, secs)
  vim.notify(
    string.format(
      "Archived %d idea%s to %s%s",
      #secs,
      #secs == 1 and "" or "s",
      vim.fn.fnamemodify(archive_of(path), ":t"),
      kept > 0 and ", stay: " .. stay or ""
    ),
    vim.log.levels.INFO,
    { title = "Claude" }
  )
end

-- <leader>au: the idea under the cursor to the archive, or back to its note
-- when I'm in the archive file
function M.archive_toggle()
  local buf = api.nvim_get_current_buf()
  local sec = section_at_cursor(buf)
  if not sec or not (sec.meta and sec.meta.session) then
    vim.notify("Put the cursor under an idea's H2", vim.log.levels.WARN, { title = "Claude" })
    return
  end
  if vim.bo[buf].modified then
    vim.cmd("silent! write")
  end
  if is_archive(api.nvim_buf_get_name(buf)) then
    if unarchive(buf, sec) then
      vim.notify("Unarchived " .. sec.title, vim.log.levels.INFO, { title = "Claude" })
    end
    return
  end
  local why = cant_move(buf, sec, false)
  if why then
    vim.notify(sec.title .. ": " .. why .. ", not archived", vim.log.levels.WARN, { title = "Claude" })
    return
  end
  archive_sections(buf, { sec })
  vim.notify("Archived " .. sec.title, vim.log.levels.INFO, { title = "Claude" })
end

-- <leader>aa on "@newcl; <request>": pick the folder, then the request moves
-- under a new H2 at the end of the note as its @cl; line, in a new
-- conversation, and Claude names the heading first thing (system_prompt)
local function new_idea(buf, block)
  if block.text == "" then
    vim.notify("Write what you want after @newcl;", vim.log.levels.WARN, { title = "Claude" })
    return
  end
  -- the lines can move while the picker is open
  local mark = api.nvim_buf_set_extmark(buf, ns_prompt, block.first, 0, {
    end_row = block.last,
    end_col = #line_at(buf, block.last),
    right_gravity = false,
    end_right_gravity = true,
  })
  vim.ui.select(folders(api.nvim_buf_get_name(buf)), {
    prompt = "Where does the new idea work?",
    snacks = pick_order.folders,
    format_item = function(item)
      return item.label == "This note only" and item.label
        or string.format("%-28s %s", item.label, vim.fn.fnamemodify(item.path, ":~"))
    end,
  }, function(choice)
    local first, last = mark_range(buf, ns_prompt, mark)
    api.nvim_buf_del_extmark(buf, ns_prompt, mark)
    -- cancelled: the note stays as it was
    if not choice or not first then
      return
    end
    pcall(vim.system, { "zoxide", "add", "--", choice.path })
    api.nvim_buf_set_lines(buf, first, last + 1, false, {})
    squeeze_blank(buf, first)
    -- an @newcl; in another day's daily note starts its idea in today's
    local today = today_note_for(buf)
    local target = today and load_note(today) or buf
    local request = rebase_images(
      { "- @cl; " .. block.text },
      vim.fs.dirname(api.nvim_buf_get_name(buf)),
      vim.fs.dirname(api.nvim_buf_get_name(target))
    )[1]
    local session = vim.fn.system({ "uuidgen" }):lower():gsub("%s", "")
    -- a placeholder no other heading has, Claude renames it
    local head = append_to_note(target, {
      "## " .. unique_new_title(target),
      string.format(
        "<!-- claude session=%s cwd=%s started=%s -->",
        session,
        vim.fn.fnamemodify(choice.path, ":~"),
        os.date("%F")
      ),
      "",
      request,
    })
    conceal_meta(target)
    if target ~= buf then
      save_note(buf)
      save_note(target)
      show_heading(target, head)
    end
    local sec = section(target, head)
    if sec and sec.meta then
      dispatch(idea_for(target, sec))
    end
  end)
end

-- Whether the cursor is on something summon would send: an @newcl; block,
-- or an idea's H2 (not Daily Note) with @claude lines in it. Ctrl-s sends
-- then and saves everywhere else (config/keymaps.lua). Only reads the buffer
function M.can_send(buf)
  buf = buf or api.nvim_get_current_buf()
  if vim.bo[buf].filetype ~= "markdown" or api.nvim_buf_get_name(buf) == "" then
    return false
  end
  if new_block_at_cursor(buf) then
    return true
  end
  local sec = section_at_cursor(buf)
  return sec ~= nil and not skip_titles[sec.title] and #prompt_blocks(buf, sec) > 0
end

function M.summon()
  acknowledge()
  local buf = api.nvim_get_current_buf()
  if vim.bo[buf].filetype ~= "markdown" or api.nvim_buf_get_name(buf) == "" then
    vim.notify("Summon Claude from a heading of a markdown note", vim.log.levels.WARN, { title = "Claude" })
    return
  end
  -- Save first: saving formats the note (LazyVim's autoformat, like my
  -- auto-save does before it writes), which indents a line I typed after an
  -- automatic wrap under its bullet. Before auto-save gets to it, that line
  -- sits at column 0 and falls out of its prompt
  if vim.bo[buf].modified then
    vim.cmd("silent! write")
  end
  local block = new_block_at_cursor(buf)
  if block then
    new_idea(buf, block)
    return
  end
  local sec = section_at_cursor(buf)
  if not sec or skip_titles[sec.title] then
    vim.notify("Put the cursor under an idea's H2 (not Daily Note)", vim.log.levels.WARN, { title = "Claude" })
    return
  end
  if sec.meta and sec.meta.session then
    -- an archived idea runs back in its daily note
    if is_archive(api.nvim_buf_get_name(buf)) then
      buf, sec = unarchive(buf, sec)
      if not buf then
        return
      end
    else
      -- and one in another day's daily note runs in today's
      buf, sec = moves.live_to_today(buf, sec)
    end
    local idea = idea_for(buf, sec)
    -- I go on with new lines: the last answer, still waiting to pop up,
    -- doesn't open over them anymore (K shows it). Not in dispatch: lines
    -- finish sends by itself come right after an answer I haven't seen
    if not idea.job and #pending_blocks(idea, sec) > 0 then
      saved.unqueue(idea)
    end
    dispatch(idea)
    return
  end
  -- an idea that lost its hidden line (it has a Claude log) can be
  -- reconnected without a prompt: the pickers, then nothing is sent
  if #prompt_blocks(buf, sec) == 0 and not sec.log_row then
    vim.notify("Write an @cl; line under this heading first", vim.log.levels.WARN, { title = "Claude" })
    return
  end
  -- a new idea written in another day's daily note starts in today's
  if vim.startswith(sec.title, new_title) then
    buf, sec = move_to_today(buf, sec)
  end
  -- the heading can move while the picker is open
  local mark = api.nvim_buf_set_extmark(buf, ns_head, sec.head, 0, {})
  vim.ui.select(folders(api.nvim_buf_get_name(buf)), {
    prompt = 'Where does "' .. sec.title .. '" work?',
    snacks = pick_order.folders,
    format_item = function(item)
      return item.label == "This note only" and item.label
        or string.format("%-28s %s", item.label, vim.fn.fnamemodify(item.path, ":~"))
    end,
  }, function(choice)
    if not choice then
      api.nvim_buf_del_extmark(buf, ns_head, mark)
      return
    end
    -- folders picked for ideas climb in zoxide, like the kitty zoxide picker
    pcall(vim.system, { "zoxide", "add", "--", choice.path })
    -- the first picker has to close before the next one opens
    -- a new idea (;newcl, <leader>aH) is always a new conversation, no
    -- second picker
    local pick = pick_conversation
    if moves.unstarted(sec) then
      pick = function(_, _, done)
        done((vim.fn.system({ "uuidgen" }):lower():gsub("%s", "")))
      end
    end
    vim.schedule(function()
      pick(choice.path, sec.title, function(session)
        local row = api.nvim_buf_get_extmark_by_id(buf, ns_head, mark, {})[1]
        api.nvim_buf_del_extmark(buf, ns_head, mark)
        if not session or not row then
          return
        end
        local line = string.format(
          "<!-- claude session=%s cwd=%s started=%s -->",
          session,
          vim.fn.fnamemodify(choice.path, ":~"),
          os.date("%F")
        )
        api.nvim_buf_set_lines(buf, row + 1, row + 1, false, { line })
        conceal_meta(buf)
        local fresh = section(buf, row)
        if fresh and fresh.meta then
          if #prompt_blocks(buf, fresh) > 0 then
            dispatch(idea_for(buf, fresh))
          else
            idea_for(buf, fresh)
            restore_status(buf)
            vim.notify("Reconnected " .. fresh.title, vim.log.levels.INFO, { title = "Claude" })
          end
        end
      end)
    end)
  end)
end

-- ─── conversation sidebar ──────────────────────────────────────────────────
--
-- One header per idea of the note, in the note's order, with its live status
-- after it. Enter on a header shows or hides that idea's conversation
-- (several can be open): newest run on top and its steps newest first, the
-- latest 3 runs until its "▸ N older runs" line is opened. zk hides them
-- all, zu shows them all

local transcript = require("config.modules.claude_transcript")
local ns_panel = api.nvim_create_namespace("claude_ideas_panel")
local ns_panel_status = api.nvim_create_namespace("claude_ideas_panel_status")
local runs_shown = 3
-- buf, win, timer, note (buffer whose ideas it shows), note_tick, sig,
-- ideas (in note order), open = { [session] = true }, more = { [session] =
-- true } (older runs shown), steps = { [first item of a run] = true|false }
-- (its steps shown or hidden, by default shown only while it works), states = { [session] = claude_transcript state },
-- expanded = { [tool id] = true }, rows = { [row] = { kind = "header" |
-- "tool" | "older", idea, item } }, layout = { [session] = { head, len,
-- grow (rows below the header where the newest run gets new lines), turns } }
-- The sidebar and the float (<leader>af) are both such a view; the float
-- also has only (the session it shows) and fit (sizes it to its text)
local function new_view()
  return { ideas = {}, open = {}, more = {}, steps = {}, states = {}, expanded = {}, rows = {}, layout = {} }
end
local panel = new_view()
local float = new_view()

local function view_open(v)
  return v.win ~= nil and api.nvim_win_is_valid(v.win)
end

local function panel_open()
  return view_open(panel)
end

-- The idea of the H2 under the cursor, also one not summoned since Neovim
-- started (its hidden line has the session)
local function idea_at_cursor()
  local buf = api.nvim_get_current_buf()
  if buf == panel.buf or vim.bo[buf].filetype ~= "markdown" then
    return nil
  end
  local sec = section_at_cursor(buf)
  if sec and sec.meta and sec.meta.session then
    return idea_for(buf, sec)
  end
end

-- The ideas of a note, in the order of their H2s
local function note_ideas(buf)
  local list = {}
  if not (buf and api.nvim_buf_is_valid(buf)) then
    return list
  end
  for _, h in ipairs(headings(buf)) do
    local sec = h.level == 2 and section(buf, h.row)
    if sec and sec.meta and sec.meta.session then
      table.insert(list, idea_for(buf, sec))
    end
  end
  return list
end

-- What the headers show, to know when they need drawing again
local function ideas_signature(list)
  local parts = {}
  for _, idea in ipairs(list) do
    table.insert(parts, idea.session .. "\0" .. idea.title .. "\0" .. idea.cwd)
  end
  return table.concat(parts, "\n")
end

-- The idea's conversation, read the first time it's shown
local function view_state(v, idea)
  local state = v.states[idea.session]
  if not state then
    local path = transcript.path(idea.session)
    if not path then
      return nil
    end
    state = transcript.new(path)
    transcript.update(state)
    v.states[idea.session] = state
  end
  return state
end

local function panel_winbar()
  if panel_open() and api.nvim_buf_is_valid(panel.note) then
    local name = vim.fn.fnamemodify(api.nvim_buf_get_name(panel.note), ":t:r"):gsub("%%", "%%%%")
    vim.wo[panel.win].winbar = " %#Title#Claude ideas%#Comment# · " .. name
  end
end

-- Each header's status after its title, redrawn on its own every tick so a
-- running timer doesn't redraw the conversations
local function view_status(v)
  if not view_open(v) then
    return
  end
  api.nvim_buf_clear_namespace(v.buf, ns_panel_status, 0, -1)
  for row, r in pairs(v.rows) do
    if r.kind == "header" then
      local text, hl = idea_status(r.idea)
      if text then
        api.nvim_buf_set_extmark(v.buf, ns_panel_status, row - 1, 0, {
          virt_text = { { "  " .. text, hl } },
          virt_text_pos = "eol",
        })
      end
    end
  end
end

-- The conversation split into runs, each starting with my prompts (several
-- @claude lines sent together are one run), oldest first
local function panel_turns(items)
  local turns, turn = {}, nil
  for i, item in ipairs(items) do
    if not turn or (item.kind == "you" and items[i - 1].kind ~= "you") then
      turn = {}
      table.insert(turns, turn)
    end
    table.insert(turn, item)
  end
  return turns
end

local function prompt_time(at)
  if not at then
    return ""
  end
  return " · " .. os.date(os.date("%F", at) == os.date("%F") and "%H:%M" or "%m-%d %H:%M", at)
end

-- keep = leave the view alone (Enter on a tool call). Otherwise the cursor
-- stays on the same text of the idea it's in while lines come in above it
local function view_render(v, keep)
  if not view_open(v) then
    return
  end
  local lines, hls, rows, layout = {}, {}, {}, {}
  -- a buffer line can't hold a newline: text with one (a multi-line
  -- ask_user question, a label) takes one line per piece
  local function push(line, hl)
    for _, l in ipairs(vim.split(line, "\n", { plain = true })) do
      table.insert(lines, l)
      hls[#lines] = hl
    end
  end

  local function push_item(item)
    if item.kind == "you" then
      push("you" .. prompt_time(item.at), "ClaudeIdeasYouHead")
      for _, l in ipairs(vim.split(item.text, "\n", { plain = true })) do
        push(l, "ClaudeIdeasYou")
      end
    elseif item.kind == "claude" then
      for _, l in ipairs(vim.split(item.text, "\n", { plain = true })) do
        push(l)
      end
    elseif item.kind == "note" then
      push(item.text, "Comment")
    elseif item.kind == "ask" then
      local function answer_lines(answer)
        for _, l in ipairs(vim.split(answer, "\n", { plain = true })) do
          push("  → " .. l, item.is_error and "ClaudeIdeasError" or "ClaudeIdeasDone")
        end
      end
      -- each answer under its question, or the whole reply after them all
      local paired = item.answers and #item.answers == #item.questions
      for i, q in ipairs(item.questions) do
        -- its lines under the first one line up after the ●
        push("● " .. q:gsub("\n([^\n])", "\n  %1"), "ClaudeIdeasQuestion")
        if paired then
          answer_lines(item.answers[i])
        end
      end
      if not item.answers then
        push("  → waiting for you", "ClaudeIdeasQuestion")
      elseif not paired then
        answer_lines(item.answers[1])
      end
    else
      local open = v.expanded[item.id]
      push(
        (open and "▾ " or "▸ ") .. item.label .. (item.is_error and "  (failed)" or ""),
        item.is_error and "ClaudeIdeasError" or "Comment"
      )
      rows[#lines] = { kind = "tool", item = item }
      if open then
        local detail, lang = transcript.detail(item)
        -- four backticks, so ``` in a result doesn't end the block
        push("````" .. lang)
        for _, l in ipairs(detail) do
          push(l)
        end
        push("````")
      end
    end
  end

  if #v.ideas == 0 then
    push("No Claude ideas in this note yet", "Comment")
  end
  for i, idea in ipairs(v.ideas) do
    if i > 1 then
      push("")
    end
    local open = v.open[idea.session]
    push(string.format("## %s %s · %s", open and "▾" or "▸", idea.title, vim.fn.fnamemodify(idea.cwd, ":t")))
    rows[#lines] = { kind = "header", idea = idea }
    local entry = { head = #lines, len = 0, grow = nil, turns = 0 }
    layout[idea.session] = entry
    if open then
      local state = view_state(v, idea)
      local turns = panel_turns(state and state.items or {})
      entry.turns = #turns
      push("")
      if #turns == 0 then
        push("Nothing yet, the conversation shows here once Claude starts on it", "Comment")
      end
      local more = v.more[idea.session]
      local oldest = more and 1 or math.max(1, #turns - runs_shown + 1)
      for t = #turns, oldest, -1 do
        if t < #turns then
          push("")
          push(string.rep("─", 40), "Comment")
          push("")
        end
        -- my prompts, Claude's final answer under them, then the steps it
        -- took (tool calls and its notes on the way) folded behind one line.
        -- A run still working shows its steps as they come
        local turn = turns[t]
        local first_step = 1
        while turn[first_step] and turn[first_step].kind == "you" do
          push_item(turn[first_step])
          first_step = first_step + 1
        end
        local running = t == #turns and idea.job ~= nil
        local last = turn[#turn]
        local answer = not running and #turn >= first_step and last.kind == "claude" and last or nil
        local steps = {}
        for j = first_step, #turn do
          if turn[j] ~= answer then
            table.insert(steps, turn[j])
          end
        end
        if answer then
          push("")
          push_item(answer)
        end
        if #steps > 0 then
          local open = v.steps[turn[1]]
          if open == nil then
            open = running
          end
          push("")
          push(
            string.format(
              "%s %d step%s%s",
              open and "▾" or "▸",
              #steps,
              #steps == 1 and "" or "s",
              (not answer and not running) and " · stopped before an answer" or ""
            ),
            "Comment"
          )
          rows[#lines] = { kind = "steps", turn = turn[1], open = open }
          if open then
            -- newest step first, right under this line: new ones come in here
            if t == #turns then
              entry.grow = #lines - entry.head
            end
            local prev
            for k = #steps, 1, -1 do
              local item = steps[k]
              -- tool calls in a row stay together, everything else gets a
              -- blank line
              if not (prev and prev.kind == "tool" and item.kind == "tool") then
                push("")
              end
              push_item(item)
              prev = item
            end
          end
        end
        if t == #turns then
          entry.grow = entry.grow or #lines - entry.head
        end
      end
      if #turns > runs_shown then
        push("")
        push(more and "▾ older runs, Enter hides them" or string.format("▸ %d older runs", oldest - 1), "Comment")
        rows[#lines] = { kind = "older", idea = idea }
      end
      entry.len = #lines - entry.head
    end
  end

  local buf, win = v.buf, v.win
  local cursor = api.nvim_win_get_cursor(win)
  local view = api.nvim_win_call(win, vim.fn.winsaveview)
  -- which idea the cursor is in, and how far below its header
  local anchor
  for session, old in pairs(v.layout) do
    if cursor[1] >= old.head and cursor[1] <= old.head + old.len then
      anchor = { session = session, offset = cursor[1] - old.head, old = old }
    end
  end

  vim.bo[buf].modifiable = true
  api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.bo[buf].modifiable = false
  api.nvim_buf_clear_namespace(buf, ns_panel, 0, -1)
  for row, hl in pairs(hls) do
    api.nvim_buf_set_extmark(buf, ns_panel, row - 1, 0, {
      end_row = row - 1,
      end_col = #lines[row],
      hl_group = hl,
      priority = 200,
    })
  end
  -- the float grows and shrinks with its text
  if v.fit then
    v.fit()
  end

  local new = anchor and layout[anchor.session]
  if not keep and new then
    local offset = anchor.offset
    -- the newest run gets new steps under its steps line (at its end before
    -- it has one), a new run comes in on top: when that is above the
    -- cursor, move down with it
    if offset > 0 and (new.turns ~= anchor.old.turns or offset > (anchor.old.grow or 0)) then
      offset = offset + (new.len - anchor.old.len)
    end
    local row = new.head + math.max(0, math.min(new.len, offset))
    view.topline = math.max(1, row - (cursor[1] - view.topline))
    view.lnum = row
  end
  view.lnum = math.max(1, math.min(#lines, view.lnum))
  view.topline = math.max(1, math.min(#lines, view.topline))
  api.nvim_win_call(win, function()
    vim.fn.winrestview(view)
  end)
  v.rows, v.layout = rows, layout
  view_status(v)
end

-- The note's ideas again when it changed (the float: only its own, a renamed
-- heading too), new messages of the open ideas, and the status after every
-- header, twice a second
local function view_tick(v)
  if not view_open(v) then
    if v.timer then
      v.timer:stop()
      v.timer:close()
      v.timer = nil
    end
    return
  end
  local changed = false
  if api.nvim_buf_is_valid(v.note) then
    local tick = api.nvim_buf_get_changedtick(v.note)
    if tick ~= v.note_tick then
      v.note_tick = tick
      local list = note_ideas(v.note)
      if v.only then
        list = vim.tbl_filter(function(idea)
          return idea.session == v.only
        end, list)
        -- its heading half typed over: keep showing it
        if #list == 0 then
          list = v.ideas
        end
      end
      local sig = ideas_signature(list)
      if sig ~= v.sig then
        v.ideas, v.sig, changed = list, sig, true
      end
    end
  end
  for _, idea in ipairs(v.ideas) do
    if v.open[idea.session] then
      local state = v.states[idea.session]
      if state then
        changed = transcript.update(state) or changed
      elseif view_state(v, idea) then
        -- a new conversation got its transcript
        changed = true
      end
    end
  end
  if changed then
    view_render(v)
  else
    view_status(v)
  end
end

local function view_timer(v)
  if not v.timer then
    v.timer = vim.uv.new_timer()
    v.timer:start(500, 500, vim.schedule_wrap(function()
      view_tick(v)
    end))
  end
end

-- The idea whose header or conversation the cursor is on
local function view_idea_at_cursor(v)
  local row = api.nvim_win_get_cursor(v.win)[1]
  for _, idea in ipairs(v.ideas) do
    local l = v.layout[idea.session]
    if l and row >= l.head and row <= l.head + l.len then
      return idea
    end
  end
end

-- The view's buffer, made the first time, with Enter, gh and q in it
local function view_buffer(v, name, what)
  if v.buf and api.nvim_buf_is_valid(v.buf) then
    return v.buf
  end
  local buf = api.nvim_create_buf(false, true)
  vim.bo[buf].bufhidden = "hide"
  -- not a file name, so nothing treats it as a note in the cwd
  api.nvim_buf_set_name(buf, name)
  -- Its own filetype with markdown colors from treesitter: as filetype
  -- markdown my LSPs, heading folds, render-markdown and auto-save all
  -- reacted to every redraw of thousands of lines and froze Neovim
  vim.bo[buf].filetype = "claude_conversation"
  pcall(vim.treesitter.start, buf, "markdown")
  vim.bo[buf].modifiable = false
  local function map(lhs, fn, desc)
    vim.keymap.set("n", lhs, fn, { buffer = buf, nowait = true, desc = desc })
  end
  map("<CR>", function()
    local r = v.rows[api.nvim_win_get_cursor(0)[1]]
    if not r then
      return
    end
    if r.kind == "header" then
      v.open[r.idea.session] = not v.open[r.idea.session] or nil
      view_render(v)
    elseif r.kind == "older" then
      v.more[r.idea.session] = not v.more[r.idea.session] or nil
      view_render(v, true)
    elseif r.kind == "steps" then
      v.steps[r.turn] = not r.open
      view_render(v, true)
    else
      v.expanded[r.item.id] = not v.expanded[r.item.id] or nil
      view_render(v, true)
    end
  end, "[P]Claude: show or hide a conversation, its steps, older runs or a tool call")
  map("q", function()
    api.nvim_win_close(0, true)
  end, "[P]Claude: close the " .. what)
  map("gh", function()
    local idea = view_idea_at_cursor(v)
    if idea then
      goto_idea(idea)
    end
  end, "[P]Claude: go to this idea's heading")
  v.buf = buf
  return buf
end

local function view_options(win)
  for option, value in pairs({
    wrap = true,
    linebreak = true,
    number = false,
    relativenumber = false,
    signcolumn = "no",
    foldcolumn = "0",
    statuscolumn = "",
    spell = false,
    cursorline = false,
    foldenable = false,
  }) do
    vim.wo[win][option] = value
  end
end

local function panel_buffer()
  local first = not (panel.buf and api.nvim_buf_is_valid(panel.buf))
  local buf = view_buffer(panel, "claude://conversation", "sidebar")
  if first then
    vim.keymap.set("n", "zk", function()
      panel.open = {}
      view_render(panel)
    end, { buffer = buf, nowait = true, desc = "[P]Claude: hide every conversation, headers only" })
    vim.keymap.set("n", "zu", function()
      for _, idea in ipairs(panel.ideas) do
        panel.open[idea.session] = true
      end
      view_render(panel)
    end, { buffer = buf, nowait = true, desc = "[P]Claude: show every conversation" })
  end
  return buf
end

-- Shows the ideas of a note, with idea's conversation open and its header on
-- top of the sidebar
local function panel_show(note, idea)
  if note ~= panel.note then
    panel.layout = {}
  end
  panel.note = note
  panel.note_tick = api.nvim_buf_get_changedtick(note)
  panel.ideas = note_ideas(note)
  panel.sig = ideas_signature(panel.ideas)
  if idea then
    panel.open[idea.session] = true
  end
  local buf = panel_buffer()
  if not panel_open() then
    -- far right, full height
    panel.win = api.nvim_open_win(buf, false, {
      split = "right",
      win = -1,
      width = math.min(63, math.floor(vim.o.columns * 0.36)),
    })
    view_options(panel.win)
    vim.wo[panel.win].winfixwidth = true
  end
  view_render(panel)
  local entry = idea and panel.layout[idea.session]
  if entry then
    api.nvim_win_call(panel.win, function()
      vim.fn.winrestview({ lnum = entry.head, col = 0, topline = entry.head })
    end)
  end
  panel_winbar()
  view_timer(panel)
  -- the cursor goes along, q (or <leader>al there) closes it and goes back
  api.nvim_set_current_win(panel.win)
end

-- <leader>al: the sidebar with every idea of this note, the one under the
-- cursor opened, and the cursor goes into it on that idea's header. Under an
-- idea while it's open: opens that one too and goes there; anywhere else
-- (the sidebar itself too) closes it
function M.conversation()
  acknowledge()
  local buf = api.nvim_get_current_buf()
  local target = idea_at_cursor()
  if panel_open() then
    if target then
      panel_show(buf, target)
    else
      api.nvim_win_close(panel.win, true)
    end
    return
  end
  local note = target and buf
  if not note and buf ~= panel.buf and vim.bo[buf].filetype == "markdown" and #note_ideas(buf) > 0 then
    note = buf
  end
  if not note then
    -- the note of the idea that works, else of the newest answer
    local pick
    for _, idea in pairs(ideas) do
      if api.nvim_buf_is_valid(idea.buf) then
        if idea.job then
          pick = idea
          break
        end
        if idea.last and (not pick or (pick.last and idea.last.at > pick.last.at)) then
          pick = idea
        end
      end
    end
    note = pick and pick.buf
  end
  if not note then
    vim.notify("No Claude ideas in this note", vim.log.levels.INFO, { title = "Claude" })
    return
  end
  panel_show(note, target)
end

-- <leader>af: only the idea under the cursor, its conversation in a float in
-- the middle of the screen, live like the sidebar (same Enter and gh). q or
-- Esc closes it, so does leaving it or <leader>af again
function M.float()
  acknowledge()
  if view_open(float) then
    api.nvim_win_close(float.win, true)
    return
  end
  local idea = idea_at_cursor()
  if not idea then
    vim.notify("Not in a Claude idea, put the cursor under its H2", vim.log.levels.INFO, { title = "Claude" })
    return
  end
  local note = api.nvim_get_current_buf()
  float.note, float.only = note, idea.session
  float.note_tick = api.nvim_buf_get_changedtick(note)
  float.ideas = { idea }
  float.sig = ideas_signature(float.ideas)
  float.open = { [idea.session] = true }
  float.layout = {}
  -- messages that came in while it was closed
  if float.states[idea.session] then
    transcript.update(float.states[idea.session])
  end
  local first = not (float.buf and api.nvim_buf_is_valid(float.buf))
  local buf = view_buffer(float, "claude://idea", "float")
  if first then
    vim.keymap.set("n", "<Esc>", function()
      api.nvim_win_close(0, true)
    end, { buffer = buf, nowait = true, desc = "[P]Claude: close the float" })
    -- it's a glance: going to another window closes it
    api.nvim_create_autocmd("WinLeave", {
      buffer = buf,
      callback = function()
        -- what came in while it was open, I read it there
        local shown = float.only and ideas[float.only]
        if shown then
          saved.saw(shown)
        end
        local win = float.win
        vim.schedule(function()
          if win and api.nvim_win_is_valid(win) and api.nvim_get_current_win() ~= win then
            api.nvim_win_close(win, true)
          end
        end)
      end,
    })
  end
  local width = math.min(90, math.floor(vim.o.columns * 0.72))
  local max_height = math.floor((vim.o.lines - vim.o.cmdheight) * 0.72)
  local function place(height)
    return {
      relative = "editor",
      width = width,
      height = height,
      row = math.floor((vim.o.lines - vim.o.cmdheight - height) / 2) - 1,
      col = math.floor((vim.o.columns - width) / 2),
    }
  end
  local config = place(max_height)
  config.border = "rounded"
  config.title = " Claude idea "
  config.title_pos = "center"
  config.footer = " Enter show/hide · gh heading · q close "
  config.footer_pos = "center"
  float.win = api.nvim_open_win(buf, true, config)
  view_options(float.win)
  float.fit = function()
    if not view_open(float) then
      return
    end
    local height = api.nvim_win_text_height(float.win, {}).all
    height = math.max(3, math.min(max_height, height))
    if height ~= api.nvim_win_get_height(float.win) then
      api.nvim_win_set_config(float.win, place(height))
    end
  end
  view_render(float)
  saved.saw(idea)
  api.nvim_win_set_cursor(float.win, { 1, 0 })
  view_timer(float)
end

-- ─── lualine ────────────────────────────────────────────────────────────────

local function shorten(text, max)
  return vim.fn.strchars(text) > max and (vim.fn.strcharpart(text, 0, max - 1) .. "…") or text
end

-- For lualine's Claude item: { text, kind } while a run works, waits for me
-- or finished with an answer I haven't closed yet, nil otherwise. kind is
-- question, working, done or error
function M.statusline()
  local req = requests[1]
  if req then
    return { text = "● question · " .. shorten(req.idea.title, 30), kind = "question" }
  end
  -- just how many run, even one: which idea, its timer and what it's doing
  -- are on its heading in the note already. blocked: ideas whose next file
  -- change waits for another idea of their repo
  local working, blocked = 0, 0
  for _, idea in pairs(ideas) do
    if idea.job then
      working = working + 1
      if idea.lock_wait then
        blocked = blocked + 1
      end
    end
  end
  if working > 0 then
    local waiting = blocked > 0 and string.format(" · %d waiting to write", blocked) or ""
    return { text = string.format("◐ %d working", working) .. waiting, kind = "working" }
  end
  local newest
  for _, idea in pairs(ideas) do
    if idea.last and not idea.last.seen and (not newest or idea.last.at > newest.last.at) then
      newest = idea
    end
  end
  if newest then
    local last = newest.last
    return {
      text = string.format(
        "%s %s · %s",
        last.failed and "✗ failed" or last.pending and "◷ pending" or "✓ done",
        os.date("%H:%M", last.at),
        shorten(newest.title, 30)
      ),
      kind = last.failed and "error" or last.pending and "pending" or "done",
    }
  end
end

-- Clicking lualine's item answers a waiting question, else opens the sidebar
function M.statusline_click()
  if #requests > 0 then
    M.answer()
  else
    M.conversation()
  end
end

-- ─── changes since the last run ────────────────────────────────────────────

-- <leader>ad: mini.diff's overlay (what <leader>go shows for git) against the
-- note as it was before the last run of the idea under the cursor (or the
-- newest run in this note): added lines green, removed ones red, ]h/[h jump
-- between changes. Again switches the note back to git. What I typed in the
-- note since that run started shows as a change too
function M.changes()
  local buf = api.nvim_get_current_buf()
  if not package.loaded["mini.diff"] then
    vim.notify("mini.diff isn't loaded", vim.log.levels.WARN, { title = "Claude" })
    return
  end
  local MiniDiff = require("mini.diff")
  if vim.b[buf].claude_ideas_diff then
    MiniDiff.disable(buf)
    vim.b[buf].minidiff_config = nil
    vim.b[buf].claude_ideas_diff = nil
    MiniDiff.enable(buf)
    vim.notify("Back to git changes", vim.log.levels.INFO, { title = "Claude" })
    return
  end
  local idea = idea_at_cursor()
  if not (idea and idea.snapshot) then
    idea = nil
    for _, other in pairs(ideas) do
      if other.buf == buf and other.snapshot and (not idea or other.snapshot.at > idea.snapshot.at) then
        idea = other
      end
    end
  end
  if not idea then
    vim.notify("No Claude run in this note since Neovim started", vim.log.levels.INFO, { title = "Claude" })
    return
  end
  -- a source that never sets the reference itself, so git doesn't replace it
  MiniDiff.disable(buf)
  vim.b[buf].minidiff_config = { source = MiniDiff.gen_source.none() }
  vim.b[buf].claude_ideas_diff = idea.session
  MiniDiff.enable(buf)
  MiniDiff.set_ref_text(buf, idea.snapshot.lines)
  if not MiniDiff.get_buf_data(buf).overlay then
    MiniDiff.toggle_overlay(buf)
  end
  vim.notify(
    string.format(
      "Changes since %s, before %s ran: ]h/[h jump, <leader>ad back to git",
      os.date("%H:%M", idea.snapshot.at),
      idea.title
    ),
    vim.log.levels.INFO,
    { title = "Claude" }
  )
end

-- ─── saved diffs of each run ───────────────────────────────────────────────

-- The runs of an idea with a diff, newest first: the one working right now
-- (live, its run_changes so far) and the saved ones (saved.save_run_diff)
function saved.idea_runs(idea)
  local runs = {}
  if idea.job and idea.snapshot then
    table.insert(runs, { at = idea.snapshot.at, live = true })
  end
  local dir = saved.dir .. "/" .. idea.session
  if vim.uv.fs_stat(dir) then
    local files = {}
    for name in vim.fs.dir(dir) do
      local y, mo, d, h, mi, se = name:match("^(%d+)%-(%d+)%-(%d+)_(%d+)%-(%d+)%-(%d+)%.diff$")
      if y then
        local at = os.time({ year = y, month = mo, day = d, hour = h, min = mi, sec = se })
        -- the live run is saved under the same name when it ends
        if not (runs[1] and runs[1].at == at) then
          table.insert(files, { at = at, file = dir .. "/" .. name })
        end
      end
    end
    table.sort(files, function(a, b)
      return a.at > b.at
    end)
    vim.list_extend(runs, files)
  end
  return runs
end

function saved.run_lines(idea, run)
  if run.live then
    return run_changes(idea) or { "Nothing changed yet" }
  end
  return vim.fn.readfile(run.file)
end

function saved.run_label(idea, run)
  return os.date("%m-%d %H:%M", run.at) .. (run.live and " (working)" or "")
end

-- A float with one run's diff, plain (V in a question draws it in delta): [ older run,
-- ] newer one, p picks one from the list (<leader>aG), q closes
function saved.show_run(idea, runs, i)
  local buf = api.nvim_create_buf(false, true)
  vim.bo[buf].bufhidden = "wipe"
  local width = math.min(110, vim.o.columns - 8)
  local height = math.max(3, vim.o.lines - 8)
  local win = api.nvim_open_win(buf, true, {
    relative = "editor",
    width = width,
    height = height,
    row = math.max(0, math.floor((vim.o.lines - height) / 2) - 1),
    col = math.floor((vim.o.columns - width) / 2),
    style = "minimal",
    border = "rounded",
    title = " " .. idea.title .. " ",
    title_pos = "left",
    footer = " [ older · ] newer · p pick · q close ",
    footer_pos = "right",
  })
  vim.wo[win].wrap = true
  local function draw()
    local run = runs[i]
    local lines = saved.run_lines(idea, run)
    vim.bo[buf].modifiable = true
    api.nvim_buf_set_lines(buf, 0, -1, false, lines)
    vim.bo[buf].modifiable = false
    vim.bo[buf].filetype = "diff"
    api.nvim_win_set_config(win, {
      title = string.format(" What %s's run of %s changed (%d/%d) ", idea.title, saved.run_label(idea, run), i, #runs),
      title_pos = "left",
      height = math.max(3, math.min(#lines, vim.o.lines - 8)),
    })
    api.nvim_win_set_cursor(win, { 1, 0 })
  end
  local function close()
    if api.nvim_win_is_valid(win) then
      api.nvim_win_close(win, true)
    end
  end
  local function step(by)
    local to = i + by
    if to < 1 or to > #runs then
      vim.notify(by > 0 and "No older run" or "No newer run", vim.log.levels.INFO, { title = "Claude" })
      return
    end
    i = to
    draw()
  end
  for lhs, fn in pairs({
    q = close,
    ["<Esc>"] = close,
    ["["] = function()
      step(1)
    end,
    ["]"] = function()
      step(-1)
    end,
    p = function()
      close()
      M.run_diffs()
    end,
  }) do
    vim.keymap.set("n", lhs, fn, { buffer = buf, nowait = true })
  end
  draw()
end

function saved.idea_with_runs()
  local idea = idea_at_cursor()
  if not idea then
    vim.notify("Put the cursor in a Claude idea", vim.log.levels.INFO, { title = "Claude" })
    return
  end
  local runs = saved.idea_runs(idea)
  if #runs == 0 then
    vim.notify(
      idea.title .. " has no saved diffs: they're saved when a run that changed something ends",
      vim.log.levels.INFO,
      { title = "Claude" }
    )
    return
  end
  return idea, runs
end

-- <leader>ag: what the last run of the idea under the cursor changed, its
-- section and files Claude edited (or the run working now, so far)
function M.run_diff()
  local idea, runs = saved.idea_with_runs()
  if idea then
    saved.show_run(idea, runs, 1)
  end
end

-- <leader>aG: every saved run of the idea under the cursor, the diff in the
-- preview, Enter opens it in the float
function M.run_diffs()
  local idea, runs = saved.idea_with_runs()
  if not idea then
    return
  end
  local items = {}
  for i, run in ipairs(runs) do
    local lines = saved.run_lines(idea, run)
    local files = {}
    for _, l in ipairs(lines) do
      local f = l:match("^%-%-%- (.+)$")
      if f and not vim.tbl_contains(files, f) then
        table.insert(files, f)
      end
    end
    table.insert(items, {
      idx = i,
      label = saved.run_label(idea, run),
      files = table.concat(files, ", "),
      text = saved.run_label(idea, run) .. " " .. table.concat(files, " "),
      preview = { text = table.concat(lines, "\n"), ft = "diff" },
    })
  end
  Snacks.picker({
    title = "Runs of " .. idea.title,
    items = items,
    preview = "preview",
    format = function(item)
      return {
        { item.label, "Title" },
        { "  " .. item.files, "Comment" },
      }
    end,
    matcher = { sort_empty = false, frecency = false },
    confirm = function(picker, item)
      picker:close()
      if item then
        saved.show_run(idea, runs, item.idx)
      end
    end,
  })
end

-- ;newcl: a new idea at the end of the note (today's daily note when typed
-- in another day's), the cursor after its "- @cl; "
-- to write the request (text, images, anything); <leader>aa then asks for
-- its folder and Claude names the heading. <leader>an does the same from
-- normal mode (opts.keymap): no typed line to remove, and it says so when the
-- buffer isn't markdown instead of doing nothing
local last_new_section = 0
function M.new_section(opts)
  opts = opts or {}
  local buf = api.nvim_get_current_buf()
  if vim.bo[buf].filetype ~= "markdown" then
    if opts.keymap then
      vim.notify("New idea only in a markdown note", vim.log.levels.WARN, { title = "Claude" })
    end
    return
  end
  -- a snippet's function can run twice, one heading per ;newcl
  if vim.uv.now() - last_new_section < 1000 then
    return
  end
  last_new_section = vim.uv.now()
  -- the line ;newcl was typed on goes when nothing else is on it, a bare
  -- list marker ("- " when the list continued) counts as nothing
  local row = api.nvim_win_get_cursor(0)[1] - 1
  local rest = line_at(buf, row):gsub("^%s*[-*+]%s*", ""):gsub("^%s*%d+[.)]%s*", ""):gsub("^%[.%]%s*", "")
  if not opts.keymap and blank(rest) then
    api.nvim_buf_set_lines(buf, row, row + 1, false, {})
    squeeze_blank(buf, math.min(row, api.nvim_buf_line_count(buf) - 1))
  end
  -- <leader>an on a task ("- [ ] text", open or done) moves it into the new
  -- idea: its text after "- @cl; ", its indented lines (wrapped text,
  -- details, images) under it, the task gone from where it was. In visual
  -- mode (opts.first/opts.last) every selected task moves: the first one is
  -- the request, the others plain "- text" bullets right under it at the
  -- same indent (no checkbox, no blank lines, so they go with the request)
  local moved = {}
  if opts.keymap and not opts.link then
    local task_pattern = "^(%s*)([-*+]%s+)%[.%]%s*(.-)%s*$"
    local first = opts.first or row
    local sel_last = opts.last or row
    while first < sel_last and not line_at(buf, first):match(task_pattern) do
      first = first + 1
    end
    local indent, _, text = line_at(buf, first):match(task_pattern)
    if indent then
      moved[1] = text
      -- the last selected line's wrapped text and details come along
      local last = sel_last
      while true do
        local next_line = line_at(buf, last + 1)
        if blank(next_line) or #next_line:match("^%s*") <= #indent then
          break
        end
        last = last + 1
      end
      for r = first + 1, last do
        local line = line_at(buf, r)
        if not blank(line) then
          line = line:sub(math.min(#indent, #line:match("^%s*")) + 1)
          -- a task at the first one's level loses its checkbox, nested
          -- ones are details and stay as they are
          local own, mark, task_text = line:match(task_pattern)
          if own == "" then
            line = mark .. task_text
          end
          moved[#moved + 1] = line
        end
      end
      api.nvim_buf_set_lines(buf, first, last + 1, false, {})
      squeeze_blank(buf, math.min(first, api.nvim_buf_line_count(buf) - 1))
    end
  end
  -- typed in another day's daily note, the idea starts in today's: I write
  -- the request there and pasted images go to today's image folder
  local today = today_note_for(buf)
  local target = today and load_note(today) or buf
  -- a bullet, the request goes on as more bullets of its group
  local body = { "- @cl; " .. (moved[1] or "") }
  vim.list_extend(body, vim.list_slice(moved, 2))
  -- <leader>aN: the idea I was in, under the request so it goes with it
  if opts.link then
    table.insert(body, "  - Context: " .. opts.link)
  end
  -- <leader>aH: what the old idea still had pending
  vim.list_extend(body, opts.details or {})
  -- the cursor on the request's line: the last moved task, or the @cl; line
  -- itself above the context link
  local at = opts.link and 1 or #body
  local title = opts.title and moves.part_title(target, opts.title) or unique_new_title(target)
  -- <leader>aH: the idea it hands off from links to this one, before the
  -- new one goes at the end so its rows stay put when both share a note
  if opts.before then
    opts.before(target, title)
  end
  local head = append_to_note(target, vim.list_extend({ "## " .. title, "" }, body))
  if target ~= buf then
    save_note(buf)
    -- insert mode (from the snippet) carries over to today's note
    api.nvim_win_set_buf(0, target)
  end
  -- the cursor at the end of the request, a moved task goes on from there
  api.nvim_win_set_cursor(0, { head + 2 + at, #body[at] })
  -- with the headings folded the new one comes in closed, the cursor typing
  -- into a hidden line under it: open just the folds that hide the cursor
  pcall(vim.cmd, "normal! zv")
  -- again: zv runs as a normal mode command, which can't leave the cursor
  -- past the line's last char, so from the snippet (insert mode) it was
  -- pulled back onto the space of "- @cl; ". The text I typed went before
  -- that space and Enter, not at the end of the line, made no bullet
  api.nvim_win_set_cursor(0, { head + 2 + at, #body[at] })
  if api.nvim_get_mode().mode ~= "i" then
    vim.cmd("startinsert!")
  end
end

-- <leader>aN: a new idea (like <leader>an) with the H2 the cursor is in
-- linked under its request as context, "  - Context: [[note#Heading]]", so
-- the new agent knows what I was working on. From anywhere under the H2: its
-- text, an H3, its Claude log, or its closed fold. The run lists the linked
-- section's file and its conversation's transcript (sent.links)
--
-- <leader>aH (opts.handoff) hands the idea off: the same new idea, and the
-- old one gets a "### Handoff" H3 (above its newest H3, like Claude's
-- reports) with "Continued in [[note#Old title (part 2)]]": the new idea
-- keeps the old title with the next part (moves.part_title), Claude doesn't
-- rename it, so I can tell which idea goes on (2026-12-13). Only
-- from an idea, no Claude run: the new agent reads the old transcript
-- through the Context link (2026-12-12). An old idea still ◷ pending is
-- marked done ("Handed off with `<leader>aH` → Done" in its log) and its
-- "Result: Pending:" reason goes under the new request as "  - Pending: ..."
function M.new_linked(opts)
  opts = opts or {}
  local buf = api.nvim_get_current_buf()
  local name = api.nvim_buf_get_name(buf)
  if vim.bo[buf].filetype ~= "markdown" or name == "" then
    vim.notify("New linked idea only from a markdown note", vim.log.levels.WARN, { title = "Claude" })
    return
  end
  local row = api.nvim_win_get_cursor(0)[1] - 1
  local closed = vim.fn.foldclosed(row + 1)
  if closed ~= -1 then
    row = closed - 1
  end
  -- the nearest H2 above, none when an H1 comes after it
  local head
  for _, h in ipairs(headings(buf)) do
    if h.row > row then
      break
    end
    head = h.level == 2 and h or nil
  end
  if not head then
    vim.notify("Put the cursor under an H2 to link it", vim.log.levels.WARN, { title = "Claude" })
    return
  end
  -- in the "## Claude archive" or "## Claude moved" list, the idea the link
  -- on the cursor's line points to, not the list's own heading
  if opts.handoff and not (section(buf, head.row) or {}).meta then
    vim.notify("Hand off only from a Claude idea, <leader>aN links anything", vim.log.levels.WARN, { title = "Claude" })
    return
  end
  if head.title == index_title or head.title == moves.title then
    local target = line_at(buf, row):match("%[%[([^%]|]+#[^%]|]+)[%]|]")
    if not target then
      vim.notify("Put the cursor on a link of " .. head.title, vim.log.levels.WARN, { title = "Claude" })
      return
    end
    M.new_section({ keymap = true, link = "[[" .. target .. "]]" })
    return
  end
  -- a placeholder heading changes when Claude names it, the link would break
  if vim.startswith(head.title, new_title) then
    vim.notify(
      head.title .. " has no name yet, <leader>aa runs it and Claude names it",
      vim.log.levels.WARN,
      { title = "Claude" }
    )
    return
  end
  local stem = vim.fn.fnamemodify(name, ":t:r")
  -- under an H3 of an H2 that isn't a Claude idea (the morning news radar's
  -- stories, news_radar.py), the link goes to that H3: that story alone is
  -- the context. In an idea the whole idea is, with its transcript
  local sec = section(buf, head.row)
  if not (sec and sec.meta and sec.meta.session) then
    local h3, fence = nil, false
    for r = head.row + 1, row do
      local line = line_at(buf, r)
      if line:match("^%s*```") or line:match("^%s*~~~") then
        fence = not fence
      elseif not fence then
        h3 = line:match("^###%s+(.-)%s*$") or h3
      end
    end
    if h3 then
      M.new_section({ keymap = true, link = "[[" .. stem .. "#" .. h3 .. "]]" })
      return
    end
  end
  local handoff = opts.handoff and saved.handoff(buf, sec)
  if opts.handoff and not handoff then
    return
  end
  M.new_section({
    keymap = true,
    link = "[[" .. stem .. "#" .. head.title .. "]]",
    -- a handoff keeps the old title, "(part N)" added, Claude doesn't rename it
    title = handoff and head.title or nil,
    details = handoff and handoff.why ~= "" and { "  - Pending: " .. handoff.why } or nil,
    before = handoff and function(target, title)
      local sec = section(buf, head.row)
      if not sec then
        return
      end
      local link = "[[" .. vim.fn.fnamemodify(api.nvim_buf_get_name(target), ":t:r") .. "#" .. title .. "]]"
      local new = { "### Handoff", "", "Continued in " .. link }
      local at = first_subheading(buf, sec)
      if at then
        if at > 0 and not blank(line_at(buf, at - 1)) then
          table.insert(new, 1, "")
        end
        api.nvim_buf_set_lines(buf, at, at, false, vim.list_extend(new, { "" }))
      else
        insert_after_text(buf, sec.body_first, sec.body_last, new)
      end
      -- here, before the new idea is added: its rows (and the cursor) stay put
      if handoff.pending then
        saved.mark_done(handoff.idea, "Handed off with `<leader>aH`")
      end
    end or nil,
  })
end

-- <leader>ar (reply): a "- @cl; " line from normal mode, like o and ;cl,
-- to ask about the spot the cursor is on. On a list item it goes right after the
-- item (its wrapped lines, sub-bullets and images stay with it) at the
-- item's indent, on a paragraph after the paragraph. On a heading (H2 or
-- H3) it goes at the top, right under it (past a Claude H2's hidden line),
-- above everything else under it. On the H2 of an idea that's working it goes
-- right after the prompt the run got instead (running_prompts_end), so the
-- note reads in order; it goes out when the run ends, and once that prompt
-- moves to the log it's at the top. In the Claude log it's a follow-up,
-- indented under the entry the cursor is on. Insert mode at the end of the line
local function list_indent(line)
  local indent = line:match("^(%s*)[-*+]%s") or line:match("^(%s*)%d+[.)]%s")
  return indent and #indent
end

-- The last row of the prompts the running idea of this H2 got, in its body
-- (not follow-ups in the log). nil when it isn't working
local function running_prompts_end(buf, sec)
  local idea = sec.meta and ideas[sec.meta.session]
  if not (idea and idea.job and idea.buf == buf) then
    return nil
  end
  local last_row
  for _, p in ipairs(idea.inflight) do
    local first, last = mark_range(buf, ns_prompt, p.mark)
    if first and first >= sec.body_first and last <= sec.body_last then
      last_row = math.max(last_row or last, last)
    end
  end
  return last_row
end

function M.prompt_below()
  local buf = api.nvim_get_current_buf()
  if vim.bo[buf].filetype ~= "markdown" then
    vim.notify("@cl; lines only in a markdown note", vim.log.levels.WARN, { title = "Claude" })
    return
  end
  local count = api.nvim_buf_line_count(buf)
  local row = api.nvim_win_get_cursor(0)[1] - 1
  -- on a closed fold: zc from inside a heading leaves the cursor on its
  -- hidden line (only drawn on the fold), so go by the line the fold starts
  -- on, the heading I see
  local closed = vim.fn.foldclosed(row + 1)
  if closed ~= -1 then
    row = closed - 1
    api.nvim_win_set_cursor(0, { closed, 0 })
  end
  local line = line_at(buf, row)
  local sec = section_at_cursor(buf)
  local indent, after, blank_before = 0, row, false
  if line == log_heading then
    vim.notify("Put the cursor on a log entry to follow up on it", vim.log.levels.WARN, { title = "Claude" })
    return
  elseif sec and sec.log_row and row > sec.log_row then
    -- a follow-up: under the top-level entry the cursor is in, after its lines
    local entry = row
    while entry > sec.log_row + 1 and not line_at(buf, entry):match("^[-*+]%s") do
      entry = entry - 1
    end
    if not line_at(buf, entry):match("^[-*+]%s") then
      vim.notify("Put the cursor on a log entry to follow up on it", vim.log.levels.WARN, { title = "Claude" })
      return
    end
    after, indent = entry, 2
    while after < sec.last and not blank(line_at(buf, after + 1)) and line_at(buf, after + 1):match("^%s") do
      after = after + 1
    end
  elseif line:match("^#+%s") then
    -- at the top of the text under the heading: right under it, past the
    -- hidden line of a Claude H2 and the blank line that follows, with no
    -- blank line after it (the request covers what was there first)
    after = row
    local next_text = row + 1
    while next_text < count and blank(line_at(buf, next_text)) do
      next_text = next_text + 1
    end
    if next_text < count and line_at(buf, next_text):match(meta_pattern) then
      after = next_text
    end
    if after + 1 < count and blank(line_at(buf, after + 1)) then
      after = after + 1
    else
      blank_before = true
    end
    local running = sec and row == sec.head and running_prompts_end(buf, sec)
    if running then
      after, blank_before = running, false
    end
  elseif not blank(line) then
    -- the list item the cursor is in (its first line, or a wrapped one)
    local item = row
    while item > 0 and not list_indent(line_at(buf, item)) do
      local up = line_at(buf, item - 1)
      if blank(up) or up:match("^#") then
        break
      end
      item = item - 1
    end
    local item_indent = list_indent(line_at(buf, item))
    if item_indent then
      indent, after = item_indent, item
      while after + 1 < count do
        local next_line = line_at(buf, after + 1)
        if blank(next_line) or next_line:match("^#") or #next_line:match("^%s*") <= item_indent then
          break
        end
        after = after + 1
      end
    else
      -- a paragraph: after its last line, at its indent
      indent = #line:match("^%s*")
      while after + 1 < count and not blank(line_at(buf, after + 1)) and not line_at(buf, after + 1):match("^#") do
        after = after + 1
      end
    end
  end
  local new = string.rep(" ", indent) .. "- @cl; "
  local lines = blank_before and { "", new } or { new }
  -- a heading right after it gets its blank line
  local next_line = line_at(buf, after + 1)
  if next_line and next_line:match("^#") then
    table.insert(lines, "")
  end
  api.nvim_buf_set_lines(buf, after + 1, after + 1, false, lines)
  local target = after + 1 + (blank_before and 1 or 0)
  api.nvim_win_set_cursor(0, { target + 1, #new })
  pcall(vim.cmd, "normal! zv")
  vim.cmd("startinsert!")
end

-- What a prompt covers, shown in the completion menu for ;cl and ;newcl
local prompt_reach = {
  "@cl; <request>",
  "",
  "Covers the lines right after it, up to the first blank",
  "line, a --- line, the next @cl; or a heading: its",
  "bullet group, sub-bullets, wrapped lines and images.",
  "Code blocks right below it (blank lines between) go",
  "with it, and the lines right after each block, then",
  "move to the log too.",
  "",
  "Where it sits tells Claude what 'this' or 'the line",
  "above' means, so an @cl; between two bullets fixes",
  "just that spot.",
  "",
  "<leader>aa sends every @cl; of the H2 under the cursor.",
}

-- A note's lines, from its buffer when it's loaded (it can have changes not
-- written yet), from disk otherwise
local function note_lines(file)
  local path = vim.fs.normalize(file)
  for _, buf in ipairs(api.nvim_list_bufs()) do
    if api.nvim_buf_is_loaded(buf) and vim.fs.normalize(api.nvim_buf_get_name(buf)) == path then
      return lines_of(buf, 0, -1)
    end
  end
  return vim.fn.readfile(file)
end

-- What's left of an idea whose last run ended in "Result: Pending: ...", ""
-- when it didn't say, nil when it isn't pending. Neovim's own status when it
-- knows the idea (a run in this session, or the heading tag of a note I
-- opened), otherwise the newest result in its Claude log, like
-- restore_status. head is its H2's row in lines (1-based)
local function pending_left(session, lines, head, runs)
  local idea = ideas[session]
  if idea and (idea.job or idea.status) then
    if idea.job then
      return nil
    end
    -- one I stopped (■ stopped) waits for me to run it again, like a dead run
    if idea.status == "stopped" then
      return saved.dead_why({ stopped = true })
    end
    return idea.status == "pending" and (idea.pending_why or "") or nil
  end
  -- a run that stopped before it finished, see saved.dead_run
  local dead = saved.dead_run(session, runs)
  if dead then
    return saved.dead_why(dead)
  end
  local fence, log = false, nil
  for r = head + 1, #lines do
    local line = lines[r]
    if line:match("^%s*```") or line:match("^%s*~~~") then
      fence = not fence
    end
    if not fence and line:match("^##?%s") then
      break
    end
    if log then
      table.insert(log, line)
    elseif line == log_heading then
      log = {}
    end
  end
  local meta = vim.iter(vim.list_slice(lines, head + 1, head + 3)):find(function(line)
    return line:match("^<!%-%- claude ") ~= nil
  end)
  local best = log and newest_result(log, meta ~= nil and meta:match("log=newest") ~= nil)
  return best and is_pending(best.summary) and (pending_why(best.summary) or "") or nil
end

-- Every idea in the notes under root (their hidden "<!-- claude
-- session=... -->" lines), the one Claude worked on last first (its
-- transcript's time, the note's when it has none). unsent counts its @cl;,
-- @claude: and @newcl; lines not sent yet (unsent_row the first one), a
-- line a running idea already got (⇢ sent) left out. An H2 with unsent lines
-- and no run yet (a fresh "New idea", an @newcl; under Daily Note) comes as
-- an item too, with fresh = true and no session: unsent lines count as
-- pending (<leader>ap and the kitty count)
local function scan_ideas(root)
  local result = vim
    .system({
      "rg",
      "--files-with-matches",
      "--no-ignore",
      "--glob",
      "*.md",
      "-e",
      "<!-- claude .*-->",
      "-e",
      "@cl;|@claude:|@newcl;",
      root,
    }, { text = true })
    :wait()
  local items = {}
  local runs = saved.runs()
  -- rg only finds the notes, the hidden lines come from note_lines: a note
  -- open with changes not written has its ideas on other rows than on disk
  for file in (result.stdout or ""):gmatch("[^\n]+") do
    local lines = note_lines(file)
    -- the unsent lines of each H2 (its row, 0 above the first H2), outside
    -- code fences
    local unsent, fence, h2 = {}, false, 0
    for row, text in ipairs(lines) do
      if sent.fence_line(text) then
        fence = not fence
      elseif not fence then
        if text:match("^##%s") then
          h2 = row
        elseif is_prompt(text) or parse_new(text) then
          unsent[h2] = unsent[h2] or {}
          table.insert(unsent[h2], row)
        end
      end
    end
    local stat_file = vim.uv.fs_stat(file)
    for row, text in ipairs(lines) do
      local meta_text = text:match("<!%-%- claude (.-) %-%->")
      local meta = meta_text and parse_meta(meta_text)
      -- its heading: the nearest H2 above the hidden line
      local head
      for r = meta and meta.session and row - 1 or 0, 1, -1 do
        if lines[r]:match("^##%s") then
          head = r
          break
        end
      end
      if head then
        local path = transcript.path(meta.session)
        local stat = vim.uv.fs_stat(path or file)
        local idea = ideas[meta.session]
        -- the lines a running idea got stay in the note until it ends
        local busy = idea and idea.job and vim.fs.normalize(api.nvim_buf_get_name(idea.buf)) == vim.fs.normalize(file)
            and inflight_starts(idea)
          or {}
        local rows = vim.tbl_filter(function(r)
          return not busy[r - 1]
        end, unsent[head] or {})
        unsent[head] = nil
        table.insert(items, {
          title = lines[head]:match("^##%s+(.-)%s*$"),
          file = file,
          pos = { head, 0 },
          at = path and stat and last_turn(path, stat) or stat and stat.mtime.sec or 0,
          note = vim.fn.fnamemodify(file, ":t:r"),
          -- the name alone, never vim.fn.expand: it stats the path, and the
          -- two ideas with cwd= on the NFS mount made <leader>ap, <leader>ah
          -- and the kitty count wait 5 s while its server was down (2026-12-18)
          folder = vim.fs.basename(meta.cwd or file),
          session = meta.session,
          -- the day it started, when it moved on from that day's note
          started = meta.started ~= moves.note_date(file) and meta.started or nil,
          archived = is_archive(file),
          status = idea and (idea.job or #idea_requests(idea) > 0) and idea_status(idea) or nil,
          pending = pending_left(meta.session, lines, head, runs),
          unsent = #rows,
          unsent_row = rows[1],
        })
      end
    end
    -- H2s with unsent lines and no run yet
    for head, rows in pairs(unsent) do
      table.insert(items, {
        title = head > 0 and lines[head]:match("^##%s+(.-)%s*$") or vim.fn.fnamemodify(file, ":t:r"),
        file = file,
        pos = { math.max(head, 1), 0 },
        at = stat_file and stat_file.mtime.sec or 0,
        note = vim.fn.fnamemodify(file, ":t:r"),
        archived = is_archive(file),
        fresh = true,
        unsent = #rows,
        unsent_row = rows[1],
      })
    end
  end
  table.sort(items, function(a, b)
    return a.at > b.at
  end)
  return items
end

-- An idea that waits on me: its last run ended pending, or it has lines
-- not sent yet. Archived ones don't count
function sent.waiting(item)
  return (item.pending or item.unsent > 0) and not item.archived
end

-- <leader>ah: every idea in the notes under the cwd, pending prompts or not,
-- to jump back into an idea from another day. Ideas whose last run ended
-- pending say so, with what's left, and ones with lines not sent yet how
-- many. <leader>ap (opts.pending) lists only those that wait on me
-- (sent.waiting), with the H2s whose lines never went out yet, one row each.
-- It took over <leader>at, which listed every unsent line on its own row
function M.history(opts)
  opts = opts or {}
  local items = vim.tbl_filter(function(item)
    if opts.pending then
      return sent.waiting(item)
    end
    return not item.fresh
  end, scan_ideas(vim.fn.getcwd()))
  if #items == 0 then
    vim.notify(
      (opts.pending and "No pending Claude ideas" or "No Claude ideas") .. " in the notes under " .. vim.fn.getcwd(),
      vim.log.levels.INFO,
      { title = "Claude" }
    )
    return
  end
  for _, item in ipairs(items) do
    local words = { item.title, item.note, item.folder or "" }
    if item.archived then
      table.insert(words, "archived")
    end
    if item.started then
      table.insert(words, "started " .. item.started)
    end
    if item.pending then
      table.insert(words, "pending " .. item.pending)
    end
    if item.unsent > 0 then
      table.insert(words, "not sent")
    end
    item.text = table.concat(words, " ")
  end
  Snacks.picker({
    title = opts.pending and "Claude ideas pending" or "Claude ideas",
    items = items,
    format = function(item)
      local ret = {
        { os.date("%m-%d %H:%M", item.at), "Comment" },
        { "  " },
        { item.title, "Title" },
        { "  ·  " .. item.note .. (item.folder and "  ·  " .. item.folder or ""), "Comment" },
      }
      if item.started then
        table.insert(ret, { "  ·  started " .. item.started, "Comment" })
      end
      if item.archived then
        table.insert(ret, { "  archived", "ClaudeIdeasArchived" })
      end
      if item.status then
        table.insert(ret, { "  " .. item.status, "ClaudeIdeasWorking" })
      elseif item.pending then
        table.insert(
          ret,
          { "  ◷ pending" .. (item.pending ~= "" and " · " .. item.pending or ""), "ClaudeIdeasPending" }
        )
      end
      if item.unsent > 0 then
        table.insert(ret, { "  ✎ " .. item.unsent .. " not sent", "ClaudeIdeasPending" })
      end
      return ret
    end,
    -- <c-u> puts an archived idea back in its daily note and opens it there
    actions = {
      unarchive = function(picker, item)
        if not item then
          return
        end
        if not item.archived or not item.session then
          vim.notify(item.title .. " isn't an archived idea", vim.log.levels.INFO, { title = "Claude" })
          return
        end
        picker:close()
        local buf = vim.fn.bufadd(item.file)
        vim.fn.bufload(buf)
        local sec = find_section(buf, item.session)
        if sec then
          api.nvim_win_set_buf(0, buf)
          if unarchive(buf, sec) then
            vim.notify("Unarchived " .. sec.title, vim.log.levels.INFO, { title = "Claude" })
          end
        end
      end,
    },
    win = { input = { keys = { ["<c-u>"] = { "unarchive", mode = { "n", "i" } } } } },
    -- newest first; while filtering the best matches first (an exact "lua"
    -- before letters scattered across a title), newest first among equals
    sort = { fields = { "score:desc", "idx" } },
    -- frecency (on for every picker in plugins/snacks.lua) adds to the score
    -- of ideas in notes I open often, which put them above newer ones
    matcher = { sort_empty = true, frecency = false },
    confirm = function(picker, item)
      picker:close()
      if item then
        -- a note already open goes in the window as it is: :edit on the note
        -- I'm in reloads it from disk, so with unsaved changes (Claude's
        -- edits, my own) it asked "Save changes to ...?" (2026-12-06)
        local buf = vim.fn.bufadd(item.file)
        if api.nvim_buf_is_loaded(buf) then
          api.nvim_win_set_buf(0, buf)
        else
          vim.cmd("edit " .. vim.fn.fnameescape(item.file))
        end
        -- the heading at the top, the cursor on its first line not sent yet
        -- (<leader>ap goes there to send it), on the heading when none
        api.nvim_win_set_cursor(0, { item.pos[1], 0 })
        -- my notes open folded, show the heading
        vim.cmd("normal! zvzt")
        if opts.pending and item.unsent_row then
          api.nvim_win_set_cursor(0, { item.unsent_row, 0 })
          vim.cmd("normal! zv")
        end
      end
    end,
  })
end

-- ;cl types "- @cl; " (a bullet, the way I write them), ;newcl starts a new
-- idea (M.new_section), registered here like the ;livestream snippets so they
-- go with the switch file too
-- The notes root of the daily notes I'm working in (personal, private or
-- work, by the cwd), where the pending count looks for ideas
local function notes_root()
  local daily_note = require("config.modules.daily_note")
  local dir = daily_note.dir_for_cwd()
  return daily_note.notes_root(dir) or dir
end

-- <leader>aq: a question saved before a restart came back only when its note
-- was opened (restore_status), so yesterday's was missing from the menu with
-- just today's note open (2026-12-23). The notes with a saved question that
-- isn't waiting here yet load in the background, the window stays as it is
function saved.load_questions()
  local waiting = {}
  for _, req in ipairs(requests) do
    waiting[req.idea.session] = true
  end
  local cmd = { "rg", "--files-with-matches", "--no-ignore", "--fixed-strings", "--glob", "*.md" }
  local missing = false
  for session in pairs(saved.questions()) do
    if not waiting[session] then
      missing = true
      vim.list_extend(cmd, { "-e", "<!-- claude session=" .. session })
    end
  end
  if not missing then
    return
  end
  table.insert(cmd, notes_root())
  local result = vim.system(cmd, { text = true }):wait()
  for file in (result.stdout or ""):gmatch("[^\n]+") do
    if not is_archive(file) then
      local ok, buf = pcall(load_note, file)
      if ok then
        restore_status(buf)
      else
        vim.notify("Couldn't load " .. file .. ": " .. tostring(buf), vim.log.levels.WARN, { title = "Claude" })
      end
    end
  end
end

-- Counts the ideas that wait on me (sent.waiting: ended pending or have
-- lines not sent yet, archived ones left out) and publishes it for the
-- kitty tab. Runs on startup, when a run finishes and
-- when a note is written (archiving writes too), a moment later so several
-- writes in a row count once. Scanning my notes takes ~20 ms
local pending_timer
refresh_pending = function()
  pending_timer = pending_timer or vim.uv.new_timer()
  pending_timer:stop()
  pending_timer:start(
    300,
    0,
    vim.schedule_wrap(function()
      local count = 0
      local items = scan_ideas(notes_root())
      for _, item in ipairs(items) do
        if sent.waiting(item) then
          count = count + 1
        end
      end
      -- the first count always goes out: kitty keeps the user vars of the
      -- last Neovim that ran in this window
      if count ~= pending_count or not published.sent then
        pending_count = count
        publish()
      end
    end)
  )
end

local function register_snippets()
  local ok, ls = pcall(require, "luasnip")
  if not ok then
    return
  end
  local events = require("luasnip.util.events")
  -- the bullet only on an empty line: after a bullet ("- ;cl") or other text
  -- it types just "@cl; ", never "- - @cl; ". Two snippets, each shown and
  -- expanded only on its kind of line (line_to_cursor ends in the trigger,
  -- or the part of it typed so far)
  local function bare(line_to_cursor)
    return line_to_cursor:gsub(";%w*$", ""):match("^%s*$") ~= nil
  end
  local function bulleted(line_to_cursor)
    return not bare(line_to_cursor)
  end
  ls.add_snippets("markdown", {
    ls.snippet({
      trig = ";cl",
      name = "Claude prompt",
      desc = "- @cl; line, <leader>aa sends it",
      docstring = prompt_reach,
    }, ls.text_node("- @cl; "), { condition = bare, show_condition = bare }),
    ls.snippet({
      trig = ";cl",
      name = "Claude prompt",
      desc = "@cl; after the line's bullet or text, <leader>aa sends it",
      docstring = prompt_reach,
    }, ls.text_node("@cl; "), { condition = bulleted, show_condition = bulleted }),
    -- The heading is made in pre_expand, which only runs when the snippet is
    -- really expanded (Ctrl-y). A function node did it before, and blink.cmp
    -- runs those to preview the snippet while I type ";new"
    ls.snippet(
      {
        trig = ";newcl",
        name = "New Claude idea",
        desc = "New H2 at the end of the note with an @cl; line",
        docstring = vim.list_extend({
          "New '## New idea' at the end of the note, the cursor",
          "after its '- @cl; '. <leader>aa asks for its folder, Claude",
          "names the heading.",
          "",
        }, prompt_reach),
      },
      ls.text_node(""),
      {
        callbacks = {
          [-1] = {
            [events.pre_expand] = function()
              vim.schedule(M.new_section)
            end,
          },
        },
      }
    ),
  }, { key = "claude_ideas" })
end

-- r in an answer box: the reply is a follow-up to the answer, an indented
-- "- @cl; " under the newest run's result entry in the Claude log (the first
-- entry with "→", the log runs newest first), after the follow-ups it
-- already has; more lines become its wrapped lines. Without a log it goes at
-- the end of the section. Sent right away
reply_to = function(idea, text)
  local sec = idea_section(idea)
  if not sec then
    vim.notify(idea.title .. ": its heading is gone from the note", vim.log.levels.WARN, { title = "Claude" })
    return
  end
  -- in another day's daily note (a run that crossed midnight) it goes to
  -- today's first, like <leader>aa does
  moves.live_to_today(idea.buf, sec, true)
  sec = idea_section(idea)
  if not sec then
    return
  end
  local parts = {}
  for line in text:gmatch("[^\n]+") do
    if vim.trim(line) ~= "" then
      table.insert(parts, vim.trim(line))
    end
  end
  local at
  if sec.log_row then
    local row, found = sec.log_row + 1, false
    while row <= sec.last do
      local line = line_at(idea.buf, row)
      if line:match("^[-*+]%s") then
        if found then
          break
        end
        -- this entry's own lines (not its sub-entries) hold the "→ result"?
        local r = row
        repeat
          found = found or line_at(idea.buf, r):find("→", 1, true) ~= nil
          r = r + 1
        until r > sec.last or not line_at(idea.buf, r):match("^%s+%S") or sent.item(line_at(idea.buf, r))
      end
      if found then
        at = row
      end
      row = row + 1
    end
  end
  if at then
    -- after the entry's last non-blank line (its wrapped lines and follow-ups)
    while at > sec.log_row and blank(line_at(idea.buf, at)) do
      at = at - 1
    end
    local lines = {}
    for i, part in ipairs(parts) do
      table.insert(lines, (i == 1 and "  - @cl; " or "    ") .. part)
    end
    api.nvim_buf_set_lines(idea.buf, at + 1, at + 1, false, lines)
  else
    local lines = {}
    for i, part in ipairs(parts) do
      table.insert(lines, (i == 1 and "- @cl; " or "  ") .. part)
    end
    insert_after_text(idea.buf, sec.body_first, sec.body_last, lines)
  end
  save_note(idea.buf)
  dispatch(idea)
end

function M.stop()
  local sec = section_at_cursor(api.nvim_get_current_buf())
  local idea = sec and sec.meta and ideas[sec.meta.session]
  if not idea or not idea.job then
    vim.notify("No Claude working under this heading", vim.log.levels.INFO, { title = "Claude" })
    return
  end
  idea.stopping = true
  idea.job:kill(15)
end

-- <leader>ai: a run that works too long (or hangs) can't see the @claude
-- lines I write meanwhile, they wait for it to end. This stops it like
-- <leader>as and, once it has exited, sends the line it was working on (back
-- to pending) together with the new ones, in the same conversation. A command
-- it was running at that moment (a deploy) is cut off
function M.interrupt()
  local buf = api.nvim_get_current_buf()
  local sec = section_at_cursor(buf)
  local idea = sec and sec.meta and ideas[sec.meta.session]
  if not idea or not idea.job then
    vim.notify("No Claude working under this heading, <leader>aa sends", vim.log.levels.INFO, { title = "Claude" })
    return
  end
  local new = #pending_blocks(idea, sec)
  if new == 0 then
    vim.notify("Write the @cl; line to send first", vim.log.levels.WARN, { title = "Claude" })
    return
  end
  save_note(buf)
  idea.stopping = true
  idea.resend = true
  idea.job:kill(15)
  vim.notify(idea.title .. ": stopped, sending your " .. (new == 1 and "line" or (new .. " lines")) .. " now", vim.log.levels.INFO, {
    title = "Claude",
  })
end

-- Heading lock: an idea's "## " line is only changed by the plugin (Claude's
-- rename_section_heading sets idea.title first, new ideas and moves set it in
-- idea_for), never by hand. 2026-12-21 15:04 an `af<Esc>` typed from the phone
-- over mosh made "## NixOS ... (part 3)" "#f# NixOS ...": the section vanished,
-- Claude got "Your heading is gone", its log and @cl; lines fell into the idea
-- above, and auto-save's formatter wrapped the line 4 s later, so `u` only
-- undid the wrap. Right after a change (TextChanged, InsertLeave, before
-- auto-save formats) any hand edit to the heading line, its ## or its title,
-- is undone with a warning, joined to the same undo step so `u` takes back both.
-- To rename, ask Claude in the section. Left alone: a heading deleted with dd
-- (its mark lands on the blank line under it), the whole section deleted or
-- moved (the hidden line under the mark isn't this idea's), a change right
-- after `u` (undojoin refuses), and a line the formatter changes back twice in
-- 10 s (accepted, so the lock and auto-save can't loop).
-- In moves: the file is at Lua's 200 locals limit
moves.head_reverts = {} -- session -> { line, n, at }
function moves.guard_heads(buf)
  for session, idea in pairs(ideas) do
    if idea.buf == buf and idea.head_mark and idea.title and api.nvim_buf_is_valid(buf) then
      local row = api.nvim_buf_get_extmark_by_id(buf, ns_head, idea.head_mark, {})[1]
      local line = row and line_at(buf, row)
      local good = "## " .. idea.title
      if line and line ~= good and not blank(line) and not line:match(meta_pattern) then
        -- this idea's hidden line must still be right under it
        local next_row = row + 1
        while next_row < api.nvim_buf_line_count(buf) and blank(line_at(buf, next_row)) do
          next_row = next_row + 1
        end
        local meta = (line_at(buf, next_row) or ""):match(meta_pattern)
        local last = moves.head_reverts[session]
        local looping = last and last.line == line and last.n >= 2 and vim.uv.now() - last.at < 10000
        if meta and parse_meta(meta).session == session and not looping and pcall(vim.cmd, "undojoin") then
          api.nvim_buf_set_lines(buf, row, row + 1, false, { good })
          local n = (last and last.line == line) and last.n + 1 or 1
          moves.head_reverts[session] = { line = line, n = n, at = vim.uv.now() }
          vim.notify(
            "A Claude idea's heading is locked, put it back (to rename it, ask Claude in the section):\n" .. good,
            vim.log.levels.WARN
          )
        end
      end
    end
  end
end

function M.setup()
  register_snippets()
  vim.defer_fn(saved.prune_run_diffs, 3000)
  for name, link in pairs({
    ClaudeIdeasWorking = "DiagnosticInfo",
    ClaudeIdeasQuestion = "DiagnosticError",
    ClaudeIdeasDone = "DiagnosticOk",
    ClaudeIdeasPending = "DiagnosticError",
    ClaudeIdeasError = "DiagnosticError",
    ClaudeIdeasSent = "Comment",
    ClaudeIdeasRepo = "Comment",
    -- the conversation's size after the folder: a little brighter than it
    ClaudeIdeasTokens = "LineNr",
    -- what its last reply ran on, after the size ("Opus 5.5 high"): dimmer
    ClaudeIdeasModel = "Comment",
    ClaudeIdeasArchived = "DiagnosticHint",
    ClaudeIdeasYouHead = "Title",
    ClaudeIdeasYou = "Special",
    -- what's left for me in an answer box, todo_marks
    ClaudeIdeasTodo = "DiagnosticWarn",
    -- the headings of a handoff, moves.mark_parts
    ClaudeIdeasOld = "Comment",
    ClaudeIdeasCurrent = "DiagnosticOk",
  }) do
    api.nvim_set_hl(0, name, { link = link, default = true })
  end

  local group = api.nvim_create_augroup("claude_ideas", { clear = true })
  -- The socket also starts as soon as a daily note opens, not at the first
  -- run: nvim-phone (scripts/macos/mac/nvim-phone.sh) finds the notes Neovim
  -- by it, and right after a restart, before any run, the phone got "no
  -- Neovim with a daily note open" and mosh closed
  local daily_note = require("config.modules.daily_note")
  local work_dir -- read_work_env_path runs a login zsh: once, and only if needed
  local function start_if_daily(buf)
    local path = vim.fs.normalize(api.nvim_buf_get_name(buf))
    if not vim.fn.fnamemodify(path, ":t"):match("^%d%d%d%d%-%d%d%-%d%d.*%.md$") then
      return
    end
    local function under(dir)
      return dir and vim.startswith(path, vim.fs.normalize(dir) .. "/")
    end
    if not under(daily_note.personal_dir) and not under(daily_note.private_dir) then
      if work_dir == nil then
        work_dir = daily_note.read_work_env_path("WORK_DAILY_NOTE_DIR") or false
      end
      if not under(work_dir or nil) then
        return
      end
    end
    start_server()
  end
  -- setup runs from keymaps.lua, which LazyVim loads on VeryLazy: the note
  -- given on the command line is already in its window by then, its
  -- BufWinEnter long gone
  for _, win in ipairs(api.nvim_list_wins()) do
    if not server then
      start_if_daily(api.nvim_win_get_buf(win))
    end
  end
  api.nvim_create_autocmd("BufWinEnter", {
    group = group,
    pattern = "*.md",
    callback = function(ev)
      if server then
        return true -- deletes this autocmd
      end
      start_if_daily(ev.buf)
    end,
  })
  -- right away, before auto-save's formatter wraps a broken heading
  api.nvim_create_autocmd({ "TextChanged", "InsertLeave" }, {
    group = group,
    pattern = "*.md",
    callback = function(ev)
      moves.guard_heads(ev.buf)
    end,
  })
  local pending = {}
  api.nvim_create_autocmd({ "BufWinEnter", "TextChanged", "InsertLeave" }, {
    group = group,
    pattern = "*.md",
    callback = function(ev)
      if pending[ev.buf] then
        return
      end
      pending[ev.buf] = true
      vim.defer_fn(function()
        pending[ev.buf] = nil
        conceal_meta(ev.buf)
        restore_status(ev.buf)
        -- an edit that replaced the whole note (set_lines 0, -1) leaves the
        -- sent marks where they were too
        for _, idea in pairs(ideas) do
          if idea.buf == ev.buf then
            sent.reanchor(idea)
          end
        end
      end, 200)
    end,
  })
  -- a reload from disk (something else wrote the note, autocmds.lua's
  -- checktime timer) doesn't move extmarks: with lines added above an idea,
  -- its hidden-line mark lands on its heading and hides it, and its folder tag
  -- goes off its heading. Those marks are made again right away, without
  -- waiting for a TextChanged in the note's window
  api.nvim_create_autocmd("FileChangedShellPost", {
    group = group,
    pattern = "*.md",
    callback = function(ev)
      conceal_meta(ev.buf)
      restore_status(ev.buf)
      for _, idea in pairs(ideas) do
        if idea.buf == ev.buf then
          sent.reanchor(idea)
        end
      end
    end,
  })
  -- this module loads after the first note is already on screen (keymaps run
  -- on VeryLazy), so its BufWinEnter has passed: draw its tags and status now
  for _, buf in ipairs(api.nvim_list_bufs()) do
    if api.nvim_buf_is_loaded(buf) and api.nvim_buf_get_name(buf):match("%.md$") then
      conceal_meta(buf)
      restore_status(buf)
    end
  end
  api.nvim_create_autocmd("BufWritePost", {
    group = group,
    pattern = "*.md",
    callback = function()
      refresh_pending()
    end,
  })
  -- a note something else changed on disk (Meeting Manager's <leader>mys
  -- logging "Scheduled" in a pending idea) and autoread reloaded: its tags
  -- and the kitty pending count follow the new log
  api.nvim_create_autocmd("FileChangedShellPost", {
    group = group,
    pattern = "*.md",
    callback = function(ev)
      vim.schedule(function()
        restore_status(ev.buf)
        refresh_pending()
      end)
    end,
  })
  refresh_pending()
  api.nvim_create_autocmd("FocusGained", {
    group = group,
    callback = function()
      focused = true
      -- kitty may hold a state that never landed (a stale "!" in SketchyBar):
      -- coming back to this window sends what's true now
      publish(true)
      vim.defer_fn(function()
        if focused then
          acknowledge()
        end
      end, 2000)
    end,
  })
  -- boxes that couldn't open yet try again once I'm back in normal mode or a
  -- box, picker or input closes (scheduled, WinClosed runs before the close)
  api.nvim_create_autocmd({ "ModeChanged", "WinClosed", "FocusGained" }, {
    group = group,
    callback = function(ev)
      -- a box closing starts the wait before the next one
      if ev.event == "WinClosed" and box_win and tonumber(ev.match) == box_win then
        -- kept after: a reply box opened from it closes later as the same idea
        start_quiet(box_idea)
      end
      if #queue > 0 then
        vim.schedule(show_next)
      end
    end,
  })
  -- only typing or selecting in a real window counts: answering in a box or
  -- picker (floating) leaves insert too, and the next box shouldn't wait for that
  local function quiet_here()
    if api.nvim_win_get_config(0).relative == "" and vim.bo.buftype == "" then
      start_quiet(nil)
    end
  end
  api.nvim_create_autocmd("InsertLeave", { group = group, callback = quiet_here })
  api.nvim_create_autocmd("ModeChanged", { group = group, pattern = "[vV\x16]*:*", callback = quiet_here })
  -- auto-save.lua wraps flash.jump to fire these
  api.nvim_create_autocmd("User", {
    group = group,
    pattern = "FlashJumpStart",
    callback = function()
      flash_jumping = true
    end,
  })
  api.nvim_create_autocmd("User", {
    group = group,
    pattern = "FlashJumpEnd",
    callback = function()
      flash_jumping = false
      start_quiet(nil)
    end,
  })
  api.nvim_create_autocmd("FocusLost", {
    group = group,
    callback = function()
      focused = false
    end,
  })
  api.nvim_create_autocmd("VimLeavePre", {
    group = group,
    callback = function()
      for _, idea in pairs(ideas) do
        if idea.job then
          idea.job:kill(15)
          -- finish won't run anymore to free its repo
          release_lock(idea)
          -- nor log its prompts: they go to the log as pending, so the idea
          -- shows ◷ pending in <leader>ap and the next run (same
          -- conversation) picks it up, its diff is saved for <leader>ag
          if idea.buf and api.nvim_buf_is_valid(idea.buf) then
            pcall(function()
              local waiting = #idea_requests(idea) > 0
              idea.finished = os.time()
              saved.save_run_diff(idea)
              log_prompts(
                idea,
                waiting and "Pending: Neovim quit while a question waited for my answer"
                  or "Pending: Neovim quit while it was working"
              )
              save_note(idea.buf)
              -- the log entry says pending now
              saved.set_run(idea.session, nil)
            end)
          end
        end
      end
      requests, unseen, unseen_title, queue = {}, nil, nil, {}
      pending_count = 0
      for _, idea in pairs(ideas) do
        idea.job = nil
      end
      publish()
      if server then
        server:close()
        pcall(vim.uv.fs_unlink, server_path)
      end
    end,
  })
end

-- for tests
M._section = section
M._section_at_cursor = section_at_cursor
M._prompt_blocks = prompt_blocks
M._handlers = handlers
M._ideas = ideas
M._requests = requests
M._log_prompts = log_prompts
M._newest_result = newest_result
M._saved = saved
M._idea_for = idea_for
M._conversations = conversations
M._session_title = session_title
M._open_sessions = open_sessions
M._queue = function()
  return queue
end
M._finish = finish
M._moves = moves
M._sent = sent
M._live_to_today = function(buf, sec, stay)
  return moves.live_to_today(buf, sec, stay)
end
-- ─── K: the idea box ─────────────────────────────────────────────────────────
-- K anywhere in an idea's section (not on a link, that stays markdown-oxide's
-- preview) shows what it waits on: why it's pending (its "Result: Pending:"
-- reason, or the run that died or I stopped), a question still waiting, the
-- @cl; lines not sent yet, and Claude's last answer under them.
-- - R replies: answers the waiting question, or writes a follow-up @cl; line
--   that goes out right away, like r in the answer box
-- - C continues: sends the lines not sent yet (a run that died or I stopped,
--   like <leader>aa), or adds a "continue" follow-up and runs it (Neovim quit
--   while it worked, its prompts already went to the log as pending)
-- - D marks it done: "- HH:MM Marked done with `K` → Done" goes on top of
--   its Claude log, the way <leader>mys settles one, so ◷ pending,
--   <leader>ap and the kitty count clear. u in the note takes it back.
--   Uppercase both, a stray c or d in the box does nothing. It checks first
--   (saved.leftovers, 2026-12-13): a run still working, here or in another
--   Neovim, is refused; a question waiting, @cl; lines not sent or a run
--   that died or I stopped get listed and the box stays open, D again
--   within 5 seconds marks it done anyway
-- - N starts a new idea with this one linked as context, like <leader>aN
--   (also while it works, and in the answer box)
-- - H hands it off, like <leader>aH (not while it works). The answer box
--   has H too, and D when the run ended pending (2026-12-12)
-- Returns false when the cursor isn't in an idea, K falls back to the hover
--
-- An idea marked done (D here, <leader>aH): "- HH:MM <how> → Done" on top
-- of its Claude log, so ◷ pending, <leader>ap and the kitty count clear
function saved.mark_done(idea, how)
  local now = os.time()
  -- @cl; lines still in the section (a run I stopped before log_prompts
  -- moved them, D D marks it done anyway) go to the log "→ not sent" under
  -- the Done entry, the way a run logs them: left in place <leader>aA kept
  -- the idea in the note for good (cant_move, 2026-12-16)
  local sec = not idea.job and idea_section(idea)
  local unsent = sec and pending_blocks(idea, sec) or {}
  if #unsent > 0 then
    idea.finished = now
    for _, b in ipairs(unsent) do
      local mark = sent.mark(idea.buf, b.first, b.last)
      table.insert(idea.inflight, { mark = mark, text = b.text, follows = b.follows, indent = b.indent })
    end
    log_prompts(idea, "not sent")
  end
  moves.log_entries(idea, { string.format("- %s %s → Done", os.date("%H:%M", now), how) }, now)
  -- a run in the runs file would show it pending again after a reload
  saved.set_run(idea.session, nil)
  idea.status, idea.pending_why, idea.finished = "done", nil, now
  if idea.last then
    idea.last.pending = false
  end
  render(idea)
  save_note(idea.buf)
  refresh_pending()
  publish()
end

-- What D finds in an idea before it marks it done (2026-12-13): running,
-- "here" or "in another Neovim" when a run still works on it (its claude is
-- alive in the runs file), and left, what else isn't finished: a question
-- or permission still waiting, @cl; lines not sent, a run that died, failed
-- or I stopped. Its "Result: Pending:" reason isn't in left, marking that
-- done is what D is for
function saved.leftovers(idea)
  local runs = saved.runs()
  local dead = saved.dead_run(idea.session, runs)
  local running = idea.job and "here" or (type(runs[idea.session]) == "table" and not dead and "in another Neovim")
  local left = {}
  for _, req in ipairs(idea_requests(idea)) do
    table.insert(left, req.kind == "permission" and "a permission waiting" or "a question waiting")
  end
  local unsent = #pending_blocks(idea, idea_section(idea) or {})
  if unsent > 0 then
    table.insert(left, string.format("%d `@cl;` %s not sent", unsent, unsent == 1 and "line" or "lines"))
  end
  if dead or idea.status == "stopped" then
    local run = dead or { stopped = true }
    table.insert(
      left,
      (run.stopped and "you stopped the run" or run.failed and "the run failed" or "the run stopped") .. " before it finished"
    )
  end
  return running or nil, left, dead
end

-- D's first press in a box: true lets it go on (the box closes, done_key
-- marks it done or says why not). With something left it lists it and the
-- box stays open, a second D within saved.DONE_AGAIN_MS marks it done anyway;
-- a run still working is refused every time
saved.DONE_AGAIN_MS = 5000
function saved.done_check(idea)
  local running, left = saved.leftovers(idea)
  local function say(text, level)
    vim.notify(idea.title .. ": " .. text, level or vim.log.levels.WARN, { title = "Claude" })
  end
  if running then
    say("Claude is working on it " .. running .. ", not marked done")
    return false
  end
  if #left == 0 then
    return true
  end
  local now = vim.uv.hrtime() / 1e6
  local armed = saved.done_armed
  if armed and armed.session == idea.session and now <= armed.at + saved.DONE_AGAIN_MS then
    saved.done_armed = nil
    return true
  end
  saved.done_armed = { session = idea.session, at = now }
  say("not marked done, still left:\n- " .. table.concat(left, "\n- ") .. "\n`D` again marks it done anyway")
  return false
end

-- D in the K box and the answer box: the idea marked done when it's
-- ◷ pending (done_check asked first), a note when it isn't
function saved.done_key(idea, how)
  local running, _, dead = saved.leftovers(idea)
  local pending = dead or idea.status == "pending" or idea.status == "stopped"
  if running or not pending then
    vim.notify(
      idea.title .. (running and (": Claude is working on it " .. running) or ": not pending"),
      vim.log.levels.INFO,
      { title = "Claude" }
    )
    return
  end
  saved.mark_done(idea, how)
  vim.notify(idea.title .. ": marked done, u in the note takes it back", vim.log.levels.INFO, { title = "Claude" })
end

-- <leader>aH: the idea it hands off, nil (with a warning) while Claude works
-- on it. pending: ◷ pending (its last run said Pending, died or I stopped
-- it), why: what's left from its "Result: Pending:", "" when none
function saved.handoff(buf, sec)
  local idea = M._idea_for(buf, sec)
  if idea.job then
    vim.notify(idea.title .. ": Claude is working on it, <leader>as stops it", vim.log.levels.WARN, { title = "Claude" })
    return nil
  end
  local dead = saved.dead_run(idea.session, saved.runs())
  local pending = dead or idea.status == "pending" or idea.status == "stopped"
  local why = not dead and idea.status == "pending" and idea.pending_why or ""
  return { idea = idea, pending = pending and true or false, why = vim.trim(why) }
end

function M.idea_box()
  local buf = api.nvim_get_current_buf()
  local sec = vim.bo[buf].filetype == "markdown" and section_at_cursor(buf)
  if not (sec and sec.meta and sec.meta.session) then
    return false
  end
  acknowledge()
  local idea = M._idea_for(buf, sec)
  local last = saved.load_last(idea)
  -- the box below shows its answer and questions
  box_idea = idea
  saved.saw(idea)
  local runs = saved.runs()
  local dead = not idea.job and saved.dead_run(idea.session, runs)
  local waiting = idea_requests(idea)
  local unsent = #pending_blocks(idea, sec)
  local lines = {}
  local function add(text)
    vim.list_extend(lines, vim.split(text, "\n", { plain = true }))
  end
  local title
  if idea.job then
    title = "Working"
    add("**◐ Working** since " .. os.date("%H:%M", idea.started))
  elseif dead or idea.status == "stopped" then
    title = "Pending"
    add("**◷ Pending:** " .. saved.dead_why(dead or { stopped = true }))
  elseif idea.status == "pending" then
    title = "Pending " .. os.date("%H:%M", idea.finished)
    local why = idea.pending_why or ""
    add("**◷ Pending:** " .. (why ~= "" and why or "the last run didn't say what's left"))
  else
    local text = idea_status(idea)
    title = idea.status == "done" and ("Done " .. os.date("%H:%M", idea.finished)) or "Idea"
    add("**" .. (text or "No run finished yet") .. "**")
  end
  for _, req in ipairs(waiting) do
    add("")
    if req.kind == "permission" then
      add("**● Permission waiting**, `r` answers it")
    else
      add("**● Question waiting**, `r` answers it")
      for _, q in ipairs(req.params.questions or {}) do
        add("")
        add(q.question or "")
      end
    end
  end
  if unsent > 0 then
    add("")
    add(
      string.format("**✎ %d `@cl;` %s not sent**, `C` sends", unsent, unsent == 1 and "line" or "lines")
        .. (unsent == 1 and " it" or " them")
    )
  end
  if last and last.text and last.text ~= "" then
    add("")
    add("---")
    add("")
    add("**Claude's last answer** " .. os.date("%H:%M", last.at))
    add("")
    add(last.text)
  end
  local function busy()
    if idea.job then
      vim.notify(idea.title .. ": Claude is working on it", vim.log.levels.INFO, { title = "Claude" })
      return true
    end
  end
  local function continue()
    if busy() then
      return
    end
    if #pending_blocks(idea, idea_section(idea) or sec) > 0 then
      -- <leader>aa sends the idea under the cursor
      local here = section_at_cursor(api.nvim_get_current_buf())
      if not (here and api.nvim_get_current_buf() == idea.buf and here.head == head_row(idea)) then
        goto_idea(idea)
      end
      M.summon()
    else
      reply_to(idea, "continue")
    end
  end
  local function mark_done()
    if busy() then
      return
    end
    saved.done_key(idea, "Marked done with `K`")
  end
  show_text({
    title = title,
    idea = idea,
    -- D done stands out when there's something to mark done
    done_mark = not idea.job and (dead or idea.status == "pending" or idea.status == "stopped") and true or nil,
    asked = last and last.asked,
    text = table.concat(lines, "\n"),
    on_goto = function()
      goto_idea(idea)
    end,
    on_reply = function()
      -- as it is now: one can come in while this box is open
      local req = idea_requests(idea)[1]
      if req then
        open_request(req)
        return
      end
      -- the question it ended with, the "Result:" line left out
      local text = last and last.text or ""
      local paragraphs = vim.split(vim.trim((text:gsub("\n%**Result:%**[^\n]*%s*$", ""))), "\n%s*\n")
      write_answer(idea.title, vim.trim(paragraphs[#paragraphs] or ""), function(answer)
        if answer then
          reply_to(idea, answer)
        end
      end, "cancels")
    end,
    keys = vim.list_extend(idea.job and {} or {
      { "C", "continue", continue },
      {
        "D",
        "done",
        mark_done,
        check = function()
          return saved.done_check(idea)
        end,
      },
    }, {
      {
        "N",
        "new linked",
        -- N: a new idea linking this one as context, <leader>aN from its H2
        function()
          if goto_idea(idea) then
            M.new_linked()
          end
        end,
      },
      -- H: hand it off, like <leader>aH from its H2
      not idea.job and {
        "H",
        "handoff",
        function()
          if goto_idea(idea) then
            M.new_linked({ handoff = true })
          end
        end,
      } or nil,
    }),
  })
  return true
end

-- K in markdown: the idea box inside an idea, LSP hover on a link or
-- anywhere else
function M.hover()
  local line = api.nvim_get_current_line()
  local col = api.nvim_win_get_cursor(0)[2] + 1
  local on_link = require("config.modules.wikilink").link_under_cursor() ~= nil
  -- a [text](target) link on this line
  local init = 1
  while not on_link do
    local s, e = line:find("%b[]%b()", init)
    if not s then
      break
    end
    on_link = col >= s and col <= e
    init = e + 1
  end
  if on_link or not M.idea_box() then
    vim.lsp.buf.hover()
  end
end

M._reply_to = function(idea, text)
  return reply_to(idea, text)
end
M._restore_status = restore_status
M._pending_left = pending_left
M._pending_count = function()
  return pending_count
end
M._panel = panel
M._panel_render = function(keep)
  view_render(panel, keep)
end
M._start_server = function()
  start_server()
  return server_path
end

return M
