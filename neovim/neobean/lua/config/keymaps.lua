-- Filename: ~/github/dotfiles-latest/neovim/neobean/lua/config/keymaps.lua
-- ~/github/dotfiles-latest/neovim/neobean/lua/config/keymaps.lua

local M = {}

-- Keymaps are automatically loaded on the VeryLazy event
-- Default keymaps that are always set: https://github.com/LazyVim/LazyVim/blob/main/lua/lazyvim/config/keymaps.lua
-- Add any additional keymaps here

-- -- Leaving this here as an example in case you want to delete default keymaps
-- -- delete default buffer navigation keymaps
-- vim.keymap.del("n", "<S-h>")
-- vim.keymap.del("n", "<S-l>")

-- I don't want to switch between buffers anymore, instead I'll use BufExplorer
-- For this to work, make sure you have the plugin installed
-- vim.keymap.set("n", "<S-h>", "<cmd>BufExplorer<cr>", { desc = "[P]Open bufexplorer" })

-- I was running out of Ctrl keys that I use for several things, like pasting
-- images intoa file using img-clip.nvim, or uploading images to imgur, pasting
-- the path of a file to the clipboard, etc, so I switched all of those ctrl
-- keys to alt, you just need to configure your terminal emulator for that lamw25wmal,
-- I configured both Ghostty and Kitty to just treat the right option key as alt
-- in macOS, I still use the left option key for unicode characters, like ñ ó á
-- and stuff like that in spanish, you pinchis gringos wouldn't understand

-- By default lazygit opens with <leader>gg, but I use it way too much, so need
-- something faster
if vim.fn.executable("lazygit") == 1 then
  vim.keymap.set("n", "<M-g>", function()
    Snacks.lazygit({ cwd = LazyVim.root.git() })
  end, { desc = "Lazygit (Root Dir)" })
end

-- This is using the kdheepak/lazygit.nvim file, the only reason I use it, is
-- because the window looks bigger
-- vim.keymap.set("n", "<M-g>", ":LazyGit<CR>", { desc = "Lazygit (Root Dir)" })

-- Select the hunk under the cursor, excluding trailing blank line
vim.keymap.set("n", "<M-2>", function()
  require("mini.diff").textobject()
  -- Get the current line content
  local current_line = vim.api.nvim_get_current_line()
  -- If we're on a blank line, move up
  if current_line == "" then
    vim.cmd("normal! k")
  end
end, { desc = "[P]Select Current Hunk in Visual Mode" })

-- Restart Neovim
vim.keymap.set({ "n", "v", "i" }, "<M-R>", function()
  -- Save all modified buffers, autosave may not have kicked in sometimes
  vim.cmd("wall")
  -- Check if a right pane exists, if it does close it
  local has_panes = vim.fn.system("tmux list-panes | wc -l"):gsub("%s+", "") ~= "1"
  if has_panes then
    vim.fn.system("tmux kill-pane -t :.+")
  end
  os.execute('open "btt://execute_assigned_actions_for_trigger/?uuid=481BDF1F-D0C3-4B5A-94D2-BD3C881FAA6F"')
end, { desc = "[P]Restart Neovim via BTT" })

-- Disable this keymap overriding it with a no-operation function (noop)
-- Otherwise when by mistake press <M-r> to restart neovim, it does "r" to
-- replace
vim.keymap.set({ "n", "v", "i" }, "<M-r>", "<Nop>", { desc = "[P] Disabled No operation for <M-r>" })

-- By default, CTRL-U and CTRL-D scroll by half a screen (50% of the window height)
-- Scroll by 35% of the window height and keep the cursor centered
local scroll_percentage = 0.35
-- Scroll by a percentage of the window height and keep the cursor centered
vim.keymap.set("n", "<C-d>", function()
  local lines = math.floor(vim.api.nvim_win_get_height(0) * scroll_percentage)
  vim.cmd("normal! " .. lines .. "jzz")
end, { noremap = true, silent = true })
vim.keymap.set("n", "<C-u>", function()
  local lines = math.floor(vim.api.nvim_win_get_height(0) * scroll_percentage)
  vim.cmd("normal! " .. lines .. "kzz")
end, { noremap = true, silent = true })

-- When jumping with ctrl+d and u the cursors stays in the middle
-- vim.keymap.set("n", "<C-d>", "<C-d>zz")
-- vim.keymap.set("n", "<c-u>", "<c-u>zz")

-- Quit or exit neovim, easier than to do <leader>qq
vim.keymap.set({ "n", "v", "i" }, "<M-q>", "<cmd>q!<cr>", { desc = "[P]Quit All" })

-- Detach the screen I press it on, Neovim keeps running: the iPhone attaches
-- to my notes Neovim with nvim-phone (Blink Shell, mosh), and typing :detach
-- there takes Esc, the 123 keyboard for the colon and the word. Closing Blink
-- instead leaves the phone attached (mosh keeps it), so the Mac stays at the
-- phone's width. <leader>qd was LazyVim's "Don't Save Current Session"
vim.keymap.set("n", "<leader>qp", "<cmd>detach<cr>", { desc = "[P]Detach this screen (phone)" })

-- -- This, by default configured as <leader>sk but I run it too often lamw25wmal
-- vim.keymap.set({ "n", "v", "i" }, "<M-k>", "<cmd>Telescope keymaps<cr>", { desc = "[P]Key Maps" })

-- -- List git branches with telescope to quickly switch to a new branch
-- vim.keymap.set("n", "<M-b>", function()
--   require("telescope.builtin").git_branches(require("telescope.themes").get_ivy({
--     initial_mode = "insert",
--     layout_config = {
--       -- Adjust the preview width for better visibility
--       preview_width = 0.5,
--     },
--     attach_mappings = function(_, map)
--       -- Remap <Space> to checkout the currently selected branch
--       -- map("i", "<Space>", require("telescope.actions").select_default)
--       map("n", "<Space>", require("telescope.actions").select_default)
--       return true
--     end,
--   }))
-- end, { desc = "[P]Checkout Git branch in telescope" })

vim.keymap.set({ "n", "v", "i" }, "<M-h>", function()
  -- require("noice").cmd("history")
  require("noice").cmd("all")
end, { desc = "[P]Noice History" })

-- -- Dismiss noice notifications
-- vim.keymap.set({ "n", "v", "i" }, "<M-d>", function()
--   require("noice").cmd("dismiss")
-- end, { desc = "Dismiss All" })

-- HACK: Manage Markdown tasks in Neovim similar to Obsidian | Telescope to List Completed and Pending Tasks
-- NOTE: This has been moved to the snacks plugin config
-- https://youtu.be/59hvZl077hM
--
-- -- Iterate through incomplete tasks in telescope
-- -- You can confirm in your teminal lamw25wmal with:
-- -- rg "^\s*-\s\[ \]" test-markdown.md
-- vim.keymap.set("n", "<leader>tt", function()
--   require("telescope.builtin").grep_string(require("telescope.themes").get_ivy({
--     prompt_title = "Incomplete Tasks",
--     -- search = "- \\[ \\]", -- Fixed search term for tasks
--     -- search = "^- \\[ \\]", -- Ensure "- [ ]" is at the beginning of the line
--     search = "^\\s*- \\[ \\]", -- also match blank spaces at the beginning
--     search_dirs = { vim.fn.getcwd() }, -- Restrict search to the current working directory
--     use_regex = true, -- Enable regex for the search term
--     initial_mode = "normal", -- Start in normal mode
--     layout_config = {
--       preview_width = 0.5, -- Adjust preview width
--     },
--     additional_args = function()
--       return { "--no-ignore" } -- Include files ignored by .gitignore
--     end,
--   }))
-- end, { desc = "[P]Search for incomplete tasks" })

-- HACK: Manage Markdown tasks in Neovim similar to Obsidian | Telescope to List Completed and Pending Tasks
-- NOTE: This has been moved to the snacks plugin config
-- https://youtu.be/59hvZl077hM
--
-- -- Iterate throuth completed tasks in telescope lamw25wmal
-- vim.keymap.set("n", "<leader>tc", function()
--   require("telescope.builtin").grep_string(require("telescope.themes").get_ivy({
--     prompt_title = "Completed Tasks",
--     -- search = [[- \[x\] `done:]], -- Regex to match the text "`- [x] `done:"
--     -- search = "^- \\[x\\] `done:", -- Matches lines starting with "- [x] `done:"
--     search = "^\\s*- \\[x\\] `done:", -- also match blank spaces at the beginning
--     search_dirs = { vim.fn.getcwd() }, -- Restrict search to the current working directory
--     use_regex = true, -- Enable regex for the search term
--     initial_mode = "normal", -- Start in normal mode
--     layout_config = {
--       preview_width = 0.5, -- Adjust preview width
--     },
--     additional_args = function()
--       return { "--no-ignore" } -- Include files ignored by .gitignore
--     end,
--   }))
-- end, { desc = "[P]Search for completed tasks" })

-- Commented these 2 as I couldn't clear search results with escape
-- I want to close split panes with escape, the default is "q"
-- vim.keymap.set("n", "<esc>", "<cmd>close<cr>", { desc = "Close split pane" })
-- I also want to close split panes with escape in terminal mode
-- vim.keymap.set("n", "<esc>", "<C-W>c", { desc = "Delete Window", remap = true })

-- Esc in normal mode also clears Neovim 0.13 multicursors (Q places them).
-- Their default clear key is CTRL-L, but here CTRL-L is KittyNavigateRight
-- (plugins/vim-kitty-navigator.lua), so the cursors stayed and what I typed
-- next went to all of them. The rest is LazyVim's Esc, which this replaces in
-- normal mode: clear the search highlight and stop a snippet. The lualine block
-- and the popup are in plugins/lualine.lua and config/autocmds.lua
vim.keymap.set("n", "<esc>", function()
  local ns = vim.api.nvim_create_namespace("nvim.multicursor")
  vim.api.nvim_buf_clear_namespace(0, ns, 0, -1)
  vim.cmd("noh")
  LazyVim.cmp.actions.snippet_stop()
  return "<esc>"
end, { expr = true, desc = "[P]Escape, clear multicursors and hlsearch" })

-- HACK: How I navigate between buffers in neovim
-- https://youtu.be/ldfxEda_mzc
--
-- -- I'm switching from bufexplorer to telescope buffers as I get a file preview,
-- -- that's basically the main benefit lamw25wmal
-- vim.keymap.set("n", "<S-h>", function()
--   require("telescope.builtin").buffers(require("telescope.themes").get_ivy({
--     sort_mru = true,
--     -- -- Sorts current and last buffer to the top and selects the lastused (default: false)
--     -- -- Leave this at false, otherwise when put in normal mode, the buffer
--     -- -- below is selected, not the one at the top
--     sort_lastused = false,
--     initial_mode = "normal",
--     -- Pre-select the current buffer
--     -- ignore_current_buffer = false,
--     -- select_current = true,
--     layout_config = {
--       -- Set preview width, 0.7 sets it to 70% of the window width
--       preview_width = 0.45,
--     },
--   }))
-- end, { desc = "[P]Open telescope buffers" })

-- Unfinished attempt ty try to get the final config of a plugin, see reddit:
-- https://www.reddit.com/r/neovim/comments/1hmmfpn/how_can_i_see_the_final_fully_merged_config_of/
vim.keymap.set("n", "<leader>fP", function()
  vim.ui.input({ prompt = "Plugin name: " }, function(plugin_name)
    if not plugin_name or plugin_name == "" then
      return
    end
    -- Create a new buffer for the configuration
    local buf = vim.api.nvim_create_buf(false, true)
    vim.bo[buf].buftype = "nofile"
    vim.bo[buf].bufhidden = "wipe"
    vim.bo[buf].swapfile = false
    vim.bo[buf].filetype = "lua"
    -- Get the plugin configuration
    local plugin_config = require("lazy.core.config").plugins[plugin_name]
    -- Convert the config to string and split into lines
    local header = {
      "Plugin Configuration for: " .. plugin_name,
      "------------------------",
    }
    local config_lines = vim.split(vim.inspect(plugin_config), "\n")
    -- Combine header and config lines
    local all_lines = vim.list_extend(header, config_lines)
    -- Set the buffer content
    vim.api.nvim_buf_set_lines(buf, 0, -1, false, all_lines)
    -- Open in a right split
    vim.cmd("vsplit")
    vim.api.nvim_win_set_buf(vim.api.nvim_get_current_win(), buf)
  end)
end, { desc = "[P]Inspect plugin merge config" })

-- -- -- Open buffers with fzf-lua
-- vim.keymap.set("n", "<S-h>", function()
--   require("fzf-lua").buffers({
--     sort_mru = true, -- Sort buffers by most recently used
--     sort_lastused = true, -- Sort by last used
--     preview = {
--       layout = "vertical", -- Set preview layout to vertical
--       vertical = "down:45%", -- 45% of window height for the preview
--     },
--   })
-- end, { desc = "[P]fzf-lua buffers" })

-- vim.keymap.del("n", "<S-l>")

-- Snipe has been updated so this keymap changed, I moved the keymap to the
-- snipe plugin file, the only issue as of now is that `max_path_width` is not
-- available, but raised issue https://github.com/leath-dub/snipe.nvim/issues/38
-- vim.keymap.set("n", "<S-l>", function()
--   local toggle = require("snipe").create_buffer_menu_toggler({
--     -- Limit the width of path buffer names
--     max_path_width = 1,
--   })
--   toggle()
-- end, { desc = "[P]Snipe" })

vim.keymap.set("n", "<leader>uk", '<cmd>lua require("kubectl").toggle()<cr>', { noremap = true, silent = true })

-- Stream lessons: : commands show themselves and their result in a popup
vim.keymap.set("n", "<leader>uR", function()
  require("config.modules.lesson_output").toggle()
end, { desc = "[P]Toggle result popup" })

-- -- use kj to exit insert mode
-- -- I auto save with
-- --  ~/github/dotfiles-latest/neovim/neobean/lua/plugins/auto-save.lua
-- vim.keymap.set("i", "kj", "<ESC>", { desc = "[P]Exit insert mode with kj" })

-- -- An alternative way of saving (autosave)
-- -- Auto saving when exiting insert mode with `kj`
-- -- Disabling this because switched over to
-- --  ~/github/dotfiles-latest/neovim/neobean/lua/plugins/auto-save.lua
-- -- And it works :muacks:, beautifully
-- vim.keymap.set("i", "kj", function()
--   -- "Write" saves regardless of whether the buffer has been modified or not
--   -- vim.cmd("write")
--   -- "Update" saves only if the buffer has been modified since the last save
--   -- Suggested in reddit by user @SeoCamo
--   vim.cmd("update")
--   -- Move to the right
--   vim.cmd("normal l")
--   -- Switch back to command mode after saving
--   vim.cmd("stopinsert")
--   -- Print the "File saved" message and the file path
--   -- print("FILE SAVED: " .. vim.fn.expand("%:p"))
-- end, { desc = "[P]Write current file and exit insert mode" })

-- use gh to move to the beginning of the line in normal mode
-- use gl to move to the end of the line in normal mode
-- vim.keymap.set({ "n", "v" }, "gh", "^", { desc = "[P]Go to the beginning line" })
-- vim.keymap.set({ "n", "v" }, "gl", "$", { desc = "[P]go to the end of the line" })
--
-- I'm switching from gh to H and gl to L so that I can also use the same
-- bindings in tmux copy mode, because I can't use gh and gl there, I tried
-- Nope, disabled this as I use them for telescope buffers and snipe
-- vim.keymap.set({ "n", "v" }, "H", "^", { desc = "[P]Go to the beginning line" })
-- vim.keymap.set({ "n", "v" }, "L", "$", { desc = "[P]go to the end of the line" })

-- In visual mode, after going to the end of the line, come back 1 character
vim.keymap.set("v", "gl", "$h", { desc = "[P]Go to the end of the line" })

-- -- These are defaults from lazyvim, but I also want them to work in insert mode
-- -- This worked great, but it didn't work with tmux, cannot use those keys to
-- -- switch to tmux panes anymore
-- local function navigate_window(direction)
--   return function()
--     if vim.fn.mode() == "i" then
--       vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes("<Esc><C-w>" .. direction, true, false, true), "n", true)
--     else
--       vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes("<C-w>" .. direction, true, false, true), "n", true)
--     end
--   end
-- end
-- vim.keymap.set({ "n", "i" }, "<C-h>", navigate_window("h"), { desc = "Go to Left Window", remap = false })
-- vim.keymap.set({ "n", "i" }, "<C-j>", navigate_window("j"), { desc = "Go to Lower Window", remap = false })
-- vim.keymap.set({ "n", "i" }, "<C-k>", navigate_window("k"), { desc = "Go to Upper Window", remap = false })
-- vim.keymap.set({ "n", "i" }, "<C-l>", navigate_window("l"), { desc = "Go to Right Window", remap = false })

vim.keymap.set(
  { "n", "v" },
  "<Leader>wl",
  "<cmd>vertical resize +5<cr>",
  { desc = "[P]Increase window width", remap = false }
)

vim.keymap.set(
  { "n", "v" },
  "<Leader>wh",
  "<cmd>vertical resize -5<cr>",
  { desc = "[P]Increase window width", remap = false }
)

-- -- yank selected text into system clipboard
-- -- Vim/Neovim has two clipboards: unnamed register (default) and system clipboard.
-- --
-- -- Yanking with `y` goes to the unnamed register, accessible only within Vim.
-- -- The system clipboard allows sharing data between Vim and other applications.
-- -- Yanking with `"+y` copies text to both the unnamed register and system clipboard.
-- -- The `"+` register represents the system clipboard.
-- vim.keymap.set({ "n", "v" }, "<leader>y", [["+y]], { desc = "[P]Yank to system clipboard" })
--
-- y to yank only when in my deeznuts scrollback config
if vim.g.simpler_scrollback == "deeznuts" then
  -- yank and quit when using my scrollback config
  vim.keymap.set({ "n", "v" }, "y", [["+y<cmd>q!<cr>]], { desc = "[P]Yank to system clipboard + Quit" })
  -- vim.keymap.set({ "n", "v" }, "q", "<cmd>q!<cr>", { desc = "[P]Quit" })
end

vim.keymap.set({ "n", "v" }, "<leader>y", [["+y]], { desc = "[P]Yank to system clipboard" })

-- Copy current file to system clipboard as Finder file object (macOS)
vim.keymap.set("n", "<space>Y", function()
  local path = vim.api.nvim_buf_get_name(0)
  local safe_path = path:gsub([[\]], [[\\]]):gsub([["]], [[\"]])
  -- Build the osascript command to copy the file to the clipboard
  local result = vim.fn.system({
    "osascript",
    "-e",
    string.format([[tell application "Finder" to set the clipboard to (POSIX file "%s")]], safe_path),
  })
  if vim.v.shell_error ~= 0 then
    vim.notify("Copy failed: " .. result, vim.log.levels.ERROR)
  else
    vim.notify(vim.fn.fnamemodify(path, ":t"), vim.log.levels.INFO)
    vim.notify("Copied to system clipboard", vim.log.levels.INFO)
  end
end, { desc = "[P]Copy current file to clipboard" })

-- Auto-yank visual selection to the system clipboard on mouse release
-- NOTE: This requires Neovim to receive mouse events (so `mouse` must include visual mode)
-- NOTE: LazyVim already enables `opt.mouse = "a"` (mouse mode), so we don't set it here
-- https://stackoverflow.com/questions/79585797/how-to-copy-on-mouse-selection-in-neovim
vim.keymap.set("v", "<LeftRelease>", [["+ygv]], { silent = true, desc = "[P]Mouse select -> yank to system clipboard" })
vim.keymap.set(
  "v",
  "<2-LeftRelease>",
  [["+ygv]],
  { silent = true, desc = "[P]Mouse select (double) -> yank to system clipboard" }
)

-- HACK: Paste unformatted text from Neovim to Slack, Discord, Word or any other app
-- https://youtu.be/S3drTCO7Ct4
--
-- NOTE: New method of yanking text without LF (Line Feed) characters
-- This method is preferred because the old method requires a lot of edge cases,
-- for example codeblocks, or blockquotes which use `>`
--
-- Prettier is what autoformats all my files, including the markdown files
-- proseWrap: "always" is only enabled for markdown, which wraps all my markdown
-- lines at 80 characters, even existing lines are autoformatted
--
-- So only for markdown files, I'm copying all the text, to a temp file, applying
-- the prettier --prose-wrap never --write command on that file, then copying
-- the text in that file to my system clipboard
--
-- This gives me text without LF characters that I can pate in slack, the
-- browser, etc
if vim.g.simpler_scrollback ~= "deeznuts" then
  vim.keymap.set("v", "y", function()
    -- Check if the current buffer's filetype is markdown
    if vim.bo.filetype ~= "markdown" then
      -- Not a Markdown file, copy the selection to the system clipboard
      vim.cmd('normal! "+y')
      -- Optionally, notify the user
      vim.notify("Yanked to system clipboard", vim.log.levels.INFO)
      return
    end
    -- Yank the selected text into register 'z' without affecting the unnamed register
    vim.cmd('silent! normal! "zy')
    -- Get the yanked text from register 'z'
    local text = vim.fn.getreg("z")
    -- Path to a temporary file (uses a unique temporary file name)
    local temp_file = vim.fn.tempname() .. ".md"
    -- Write the selected text to the temporary file
    local file = io.open(temp_file, "w")
    if file == nil then
      vim.notify("Error: Cannot write to temporary file.", vim.log.levels.ERROR)
      return
    end
    file:write(text)
    file:close()
    -- Run Prettier on the temporary file to format it
    -- Adding > /dev/null 2>&1' because if the command produces output, I see that
    -- in the neovim buffer
    local cmd = 'prettier --prose-wrap never --write "' .. temp_file .. '" > /dev/null 2>&1'
    local result = os.execute(cmd)
    if result ~= 0 then
      vim.notify("Error: Prettier formatting failed.", vim.log.levels.ERROR)
      os.remove(temp_file)
      return
    end
    -- Read the formatted text from the temporary file
    file = io.open(temp_file, "r")
    if file == nil then
      vim.notify("Error: Cannot read from temporary file.", vim.log.levels.ERROR)
      os.remove(temp_file)
      return
    end
    local formatted_text = file:read("*all")
    file:close()
    -- Copy the formatted text to the system clipboard
    vim.fn.setreg("+", formatted_text)
    -- Delete the temporary file
    os.remove(temp_file)
    -- Notify the user
    vim.notify("yanked markdown with --prose-wrap never", vim.log.levels.INFO)
  end, { desc = "[P]Copy selection formatted with Prettier", noremap = true, silent = true })
end

-- Copy the current line and all diagnostics on that line to system clipboard
vim.keymap.set("n", "yd", function()
  local pos = vim.api.nvim_win_get_cursor(0)
  local line_num = pos[1] - 1 -- 0-indexed
  local line_text = vim.api.nvim_buf_get_lines(0, line_num, line_num + 1, false)[1]
  local diagnostics = vim.diagnostic.get(0, { lnum = line_num })
  if #diagnostics == 0 then
    vim.notify("No diagnostic found on this line", vim.log.levels.WARN)
    return
  end
  local message_lines = {}
  for _, d in ipairs(diagnostics) do
    for msg_line in d.message:gmatch("[^\n]+") do
      table.insert(message_lines, msg_line)
    end
  end
  local formatted = {}
  table.insert(formatted, "Line:\n" .. line_text .. "\n")
  table.insert(formatted, "Diagnostic on that line:\n" .. table.concat(message_lines, "\n"))
  vim.fn.setreg("+", table.concat(formatted, "\n\n"))
  vim.notify("Line and diagnostic copied to clipboard", vim.log.levels.INFO)
end, { desc = "[P]Yank line and diagnostic to system clipboard" })

-- See the comment in the keymap
local function md_inline_calculator(auto_trigger)
  local line = vim.api.nvim_get_current_line()
  local cursor_col = vim.api.nvim_win_get_cursor(0)[2] + 1 -- 1-based column
  local mode = vim.api.nvim_get_mode().mode
  local expressions = {}
  -- Find all backtick-enclosed expressions
  local start_idx = 1
  while true do
    local expr_start, expr_end = line:find("`([^`]+)`", start_idx)
    if not expr_start then
      break
    end
    table.insert(expressions, {
      start = expr_start + 1,
      finish = expr_end - 1,
      closing = expr_end,
      content = line:sub(expr_start + 1, expr_end - 1),
    })
    start_idx = expr_end + 1
  end
  -- Automatic mode: Check last-closed backtick pair
  if mode == "i" then
    local last_char = line:sub(cursor_col - 1, cursor_col - 1)
    if last_char == "`" then
      for _, expr in ipairs(expressions) do
        if expr.closing == cursor_col - 1 then
          -- Check if content starts with ; and matches allowed characters
          if not expr.content:find("=") and expr.content:match("^;%s*[%d%+%-%*%/%%%s%.%(%)x÷]+$") then
            local success, result = pcall(function()
              return load("return " .. expr.content:gsub("x", "*"):gsub("÷", "/"):sub(2))()
            end)
            if success then
              local cleaned = expr.content:sub(2):gsub("^%s*", "")
              local replacement = string.format("%s=%s", cleaned, result)
              local new_line = line:sub(1, expr.start - 1) .. replacement .. line:sub(expr.finish + 1)
              vim.api.nvim_set_current_line(new_line)
              vim.api.nvim_win_set_cursor(0, { vim.fn.line("."), expr.start + #replacement })
            end
          end
          return
        end
      end
    end
  end
  -- Manual mode: Check cursor position
  local handled = false
  for _, expr in ipairs(expressions) do
    if (cursor_col >= expr.start and cursor_col <= expr.finish) or (mode == "i" and cursor_col == expr.closing) then
      if expr.content:find("=") then
        vim.notify("Expression already calculated", vim.log.levels.INFO)
        return
      end
      local expression = expr.content:gsub("x", "*"):gsub("÷", "/")
      local success, result = pcall(function()
        return load("return " .. expression)()
      end)
      if success then
        local replacement = string.format("%s=%s", expression, result)
        local new_line = line:sub(1, expr.start - 1) .. replacement .. line:sub(expr.finish + 1)
        vim.api.nvim_set_current_line(new_line)
      else
        vim.notify("Invalid expression: " .. expression, vim.log.levels.ERROR)
      end
      handled = true
      return
    end
  end
  -- Handle incomplete backtick pairs in insert mode
  if not handled and (mode == "i" or not auto_trigger) then
    -- Find last opening backtick before cursor
    local open_pos = line:sub(1, cursor_col):find("`[^`]*$")
    if open_pos then
      local content = line:sub(open_pos + 1, cursor_col - 1)
      local pattern = auto_trigger and "^;%s*[%d%+%-%*%/%%%s%.%(%)x÷]+$" or "^[%d%+%-%*%/%%%s%.%(%)x÷]+$"
      if not content:find("=") and content:match(pattern) then
        local expr_to_eval = content:gsub("x", "*"):gsub("÷", "/")
        if auto_trigger then
          expr_to_eval = expr_to_eval:sub(2) -- Remove leading ';' for auto
        end
        local success, result = pcall(function()
          return load("return " .. expr_to_eval)()
        end)
        if success then
          local cleaned = expr_to_eval:gsub("^%s*", "")
          local replacement = string.format("`%s=%s`", cleaned, result)
          local new_line = line:sub(1, open_pos - 1) .. replacement .. line:sub(cursor_col)
          vim.api.nvim_set_current_line(new_line)
          -- Move cursor to end of replacement
          vim.api.nvim_win_set_cursor(0, { vim.fn.line("."), open_pos + #replacement - 1 })
        else
          vim.notify("Invalid expression: " .. content, vim.log.levels.ERROR)
        end
        return
      end
    end
  end
  if not auto_trigger then
    vim.notify("No expression under cursor", vim.log.levels.WARN)
  end
end

-- Markdown inline calculator (works not only in markdown) lamw26wmal
--
-- In INSERT mode if you type `20+20 (NOTICE THAT YOU DON'T NEED TO TYPE THE
-- LAST BACKTICK) and then run the keymap, you get `20+20=40`
--
-- In NORMAL mode if you have `20+20` and run the keymap inside the backticks
-- you get `20+20=40`
--
-- Automatic mode (disabled by default) works if you include a ; so for example
-- If you type `;20+20` when you type the final ` turns into `20+20=40`
vim.keymap.set({ "n", "i" }, "<M-3>", function()
  md_inline_calculator(false) -- Explicit manual trigger
end, { desc = "[P]Inline calculator" })

-- -- This autocmd allows you to use the ; to automatically calculate
-- -- For example `;3*3` is turned into `3*3=9` when you type the last backtic
-- -- WARNING: This autocmd uses TextChangedI which triggers on EVERY insert-mode
-- -- keystroke, which could probably cause performance issues, so use at your
-- -- own risk
--
-- -- INFO: If you want the autocmdn to work, and you use mini.pairs, you'll
-- -- probably want to disable it for the back tick
-- -- ~/github/dotfiles-latest/neovim/neobean/lua/plugins/mini-pairs.lua
--
-- -- Perform calculation when closing a backtick pair (`...`)
-- -- 10ms delay ensures buffer stability
-- vim.api.nvim_create_autocmd("TextChangedI", {
--   pattern = "*",
--   callback = function()
--     local col = vim.api.nvim_win_get_cursor(0)[2] -- Get 0-based column
--     if vim.api.nvim_get_current_line():sub(col, col) == "`" then
--       vim.defer_fn(function()
--         md_inline_calculator(true)
--       end, 10)
--     end
--   end,
-- })

-- -- NOTE: Old (but working) method of yanking text without LF (Line Feed) characters
-- --
-- -- With bat I printed all the characters in a file (cata is an alias in my zshrc)
-- -- cata ~/github/obsidian_main/999-test/test-markdown.md | head -70
-- -- So this give me something like:
-- -- ␊
-- -- -·This·file·is·to·test·**different·markdown·functionality**,·like·headings,␊
-- -- ··indentation,·code·blocks,·icons,·etc␊
-- -- -·This·is·just·a·`second`·paragraph·to·demonstrate·how·bullet·points·show,␊
-- -- ··notice·they·have·the·same·indentation␊
-- -- -·Now·what·is·this·new·thing:␊
-- -- ··-·testing·new·line␊
-- -- ··-·another·one␊
-- -- -·Below·here·I·have·a·codeblock␊
-- -- ␊
-- -- ```bash␊
-- -- testing·bash·code·testing·something·else·testing·bash·code·testing·something·else·testing·bash␊
-- -- code·testing·something·else·testing·bash·code·testing·something·else␊
-- -- ```␊
-- -- ␊
-- --
-- -- Notice that it shows me newlines (line feed (LF)) characters, so  had to
-- -- come up with a keymap that:
-- -- Identifies lines ending with a line feed (LF) character.
-- -- If the next line does not start with a '-' (bullet point), it joins the lines
-- -- Empty lines (paragraph breaks) are preserved
-- -- Lines starting with '-' are treated as bullet points and not merged
-- -- Code blocks delimited by ``` are ignored and not modified
-- -- Leading and trailing spaces are trimmed from each line
-- -- Multiple spaces within lines are reduced to a single space
-- -- The processed text is copied to the system clipboard lamw25wmal
-- --
-- -- CONFIGURED KEYMAP TO ONLY APPLY TO MARKDOWN FILES
-- vim.keymap.set("v", "y", function()
--   -- Check if the current buffer's filetype is markdown
--   if vim.bo.filetype ~= "markdown" then
--     -- Not a Markdown file, copy the selection to the system clipboard
--     vim.cmd('normal! "+y')
--     -- Display message
--     vim.notify("Yanked to system clipboard", vim.log.levels.INFO)
--     return
--   end
--   -- Yank the selected text into a temporary register
--   vim.cmd('normal! "zy')
--   -- Get the yanked text from register 'z'
--   local text = vim.fn.getreg("z")
--   -- Remove carriage returns
--   text = text:gsub("\r", "")
--   -- Split the text into lines
--   local lines = vim.split(text, "\n", { plain = true })
--   local processed_lines = {}
--   local i = 1
--   local in_code_block = false
--   while i <= #lines do
--     local line = lines[i]
--     if line:match("^%s*```") then
--       -- Toggle code block state
--       in_code_block = not in_code_block
--       -- Add the line as is
--       table.insert(processed_lines, line)
--       i = i + 1
--     elseif in_code_block then
--       -- Inside a code block, add the line as is
--       table.insert(processed_lines, line)
--       i = i + 1
--     elseif line == "" then
--       -- Empty line, paragraph break
--       table.insert(processed_lines, "")
--       i = i + 1
--     elseif i < #lines and lines[i + 1]:match("^%s*%-") then
--       -- Next line starts with '-', do not merge
--       table.insert(processed_lines, line)
--       i = i + 1
--     else
--       -- Merge lines until the next empty line, line starting with '-', or code block
--       local paragraph = {}
--       -- Trim spaces from the current line
--       local trimmed_line = line:gsub("^%s*(.-)%s*$", "%1")
--       table.insert(paragraph, trimmed_line)
--       i = i + 1
--       while i <= #lines and lines[i] ~= "" and not lines[i]:match("^%s*%-") and not lines[i]:match("^%s*```") do
--         -- Trim spaces from the line before adding
--         trimmed_line = lines[i]:gsub("^%s*(.-)%s*$", "%1")
--         table.insert(paragraph, trimmed_line)
--         i = i + 1
--       end
--       -- Concatenate the paragraph lines with a single space
--       local merged_line = table.concat(paragraph, " ")
--       -- Replace multiple spaces with a single space
--       merged_line = merged_line:gsub("%s+", " ")
--       table.insert(processed_lines, merged_line)
--     end
--   end
--   -- Reconstruct the text
--   text = table.concat(processed_lines, "\n")
--   -- Copy the processed text to the system clipboard
--   vim.fn.setreg("+", text)
--   -- Display message
--   vim.notify("YANKED MARKDOWN WITHOUT LINEBREAKS", vim.log.levels.INFO)
-- end, { desc = "[P]Copy selection without line breaks", noremap = true, silent = true })

-- yank/copy to end of line
vim.keymap.set("n", "Y", "y$", { desc = "[P]Yank to end of line" })

-- Disabled this because I use these keymaps to navigate markdown headers
-- Ctrl+d and u are used to move up or down a half screen
-- but I don't like to use ctrl, so enabled this as well, both options work
-- zz makes the cursor to stay in the middle
-- If you want to return back to ctrl+d and ctrl+u
-- vim.keymap.set("n", "gk", "<C-u>zz", { desc = "[P]Go up a half screen" })
-- vim.keymap.set("n", "gj", "<C-d>zz", { desc = "[P]Go down a half screen" })

-- Move lines up and down in visual mode
vim.keymap.set("v", "J", ":m '>+1<CR>gv=gv", { desc = "[P]Move line down in visual mode" })
vim.keymap.set("v", "K", ":m '<-2<CR>gv=gv", { desc = "[P]Move line up in visual mode" })

-- When you do joins with J it will keep your cursor at the beginning instead of at the end
vim.keymap.set("n", "J", "mzJ`z")

-- When searching for stuff, search results show in the middle
vim.keymap.set("n", "n", "nzzzv")
vim.keymap.set("n", "N", "Nzzzv")

-- Launch, limiting search/replace to current file
-- https://github.com/MagicDuck/grug-far.nvim?tab=readme-ov-file#-cookbook
vim.keymap.set(
  { "v", "n" },
  "<leader>s1",
  '<cmd>lua require("grug-far").open({ prefills = { paths = vim.fn.expand("%") } })<cr>',
  { noremap = true, silent = true }
)

vim.keymap.set({ "n", "x" }, "<leader>sv", function()
  require("grug-far").open({ visualSelectionUsage = "operate-within-range" })
end, { desc = "grug-far: Search within range" })

-- Replaces the word I'm currently on, opens a terminal so that I start typing the new word
-- It replaces the word globally across the entire file
vim.keymap.set(
  "n",
  "<leader>su",
  [[:%s/\<<C-r><C-w>\>/<C-r><C-w>/gI<Left><Left><Left>]],
  { desc = "[P]Replace word I'm currently on GLOBALLY" }
)

-- Replaces the current word with the same word in uppercase, globally
vim.keymap.set(
  "n",
  "<leader>sU",
  [[:%s/\<<C-r><C-w>\>/<C-r>=toupper(expand('<cword>'))<CR>/gI<Left><Left><Left>]],
  { desc = "[P]GLOBALLY replace word I'm on with UPPERCASE" }
)

-- Replaces the current word with the same word in lowercase, globally
vim.keymap.set(
  "n",
  "<leader>sL",
  [[:%s/\<<C-r><C-w>\>/<C-r>=tolower(expand('<cword>'))<CR>/gI<Left><Left><Left>]],
  { desc = "[P]GLOBALLY replace word I'm on with lowercase" }
)

-- Quickly alternate between the last 2 files
-- LazyVim comes with the default shortcut <leader>bb for this, but I navigate
-- between alternate files way too often, so doing leader<space> is more useful for me
--
-- By default, in LazyVim, With leader<space> you usually find files in the root directory
--
-- I tried disabling leader<space> in telescope.lua and setting it in this file but didn't work
-- So I set the command to alternate between files directly in the `telescope.lua` file
--
-- With `:help registers` you can see the register below
-- Alternate buffer register "#
-- The command to switch is `:e #`
-- `:e` is used to `edit-a-file`, see `help :e`

-- HACK: Alternate between the last 2 tmux sessions or neovim buffers, blazingly fast, with a keymap
-- https://youtu.be/HWs3YEj05K4
--
-- Switch to the alternate buffer lamw25wmal
vim.keymap.set({ "n", "i", "v" }, "<M-BS>", "<cmd>e #<cr>", { desc = "[P]Alternate buffer" })
vim.keymap.set({ "n" }, "<leader><BS>", "<cmd>e #<cr>", { desc = "[P]Alternate buffer" })

--   -- Otherwise, load the other buffer first and switch to it
--   vim.cmd("silent badd " .. other_buffer)
--   vim.cmd("buffer " .. other_buffer)
-- end, { desc = "[P] Alternate buffer with Skitty logic" })
-- vim.keymap.set({ "n" }, "<leader><BS>", function()
--   -- Early return if NEOVIM_MODE is not "skitty"
--   if vim.env.NEOVIM_MODE ~= "skitty" then
--     if vim.fn.bufnr("#") == -1 then
--       vim.notify("No alternate buffer", vim.log.levels.WARN)
--     else
--       vim.cmd("e #") -- Just switch to the alternate buffer normally
--     end
--     return
--   end
--   local other_buffer = vim.fn.expand("$HOME/github/skitty/todo.md")
--   -- If the buffer is already loaded, just switch to the alternate buffer
--   if vim.fn.bufexists(other_buffer) == 1 then
--     if vim.fn.bufnr("#") == -1 then
--       vim.notify("No alternate buffer", vim.log.levels.WARN)
--     else
--       vim.cmd("e #")
--     end
--     return
--   end
--   -- Otherwise, load the other buffer first and switch to it
--   vim.cmd("silent badd " .. other_buffer)
--   vim.cmd("buffer " .. other_buffer)
-- end, { desc = "[P] Alternate buffer with Skitty logic" })

-- Toggle executable permission on current file, previously I had 2 keymaps, to
-- add or remove exec permissions, now it's a toggle using the same keymap
vim.keymap.set("n", "<leader>fx", function()
  local file = vim.fn.expand("%")
  local perms = vim.fn.getfperm(file)
  local is_executable = string.match(perms, "x", -1) ~= nil
  local escaped_file = vim.fn.shellescape(file)
  if is_executable then
    vim.cmd("silent !chmod -x " .. escaped_file)
    vim.notify("Removed executable permission", vim.log.levels.INFO)
  else
    vim.cmd("silent !chmod +x " .. escaped_file)
    vim.notify("Added executable permission", vim.log.levels.INFO)
  end
end, { desc = "Toggle executable permission" })

-- If this is a bash script, make it executable, and execute it in a tmux pane on the right
-- Using a tmux pane allows me to easily select text
-- Had to include quotes around "%" because there are some apple dirs that contain spaces, like iCloud
vim.keymap.set("n", "<leader>cb", function()
  local file = vim.fn.expand("%") -- Get the current file name
  local first_line = vim.fn.getline(1) -- Get the first line of the file
  if string.match(first_line, "^#!/") then -- If first line contains shebang
    local escaped_file = vim.fn.shellescape(file) -- Properly escape the file name for shell commands
    -- Execute the script on a tmux pane on the right. On my mac I use zsh, so
    -- running this script with bash to not execute my zshrc file after
    -- vim.cmd("silent !tmux split-window -h -l 60 'bash -c \"" .. escaped_file .. "; exec bash\"'")
    -- `-l 60` specifies the size of the tmux pane, in this case 60 columns
    vim.cmd(
      "silent !tmux split-window -h -l 60 'bash -c \""
        .. escaped_file
        .. "; echo; echo Press any key to exit...; read -n 1; exit\"'"
    )
  else
    vim.cmd("echo 'Not a script. Shebang line not found.'")
  end
end, { desc = "[P]BASH, execute file" })

-- -- If this is a bash script, make it executable, and execute it in a split pane on the right
-- -- Had to include quotes around "%" because there are some apple dirs that contain spaces, like iCloud
-- vim.keymap.set("n", "<leader>cb", function()
--   local file = vim.fn.expand("%") -- Get the current file name
--   local first_line = vim.fn.getline(1) -- Get the first line of the file
--   if string.match(first_line, "^#!/") then -- If first line contains shebang
--     local escaped_file = vim.fn.shellescape(file) -- Properly escape the file name for shell commands
--     vim.cmd("!chmod +x " .. escaped_file) -- Make the file executable
--     vim.cmd("vsplit") -- Split the window vertically
--     vim.cmd("terminal " .. escaped_file) -- Open terminal and execute the file
--     vim.cmd("startinsert") -- Enter insert mode, recommended by echasnovski on Reddit
--   else
--     vim.cmd("echo 'Not a script. Shebang line not found.'")
--   end
-- end, { desc = "[P]Execute bash script in pane on the right" })

-- If this is a .go file, execute it in a tmux pane on the right
-- Using a tmux pane allows me to easily select text
-- Had to include quotes around "%" because there are some apple dirs that contain spaces, like iCloud
vim.keymap.set("n", "<leader>cg", function()
  local file = vim.fn.expand("%") -- Get the current file name
  if string.match(file, "%.go$") then -- Check if the file is a .go file
    local file_dir = vim.fn.expand("%:p:h") -- Get the directory of the current file
    -- local escaped_file = vim.fn.shellescape(file) -- Properly escape the file name for shell commands
    -- local command_to_run = "go run " .. escaped_file
    local command_to_run = "go run *.go"
    -- `-l 60` specifies the size of the tmux pane, in this case 60 columns
    local cmd = "silent !tmux split-window -h -l 60 'cd "
      .. file_dir
      .. ' && echo "'
      .. command_to_run
      .. '\\n" && bash -c "'
      .. command_to_run
      .. "; echo; echo Press enter to exit...; read _\"'"
    vim.cmd(cmd)
  else
    vim.cmd("echo 'Not a Go file.'") -- Notify the user if the file is not a Go file
  end
end, { desc = "[P]GOLANG, execute file" })

-- -- If this is a .go file, execute it in a split pane on the right
-- -- Had to include quotes around "%" because there are some apple dirs that contain spaces, like iCloud
-- vim.keymap.set("n", "<leader>cg", function()
--   local file = vim.fn.expand("%") -- Get the current file name
--   if string.match(file, "%.go$") then -- Check if the file is a .go file
--     local escaped_file = vim.fn.shellescape(file) -- Properly escape the file name for shell commands
--     vim.cmd("split") -- Split the window vertically
--     vim.cmd("terminal go run " .. escaped_file) -- Run the file in a terminal pane
--     vim.cmd("startinsert") -- Enter insert mode in the terminal
--   else
--     vim.cmd("echo 'Not a Go file.'") -- Notify the user if the file is not a Go file
--   end
-- end, { desc = "[P]Execute Go file in pane on the right" })

-- -- Toggle a tmux pane on the right in bash, in the same directory as the current file
-- -- Opening it in bash because it's faster, I don't have to run my .zshrc file,
-- -- which pulls from my repo and a lot of other stuff
-- vim.keymap.set("n", "<leader>f.", function()
--   local file_dir = vim.fn.expand("%:p:h") -- Get the directory of the current file
--   local pane_width = 60
--   local right_pane_id =
--     vim.fn.system("tmux list-panes -F '#{pane_id} #{pane_width}' | awk '$2 == " .. pane_width .. " {print $1}'")
--   if right_pane_id ~= "" then
--     -- If the right pane exists, close it
--     vim.fn.system("tmux kill-pane -t " .. right_pane_id)
--   else
--     -- -- If the right pane doesn't exist, open it
--     -- vim.fn.system("tmux split-window -h -l " .. pane_width .. " 'cd " .. file_dir .. " && bash'")
--     -- If the right pane doesn't exist, open it with zsh and no-pull parameter
--     vim.fn.system("tmux split-window -h -l " .. pane_width .. " 'cd " .. file_dir .. " && DISABLE_PULL=1 zsh'")
--   end
-- end, { desc = "[P]Open (toggle) current dir in right tmux pane" })

-- HACK: Neovim Toggle Terminal on Tmux Pane at the Bottom (or Right)
-- https://youtu.be/33gQ9p-Zp0I
--
-- Toggle a tmux pane on the right in zsh, in the same directory as the current file
--
-- Notice I'm setting the variable DISABLE_PULL=1, because in my zshrc file,
-- I check if this variable is set, if it is, I don't pull github repos, to save time
--
-- I keep track of the opened dir lamw25wmal, and if it changes, the next time I
-- bring up the tmux pane, it will open the path of the new dir
--
-- I defined it as a function, because I call this function from the
-- mini.files plugin to open the highlighted dir in a tmux pane on the right
M.tmux_pane_function = function(dir)
  -- NOTE: variable that controls the auto-cd behavior
  local auto_cd_to_new_dir = true
  -- NOTE: Variable to control pane direction: 'right' or 'bottom'
  -- If you modify this, make sure to also modify TMUX_PANE_DIRECTION in the
  -- zsh-vi-mode section on the .zshrc file
  -- Also modify this in your tmux.conf file if you want it to work when in tmux
  -- copy-mode
  local pane_direction = vim.g.tmux_pane_direction or "right"
  -- NOTE: Below, the first number is the size of the pane if split horizontally,
  -- the 2nd number is the size of the pane if split vertically
  local pane_size = (pane_direction == "right") and 60 or 15
  local move_key = (pane_direction == "right") and "C-l" or "C-k"
  local split_cmd = (pane_direction == "right") and "-h" or "-v"
  -- if no dir is passed, use the current file's directory
  local file_dir = dir or vim.fn.expand("%:p:h")
  -- Simplified this, was checking if a pane existed
  local has_panes = vim.fn.system("tmux list-panes | wc -l"):gsub("%s+", "") ~= "1"
  -- Check if the current pane is zoomed (maximized)
  local is_zoomed = vim.fn.system("tmux display-message -p '#{window_zoomed_flag}'"):gsub("%s+", "") == "1"
  -- Escape the directory path for shell
  local escaped_dir = file_dir:gsub("'", "'\\''")
  -- If any additional pane exists
  if has_panes then
    if is_zoomed then
      -- Compare the stored pane directory with the current file directory
      if auto_cd_to_new_dir and vim.g.tmux_pane_dir ~= escaped_dir then
        -- If different, cd into the new dir
        vim.fn.system("tmux send-keys -t :.+ 'cd \"" .. escaped_dir .. "\"' Enter")
        -- Update the stored directory to the new one
        vim.g.tmux_pane_dir = escaped_dir
      end
      -- If zoomed, unzoom and switch to the correct pane
      vim.fn.system("tmux resize-pane -Z")
      vim.fn.system("tmux send-keys " .. move_key)
    else
      -- If not zoomed, zoom current pane
      vim.fn.system("tmux resize-pane -Z")
    end
  else
    -- Store the initial directory in a Neovim variable
    if vim.g.tmux_pane_dir == nil then
      vim.g.tmux_pane_dir = escaped_dir
    end
    -- If no pane exists, open it with zsh and DISABLE_PULL variable
    vim.fn.system(
      "tmux split-window "
        .. split_cmd
        .. " -l "
        .. pane_size
        .. " 'cd \""
        .. escaped_dir
        .. "\" && DISABLE_PULL=1 zsh'"
    )
    vim.fn.system("tmux send-keys " .. move_key)
    -- Resolve zsh-vi-mode issue for first-time pane
    vim.fn.system("tmux send-keys Escape i")
  end
end
-- -- I don't use tmux anymore, so disabling this keymap as I'll use it elsewhere
-- -- If I execute the function without an argument, it will open the dir where the
-- -- current file lives
-- vim.keymap.set({ "n", "v", "i" }, "<M-t>", function()
--   M.tmux_pane_function()
-- end, { desc = "[P]Terminal on tmux pane" })

-- -- Open a tmux pane on the right in bash, in the same directory as the current file
-- -- Opening it in bash because it's faster, I don't have to run my .zshrc file,
-- -- which pulls from my repo and a lot of other stuff
-- vim.keymap.set("n", "<leader>f.", function()
--   local file_dir = vim.fn.expand("%:p:h") -- Get the directory of the current file
--   -- `-l 60` specifies the size of the tmux pane, in this case 60 columns
--   local cmd = "silent !tmux split-window -h -l 60 'cd " .. file_dir .. " && bash'"
--   vim.cmd(cmd)
-- end, { desc = "[P]Open current dir in right tmux pane" })

-- This will add 3 lines:
-- 1. File path with the wordname Filename: first, then the path, and Go project name
-- 2. Just the filepath
-- 3. Name that I will use with `go mod init`
vim.keymap.set({ "n", "v", "i" }, "<M-z>", function()
  local filePath = vim.fn.expand("%:~") -- Gets the file path relative to the home directory
  local fileName = vim.fn.expand("%:t") -- Gets the name of the file
  local goProjectPath = filePath:gsub("^~/", ""):gsub("/[^/]+$", "") -- Removes the ~/ at the start and the filename at the end
  -- Add .com to github and insert username
  goProjectPath = goProjectPath:gsub("github", "github.com/linkarzu")
  -- Add "go mod init" to the beginning
  goProjectPath = "go mod init " .. goProjectPath
  local lineToInsert = "Filename: " .. filePath
  local row, _ = unpack(vim.api.nvim_win_get_cursor(0)) -- Get the current row number
  -- Insert line with 'Filename: ' and insert blank lines right after
  vim.api.nvim_buf_set_lines(0, row - 1, row - 0, false, { lineToInsert })
  vim.api.nvim_buf_set_lines(0, row, row, false, { "" }) -- blank line
  vim.api.nvim_buf_set_lines(0, row, row, false, { "" }) -- blank line
  vim.api.nvim_buf_set_lines(0, row, row, false, { "" }) -- blank line
  -- Insert second line with just the path
  vim.api.nvim_buf_set_lines(0, row, row + 1, false, { filePath })
  -- Check if the file is a main.go file
  if fileName == "main.go" then
    -- Insert third line with the Go project name
    vim.api.nvim_buf_set_lines(0, row + 1, row + 2, false, { goProjectPath })
    vim.cmd("normal! V2j")
    vim.cmd("normal gcc")
  else
    vim.cmd("normal! V1j")
    vim.cmd("normal gcc")
  end
end, { desc = "[P]Insert filename with path and go project name at cursor" })

-- -- Paste file path by itself
-- vim.keymap.set("n", "<leader>fp", function()
--   local filePath = vim.fn.expand("%:~") -- Gets the file path relative to the home directory
--   local lineToInsert = filePath
--   local row, _ = unpack(vim.api.nvim_win_get_cursor(0)) -- Get the current row number
--   -- Insert line, leave cursor current position
--   vim.api.nvim_buf_set_lines(0, row - 1, row - 0, false, { lineToInsert })
--   -- Comment out the newly inserted line using the plugin's 'gcc' command
--   vim.cmd("normal gcc")
--   -- Insert a blank line below the current line
--   vim.api.nvim_buf_set_lines(0, row, row, false, { "" })
-- end, { desc = "[P]Insert filename with path at cursor" })

-- -- Paste file path with the wordname Filename: first
-- vim.keymap.set("n", "<leader>fz", function()
--   local filePath = vim.fn.expand("%:~") -- Gets the file path relative to the home directory
--   local lineToInsert = "Filename: " .. filePath
--   local row, _ = unpack(vim.api.nvim_win_get_cursor(0)) -- Get the current row number
--   -- Insert line, leave cursor current position
--   vim.api.nvim_buf_set_lines(0, row - 1, row - 0, false, { lineToInsert })
--   -- Comment out the newly inserted line using the plugin's 'gcc' command
--   vim.cmd("normal gcc")
--   -- Insert a blank line below the current line
--   vim.api.nvim_buf_set_lines(0, row, row, false, { "" })
-- end, { desc = "[P]Insert filename with path at cursor" })

-- I save a lot, and normally do it with `:w<CR>`, but I guess this will be
-- easier on my fingers
-- Original lazyvim.org keymap for this was "Other Window", but I never used it
vim.keymap.set("n", "<M-w>", function()
  vim.cmd("write")
end, { desc = "[P]Write current file" })

-- ############################################################################

-- Set up a keymap to refresh the current buffer
vim.keymap.set("n", "<leader>br", function()
  -- Reloads the file to reflect the changes
  vim.cmd("edit!")
  print("Buffer reloaded")
end, { desc = "[P]Reload current buffer" })

-- ############################################################################
--                             Image section
-- ############################################################################

-- There's confusion with the pasting image keymaps. I have 2 keymaps:
-- One pastes the image in the same dir as the file, using the img-clip plugin settings
-- One pastes the image in the "assets" dir, useful for my blog or re-using images
-- lamw26wmal
--
-- HACK: View and paste images in Neovim like in Obsidian
-- https://youtu.be/0O3kqGwNzTI
--
-- Paste images
-- I tried using <C-v> but duh, that's used for visual block mode
--
-- img-clip puts the image link on a new line below the cursor (a linewise
-- put), so on a "- " bullet the bullet stayed empty and the image landed
-- under it. A one-line link now goes where the cursor is: "- " + M-a gives
-- "- ![Image](./...)". Multi-line templates (typst's #figure) stay on their
-- own lines. It used to reload the file with :edit! to show the image, which
-- folded every heading again; snacks.image finds a new image on hover
vim.keymap.set({ "n", "i" }, "<M-a>", function()
  local row, col = unpack(vim.api.nvim_win_get_cursor(0))
  local line = vim.api.nvim_get_current_line()
  -- in normal mode the cursor is on a character, the link goes after it
  local at = vim.api.nvim_get_mode().mode:sub(1, 1) == "i" and col or math.min(#line, col + 1)
  local count = vim.api.nvim_buf_line_count(0)
  local pasted_image = require("img-clip").paste_image()
  if not pasted_image then
    return
  end
  local added = vim.api.nvim_buf_line_count(0) - count
  local link = vim.api.nvim_buf_get_lines(0, row, row + 1, false)[1]
  if added == 1 and link and link:find("](", 1, true) then
    vim.api.nvim_buf_set_lines(0, row, row + 1, false, {})
    local before, after = line:sub(1, at), line:sub(at + 1)
    -- a space between the text and the link when the text doesn't end in one
    local space = (before ~= "" and not before:match("%s$")) and " " or ""
    vim.api.nvim_buf_set_lines(0, row - 1, row, false, { before .. space .. link .. after })
    local finish = #before + #space + #link
    if vim.api.nvim_get_mode().mode:sub(1, 1) ~= "i" then
      finish = finish - 1
    end
    vim.api.nvim_win_set_cursor(0, { row, finish })
  end
  -- "Update" saves only if the buffer has been modified since the last save
  vim.cmd("silent! update")
end, { desc = "[P]Paste image from system clipboard" })

-- snacks.image previews an image only with the cursor on its ![...](...)
-- link, so on "- ![Image](...)" with the cursor on the "-" nothing showed.
-- Its hover asks at_cursor for the image, and when the cursor isn't on one
-- this answers with the first image of the cursor's line
do
  local ok, doc = pcall(require, "snacks.image.doc")
  if ok and doc.at_cursor and not doc.linkarzu_line_images then
    doc.linkarzu_line_images = true
    local at_cursor = doc.at_cursor
    doc.at_cursor = function(cb)
      at_cursor(function(src, pos)
        if src then
          return cb(src, pos)
        end
        local row = vim.api.nvim_win_get_cursor(0)[1]
        doc.find(vim.api.nvim_get_current_buf(), function(imgs)
          -- find also returns the next line's images, only this line counts
          for _, img in ipairs(imgs) do
            if img.range and img.range[1] <= row and img.range[3] >= row then
              return cb(img.src, img.pos)
            end
          end
          cb()
        end, { from = row, to = row + 1 })
      end)
    end
  end
end

-------------------------------------------------------------------------------
--                       Assets directory
-------------------------------------------------------------------------------

-- NOTE: Configuration for image storage path
-- Change this to customize where images are stored relative to the assets directory
-- If below you use "img/imgs", it will store in "assets/img/imgs"
-- Added option to choose image format and resolution lamw26wmal
local IMAGE_STORAGE_PATH = "img/imgs"

-- This function is used in 2 places in the paste images in assets dir section
-- finds the assets/img/imgs directory going one dir at a time and returns the full path
local function find_assets_dir()
  local dir = vim.fn.expand("%:p:h")
  while dir ~= "/" do
    local full_path = dir .. "/assets/" .. IMAGE_STORAGE_PATH
    if vim.fn.isdirectory(full_path) == 1 then
      return full_path
    end
    dir = vim.fn.fnamemodify(dir, ":h")
  end
  return nil
end

-- Since I need to store these images in a different directory, I pass the options to img-clip
local function handle_image_paste(img_dir)
  local function paste_image(dir_path, file_name, ext, cmd)
    return require("img-clip").paste_image({
      dir_path = dir_path,
      use_absolute_path = false,
      relative_to_current_file = false,
      file_name = file_name,
      extension = ext or "avif",
      process_cmd = cmd or "convert - -quality 75 avif:-",
    })
  end
  local temp_buf = vim.api.nvim_create_buf(false, true) -- Create an unlisted, scratch buffer
  vim.api.nvim_set_current_buf(temp_buf) -- Switch to the temporary buffer
  local temp_image_path = vim.fn.tempname() .. ".avif"
  local image_pasted =
    paste_image(vim.fn.fnamemodify(temp_image_path, ":h"), vim.fn.fnamemodify(temp_image_path, ":t:r"))
  vim.api.nvim_buf_delete(temp_buf, { force = true }) -- Delete the buffer
  vim.fn.delete(temp_image_path) -- Delete the temporary file
  vim.defer_fn(function()
    local options = image_pasted and { "no", "yes", "format", "search" } or { "search" }
    local prompt = image_pasted and "Is this a thumbnail image? " or "No image in clipboard. Select search to continue."
    -- -- I was getting a character in the textbox, don't want to debug right now
    -- vim.cmd("stopinsert")
    vim.ui.select(options, { prompt = prompt }, function(is_thumbnail)
      if is_thumbnail == "search" then
        local assets_dir = find_assets_dir()
        -- Get the parent directory of the current file
        local current_dir = vim.fn.expand("%:p:h")
        -- remove warning: Cannot assign `string|nil` to parameter `string`
        if not assets_dir then
          print("Assets directory not found, cannot proceed with search.")
          return
        end
        -- Get the parent directory of assets_dir (removing /img/imgs)
        local base_assets_dir = vim.fn.fnamemodify(assets_dir, ":h:h:h")
        -- Count how many levels we need to go up
        local levels = 0
        local temp_dir = current_dir
        while temp_dir ~= base_assets_dir and temp_dir ~= "/" do
          levels = levels + 1
          temp_dir = vim.fn.fnamemodify(temp_dir, ":h")
        end
        -- Build the relative path
        local relative_path = levels == 0 and "./assets/" .. IMAGE_STORAGE_PATH
          or string.rep("../", levels) .. "assets/" .. IMAGE_STORAGE_PATH
        vim.api.nvim_put({ "![Image](" .. relative_path .. '){: width="500" }' }, "c", true, true)
        -- Capital "O" to move to the line above
        vim.cmd("normal! O")
        -- This "o" is to leave a blank line above
        vim.cmd("normal! o")
        vim.api.nvim_put({ "<!-- prettier-ignore -->" }, "c", true, true)
        vim.cmd("normal! jo")
        vim.api.nvim_put({ "_textimage_", "" }, "c", true, true)
        -- find image path and add a / at the end of it
        vim.cmd("normal! kkf)i/")
        -- Move one to the right and enter insert mode
        vim.cmd("normal! la")
        -- -- This puts me in insert mode where the cursor is
        -- vim.api.nvim_feedkeys("i", "n", true)
        require("auto-save").on()
        return
      end
      if not is_thumbnail then
        print("Image pasting canceled.")
        require("auto-save").on()
        return
      end
      if is_thumbnail == "format" then
        local extension_options = { "avif", "webp", "png", "jpg" }
        vim.ui.select(extension_options, {
          prompt = "Select image format:",
          default = "avif",
        }, function(selected_ext)
          if not selected_ext then
            return
          end
          -- Define proceed_with_paste with proper parameter names
          local function proceed_with_paste(process_command)
            local prefix = vim.fn.strftime("%y%m%d-")
            local function prompt_for_name()
              vim.ui.input({ prompt = "Enter image name (no spaces). Added prefix: " .. prefix }, function(input_name)
                if not input_name or input_name:match("%s") then
                  print("Invalid image name or canceled. Image not pasted.")
                  require("auto-save").on()
                  return
                end
                local full_image_name = prefix .. input_name
                local file_path = img_dir .. "/" .. full_image_name .. "." .. selected_ext
                if vim.fn.filereadable(file_path) == 1 then
                  print("Image name already exists. Please enter a new name.")
                  prompt_for_name()
                else
                  if paste_image(img_dir, full_image_name, selected_ext, process_command) then
                    vim.api.nvim_put({ '{: width="500" }' }, "c", true, true)
                    vim.cmd("normal! O")
                    vim.cmd("stopinsert")
                    vim.cmd("normal! o")
                    vim.api.nvim_put({ "<!-- prettier-ignore -->" }, "c", true, true)
                    vim.cmd("normal! j$o")
                    vim.cmd("stopinsert")
                    vim.api.nvim_put({ "__" }, "c", true, true)
                    vim.cmd("normal! h")
                    vim.cmd("silent! update")
                    vim.cmd("edit!")
                    require("auto-save").on()
                  else
                    print("No image pasted. File not updated.")
                    require("auto-save").on()
                  end
                end
              end)
            end
            prompt_for_name()
          end
          -- Resolution prompt handling
          vim.ui.select({ "Yes", "No" }, {
            prompt = "Change image resolution?",
            default = "No",
          }, function(resize_choice)
            local process_cmd
            if resize_choice == "Yes" then
              vim.ui.input({
                prompt = "Enter max height (default 1080): ",
                default = "1080",
              }, function(height_input)
                local height = tonumber(height_input) or 1080
                process_cmd = string.format("convert - -resize x%d -quality 100 %s:-", height, selected_ext)
                proceed_with_paste(process_cmd)
              end)
            else
              process_cmd = "convert - -quality 75 " .. selected_ext .. ":-"
              proceed_with_paste(process_cmd)
            end
          end)
        end)
        return
      end
      local prefix = vim.fn.strftime("%y%m%d-") .. (is_thumbnail == "yes" and "thux-" or "")
      local function prompt_for_name()
        vim.ui.input({ prompt = "Enter image name (no spaces). Added prefix: " .. prefix }, function(input_name)
          if not input_name or input_name:match("%s") then
            print("Invalid image name or canceled. Image not pasted.")
            require("auto-save").on()
            return
          end
          local full_image_name = prefix .. input_name
          local file_path = img_dir .. "/" .. full_image_name .. ".avif"
          if vim.fn.filereadable(file_path) == 1 then
            print("Image name already exists. Please enter a new name.")
            prompt_for_name()
          else
            if paste_image(img_dir, full_image_name) then
              vim.api.nvim_put({ '{: width="500" }' }, "c", true, true)
              -- Create new line above and force normal mode
              vim.cmd("normal! O")
              vim.cmd("stopinsert") -- Explicitly exit insert mode
              -- Create blank line above and force normal mode
              vim.cmd("normal! o")
              vim.cmd("stopinsert")
              vim.api.nvim_put({ "<!-- prettier-ignore -->" }, "c", true, true)
              -- Move down and create new line (without staying in insert mode)
              vim.cmd("normal! j$o")
              vim.cmd("stopinsert")
              vim.api.nvim_put({ "__" }, "c", true, true)
              vim.cmd("normal! h") -- Position cursor between underscores
              vim.cmd("silent! update")
              vim.cmd("edit!")
              require("auto-save").on()
            else
              print("No image pasted. File not updated.")
              require("auto-save").on()
            end
          end
        end)
      end
      prompt_for_name()
    end)
  end, 100)
end

local function process_image()
  -- Any of these 2 work to toggle auto-save
  -- vim.cmd("ASToggle")
  require("auto-save").off()
  local img_dir = find_assets_dir()
  if not img_dir then
    vim.ui.select({ "yes", "no" }, {
      prompt = IMAGE_STORAGE_PATH .. " directory not found. Create it?",
      default = "yes",
    }, function(choice)
      if choice == "yes" then
        img_dir = vim.fn.getcwd() .. "/assets/" .. IMAGE_STORAGE_PATH
        vim.fn.mkdir(img_dir, "p")
        -- Start the image paste process after creating directory
        vim.defer_fn(function()
          handle_image_paste(img_dir)
        end, 100)
      else
        print("Operation cancelled - directory not created")
        require("auto-save").on()
        return
      end
    end)
    return
  end
  handle_image_paste(img_dir)
end

-- Keymap to paste images in the 'assets' directory
-- This pastes images for my blogpost, I need to keep them in a different directory
-- so I pass those options to img-clip
vim.keymap.set({ "n", "i" }, "<M-1>", process_image, { desc = "[P]Paste image 'assets' directory" })

-------------------------------------------------------------------------------

-- Rename image under cursor lamw25wmal
-- If the image is referenced multiple times in the file, it will also rename
-- all the other occurrences in the file
vim.keymap.set("n", "<leader>iR", function()
  local function get_image_path()
    -- Get the current line
    local line = vim.api.nvim_get_current_line()
    -- Pattern to match image path in Markdown
    local image_pattern = "%[.-%]%((.-)%)"
    -- Extract relative image path
    local _, _, image_path = string.find(line, image_pattern)
    return image_path
  end
  -- Get the image path
  local image_path = get_image_path()
  if not image_path then
    vim.api.nvim_echo({ { "No image found under the cursor", "WarningMsg" } }, false, {})
    return
  end
  -- Check if it's a URL
  if string.sub(image_path, 1, 4) == "http" then
    vim.api.nvim_echo({ { "URL images cannot be renamed.", "WarningMsg" } }, false, {})
    return
  end
  -- Get absolute paths
  local current_file_path = vim.fn.expand("%:p:h")
  local absolute_image_path = current_file_path .. "/" .. image_path
  -- Check if file exists
  if vim.fn.filereadable(absolute_image_path) == 0 then
    vim.api.nvim_echo(
      { { "Image file does not exist:\n", "ErrorMsg" }, { absolute_image_path, "ErrorMsg" } },
      false,
      {}
    )
    return
  end
  -- Get directory and extension of current image
  local dir = vim.fn.fnamemodify(absolute_image_path, ":h")
  local ext = vim.fn.fnamemodify(absolute_image_path, ":e")
  local current_name = vim.fn.fnamemodify(absolute_image_path, ":t:r")
  -- Prompt for new name
  vim.ui.input({ prompt = "Enter new name (without extension): ", default = current_name }, function(new_name)
    if not new_name or new_name == "" then
      vim.api.nvim_echo({ { "Rename cancelled", "WarningMsg" } }, false, {})
      return
    end
    -- Construct new path
    local new_absolute_path = dir .. "/" .. new_name .. "." .. ext
    -- Check if new filename already exists
    if vim.fn.filereadable(new_absolute_path) == 1 then
      vim.api.nvim_echo({ { "File already exists: " .. new_absolute_path, "ErrorMsg" } }, false, {})
      return
    end
    -- Rename the file
    local success, err = os.rename(absolute_image_path, new_absolute_path)
    if success then
      -- Get the old and new filenames (without path)
      local old_filename = vim.fn.fnamemodify(absolute_image_path, ":t")
      local new_filename = vim.fn.fnamemodify(new_absolute_path, ":t")
      -- -- Debug prints
      -- print("Old filename:", old_filename)
      -- print("New filename:", new_filename)
      -- Get buffer content
      local lines = vim.api.nvim_buf_get_lines(0, 0, -1, false)
      -- print("Number of lines in buffer:", #lines)
      -- Replace the text in each line that contains the old filename
      for i = 0, #lines - 1 do
        local line = lines[i + 1]
        -- First find the image markdown pattern with explicit end
        local img_start, img_end = line:find("!%[.-%]%(.-%)")
        if img_start and img_end then
          -- Get just the exact markdown part without any extras
          local markdown_part = line:match("!%[.-%]%(.-%)")
          -- Replace old filename with new filename
          local escaped_old = old_filename:gsub("[%-%.%+%[%]%(%)%$%^%%%?%*]", "%%%1")
          local escaped_new = new_filename:gsub("[%%]", "%%%%")
          -- Replace in the exact markdown part
          local new_markdown = markdown_part:gsub(escaped_old, escaped_new)
          -- Replace that exact portion in the line
          vim.api.nvim_buf_set_text(
            0,
            i,
            img_start - 1,
            i,
            img_start + #markdown_part - 1, -- Use exact length of markdown part
            { new_markdown }
          )
        end
      end
      -- "Update" saves only if the buffer has been modified since the last save
      vim.cmd("update")
      vim.api.nvim_echo({
        { "Image renamed successfully", "Normal" },
      }, false, {})
    else
      vim.api.nvim_echo({
        { "Failed to rename image:\n", "ErrorMsg" },
        { tostring(err), "ErrorMsg" },
      }, false, {})
    end
  end)
end, { desc = "[P]Rename image under cursor" })

-- HACK: Upload images from Neovim to Imgur
-- https://youtu.be/Lzl_0SzbUBo
--
-- Upload images to my own imgur account (authenticated)
--
-- NOTE: This command is for macOS because that's the OS I use
-- if you use Linux, it will try, but if it fails you'll have to adapt the
-- `local upload_command` and make sure you have the dependencies needed
--
-- NOTE: Issue where image in clipboard was not "detected" has been fixed
--
-- This script uploads images to Imgur using an access token, and refreshes the token if it's expired.
-- It reads environment variables from a specified file and updates them as needed.
--
-- If you want to upload the images to your own imgur account, follow the
-- registration quickstart section in https://apidocs.imgur.com/
-- You can use postman's web version or the desktop app, the instructions tell
-- you even how to import imgur's api collection in postman lamw25wmal
--
-- For the new postman version go to the `Imgur API` folder, then click on the
-- `Authorization` tab, set the auth type to `oauth 2.0`, fill in the fields in
-- the `Configure new token` section, and click `Get New Access Token` at the
-- bottom, this will give you a lot of details including the refresh token
--
-- Configuration:
-- - Ensure your environment variables are stored in a file formatted as `VARIABLE="value"`.
-- NOTE: Here's a sample file to copy and paste:
-- IMGUR_ACCESS_TOKEN="xxxxxxx"
-- IMGUR_REFRESH_TOKEN="yyyyyyy"
-- IMGUR_CLIENT_ID="zzzzzz"
-- IMGUR_CLIENT_SECRET="wwwwww"
--
-- Path to your environment variables file
local env_file_path = vim.fn.expand("~/Library/Mobile Documents/com~apple~CloudDocs/github/imgur_credentials")
-- Configuration variables
-- update these names to match the names you have in the file above
local access_token_var = "IMGUR_ACCESS_TOKEN"
local refresh_token_var = "IMGUR_REFRESH_TOKEN"
local client_id_var = "IMGUR_CLIENT_ID"
local client_secret_var = "IMGUR_CLIENT_SECRET"
-- Keymap setup
vim.keymap.set({ "n", "i" }, "<M-i>", function()
  vim.notify("UPLOADING IMAGE TO IMGUR...", vim.log.levels.INFO)
  -- Slight delay to show the message
  vim.defer_fn(function()
    -- Function to read environment variables from the specified file
    local function load_env_variables()
      local env_vars = {}
      local file = io.open(env_file_path, "r")
      if file then
        for line in file:lines() do
          -- Updated pattern to match lines without 'export'
          for key, value in string.gmatch(line, '([%w_]+)="([^"]+)"') do
            env_vars[key] = value
          end
        end
        file:close()
      else
        vim.notify("Failed to open " .. env_file_path .. " to load environment variables.", vim.log.levels.ERROR)
      end
      return env_vars
    end
    -- Load environment variables
    local env_vars = load_env_variables()
    -- Set environment variables in Neovim
    for key, value in pairs(env_vars) do
      vim.fn.setenv(key, value)
    end
    -- Retrieve the necessary variables
    local imgur_access_token = env_vars[access_token_var]
    local imgur_refresh_token = env_vars[refresh_token_var]
    local imgur_client_id = env_vars[client_id_var]
    local imgur_client_secret = env_vars[client_secret_var]
    if not imgur_access_token or imgur_access_token == "" then
      vim.notify(
        "Imgur Access Token not found. Please set " .. access_token_var .. " in your environment file.",
        vim.log.levels.ERROR
      )
      return
    end
    -- Predeclare the functions to handle mutual references
    local upload_to_imgur
    local refresh_access_token
    local upload_attempts = 0 -- Keep track of upload attempts to prevent infinite loops
    -- Function to refresh the access token if expired
    refresh_access_token = function(callback)
      vim.notify("Access token invalid or expired. Refreshing access token...", vim.log.levels.WARN)
      local refresh_command = string.format(
        [[curl --silent --request POST "https://api.imgur.com/oauth2/token" \
        --data "refresh_token=%s" \
        --data "client_id=%s" \
        --data "client_secret=%s" \
        --data "grant_type=refresh_token"]],
        imgur_refresh_token,
        imgur_client_id,
        imgur_client_secret
      )
      -- print("Refresh command: " .. refresh_command) -- Log the refresh command
      local new_access_token = nil
      local new_refresh_token = nil
      vim.fn.jobstart(refresh_command, {
        stdout_buffered = true,
        on_stdout = function(_, data)
          local json_data = table.concat(data, "\n")
          -- print("Refresh token response JSON: " .. json_data) -- Log the response JSON
          local response = vim.fn.json_decode(json_data)
          if response and response.access_token then
            new_access_token = response.access_token
            new_refresh_token = response.refresh_token
            -- print("New access token obtained: " .. new_access_token) -- Log the new access token
            -- print("New refresh token obtained: " .. new_refresh_token) -- Log the new refresh token
          else
            vim.notify(
              "Failed to refresh access token: " .. (response and response.error_description or "Unknown error"),
              vim.log.levels.ERROR
            )
          end
        end,
        on_exit = function()
          if new_access_token and new_refresh_token then
            -- Update environment variables in Neovim
            vim.fn.setenv(access_token_var, new_access_token)
            vim.fn.setenv(refresh_token_var, new_refresh_token)
            imgur_access_token = new_access_token
            imgur_refresh_token = new_refresh_token
            vim.notify("Access token refreshed successfully.", vim.log.levels.INFO)
            -- Write the new access token and refresh token to the environment file to persist them
            local file = io.open(env_file_path, "r+")
            if not file then
              vim.notify("Error: Could not open " .. env_file_path .. " for writing.", vim.log.levels.ERROR)
              return
            end
            local content = file:read("*all")
            if content then
              -- Update Access Token
              local pattern_access = access_token_var .. '="[^"]*"'
              local replacement_access = access_token_var .. '="' .. new_access_token .. '"'
              content = content:gsub(pattern_access, replacement_access)
              -- Update Refresh Token
              local pattern_refresh = refresh_token_var .. '="[^"]*"'
              local replacement_refresh = refresh_token_var .. '="' .. new_refresh_token .. '"'
              content = content:gsub(pattern_refresh, replacement_refresh)
              file:seek("set", 0)
              file:write(content)
              file:close()
            else
              vim.notify("Failed to read " .. env_file_path .. " content.", vim.log.levels.ERROR)
              file:close()
            end
            -- Reload environment variables from the environment file
            env_vars = load_env_variables()
            for key, value in pairs(env_vars) do
              vim.fn.setenv(key, value)
            end
            -- Callback after refreshing the token
            if callback then
              callback()
            end
          else
            vim.notify("Failed to refresh access token.", vim.log.levels.ERROR)
          end
        end,
      })
    end
    -- Function to execute image upload command to Imgur
    upload_to_imgur = function()
      upload_attempts = upload_attempts + 1
      if upload_attempts > 2 then
        vim.notify("Maximum upload attempts reached. Please check your credentials.", vim.log.levels.ERROR)
        return
      end
      -- Detect the operating system
      local is_mac = vim.fn.has("macunix") == 1
      local is_linux = vim.fn.has("unix") == 1 and not is_mac
      local clipboard_command = ""
      if is_mac then
        -- macOS command to get image from clipboard
        clipboard_command =
          [[osascript -e 'get the clipboard as «class PNGf»' | sed 's/«data PNGf//; s/»//' | xxd -r -p]]
      elseif is_linux then
        -- Linux command to get image from clipboard using xclip
        clipboard_command = [[xclip -selection clipboard -t image/png -o]]
        -- Alternative for Wayland-based systems (uncomment if needed)
        -- clipboard_command = [[wl-paste --type image/png]]
      else
        vim.notify("Unsupported operating system for clipboard image upload.", vim.log.levels.ERROR)
        return
      end
      local upload_command = string.format(
        [[
          %s \
          | curl --silent --write-out "HTTPSTATUS:%%{http_code}" --request POST --form "image=@-" \
          --header "Authorization: Bearer %s" "https://api.imgur.com/3/image"
        ]],
        clipboard_command,
        imgur_access_token
      )
      -- print("Upload command: " .. upload_command) -- Log the upload command
      local url = nil
      local error_status = nil
      local error_message = nil
      local account_id = nil
      vim.fn.jobstart(upload_command, {
        stdout_buffered = true,
        on_stdout = function(_, data)
          local output = table.concat(data, "\n")
          local json_data, http_status = output:match("^(.*)HTTPSTATUS:(%d+)$")
          if not json_data or not http_status then
            -- print("Failed to parse response and HTTP status code.")
            error_status = nil
            error_message = "Unknown error"
            return
          end
          -- print("Upload response JSON: " .. json_data)
          -- print("HTTP status code: " .. http_status)
          local response = vim.fn.json_decode(json_data)
          error_status = tonumber(http_status)
          if error_status >= 200 and error_status < 300 and response and response.success then
            url = response.data.link
            account_id = response.data.account_id
            -- print("Upload successful. URL: " .. url)
          else
            -- Extract error message from different possible response formats
            if response.data and response.data.error then
              error_message = response.data.error
            elseif response.errors and response.errors[1] and response.errors[1].detail then
              error_message = response.errors[1].detail
            else
              error_message = "Unknown error"
            end
            -- print("Upload failed. Status: " .. tostring(error_status) .. ", Error: " .. error_message)
          end
        end,
        on_exit = function()
          if url and account_id ~= vim.NIL and account_id ~= nil then
            -- Format the URL as Markdown
            local markdown_url = string.format("![imgur](%s)", url)
            vim.notify("Image uploaded to Imgur.", vim.log.levels.INFO)
            -- Insert formatted Markdown link into buffer at cursor position
            local row, col = unpack(vim.api.nvim_win_get_cursor(0))
            vim.api.nvim_buf_set_text(0, row - 1, col, row - 1, col, { markdown_url })
          elseif error_status == 401 or error_status == 429 then
            vim.notify("Access token expired or invalid, refreshing...", vim.log.levels.WARN)
            refresh_access_token(function()
              upload_to_imgur()
            end)
          elseif error_status == 400 and error_message == "We don't support that file type!" then
            vim.notify("Failed to upload image: " .. error_message, vim.log.levels.ERROR)
          else
            vim.notify("Failed to upload image to Imgur: " .. (error_message or "Unknown error"), vim.log.levels.ERROR)
          end
        end,
      })
    end
    -- Attempt to upload the image
    upload_to_imgur()
  end, 100)
end, { desc = "[P]Paste image to Imgur" })

-- -- Upload images to imgur, this uploads the images UN-authentiated, it means
-- -- it uploads them anonymously, not tied to your account
-- -- used this as a start
-- -- https://github.com/evanpurkhiser/image-paste.nvim/blob/main/lua/image-paste.lua
-- -- Configuration:
-- -- Path to your environment variables file
-- local env_file_path = vim.fn.expand("~/Library/Mobile Documents/com~apple~CloudDocs/github/imgur_credentials")
-- vim.keymap.set({ "n", "v", "i" }, "<C-f>", function()
--   print("UPLOADING IMAGE TO IMGUR...")
--   -- Slight delay to show the message
--   vim.defer_fn(function()
--     -- Function to read environment variables from the specified file
--     local function load_env_variables()
--       local env_vars = {}
--       local file = io.open(env_file_path, "r")
--       if file then
--         for line in file:lines() do
--           for key, value in string.gmatch(line, 'export%s+([%w_]+)="([^"]+)"') do
--             env_vars[key] = value
--           end
--         end
--         file:close()
--       else
--         print("Failed to open " .. env_file_path .. " to load environment variables.")
--       end
--       return env_vars
--     end
--     -- Load environment variables
--     local env_vars = load_env_variables()
--     -- Retrieve the Imgur Client ID from the loaded environment variables
--     local imgur_client_id = env_vars["IMGUR_CLIENT_ID"]
--     if not imgur_client_id or imgur_client_id == "" then
--       print("Imgur Client ID not found. Please set IMGUR_CLIENT_ID in your environment file.")
--       return
--     end
--     -- Function to execute image upload command to Imgur
--     local function upload_to_imgur()
--       local upload_command = string.format(
--         [[
--         osascript -e "get the clipboard as «class PNGf»" | sed "s/«data PNGf//; s/»//" | xxd -r -p \
--         | curl --silent --fail --request POST --form "image=@-" \
--           --header "Authorization: Client-ID %s" "https://api.imgur.com/3/upload" \
--         | jq --raw-output .data.link
--       ]],
--         imgur_client_id
--       )
--       local url = nil
--       vim.fn.jobstart(upload_command, {
--         stdout_buffered = true,
--         on_stdout = function(_, data)
--           url = vim.fn.join(data):gsub("^%s*(.-)%s*$", "%1")
--         end,
--         on_exit = function(_, exit_code)
--           if exit_code == 0 and url ~= "" then
--             -- Format the URL as Markdown
--             local markdown_url = string.format("![imgur](%s)", url)
--             print("Image uploaded to Imgur: " .. markdown_url)
--             -- Insert formatted Markdown link into buffer at cursor position
--             local row, col = unpack(vim.api.nvim_win_get_cursor(0))
--             vim.api.nvim_buf_set_text(0, row - 1, col, row - 1, col, { markdown_url })
--           else
--             print("Failed to upload image to Imgur.")
--           end
--         end,
--       })
--     end
--     -- Call the upload function
--     upload_to_imgur()
--   end, 100)
-- end, { desc = "[P]Paste image to Imgur" })

-- ############################################################################

-- HACK: Upload images from Neovim to Imgur
-- https://youtu.be/Lzl_0SzbUBo
--
-- Open image under cursor in the Preview app (macOS)
vim.keymap.set("n", "<leader>io", function()
  local function get_image_path()
    -- Get the current line
    local line = vim.api.nvim_get_current_line()
    -- Pattern to match image path in Markdown
    local image_pattern = "%[.-%]%((.-)%)"
    -- Extract relative image path
    local _, _, image_path = string.find(line, image_pattern)
    return image_path
  end
  -- Get the image path
  local image_path = get_image_path()
  if image_path then
    -- Check if the image path starts with "http" or "https"
    if string.sub(image_path, 1, 4) == "http" then
      print("URL image, use 'gx' to open it in the default browser.")
    else
      -- Construct absolute image path
      local current_file_path = vim.fn.expand("%:p:h")
      local absolute_image_path = current_file_path .. "/" .. image_path
      -- Construct command to open image in Preview
      local command = "open -a Preview " .. vim.fn.shellescape(absolute_image_path)
      -- Execute the command
      local success = os.execute(command)
      if success then
        print("Opened image in Preview: " .. absolute_image_path)
      else
        print("Failed to open image in Preview: " .. absolute_image_path)
      end
    end
  else
    print("No image found under the cursor")
  end
end, { desc = "[P](macOS) Open image under cursor in Preview" })

-- Copy the full path of the image under the cursor to the system clipboard
vim.keymap.set("n", "<leader>ip", function()
  local line = vim.api.nvim_get_current_line()
  local _, _, image_path = string.find(line, "%[.-%]%((.-)%)")

  if not image_path then
    vim.notify("No image found under the cursor", vim.log.levels.WARN)
    return
  end

  local full_image_path = image_path
  if not image_path:match("^https?://") then
    if not image_path:match("^/") then
      full_image_path = vim.fn.expand("%:p:h") .. "/" .. image_path
    end
    full_image_path = vim.fn.fnamemodify(full_image_path, ":p")
  end

  vim.fn.setreg("+", full_image_path)
  vim.notify("Copied image path: " .. full_image_path, vim.log.levels.INFO)
end, { desc = "[P]Copy full image path to system clipboard" })

-- ############################################################################

-- HACK: Upload images from Neovim to Imgur
-- https://youtu.be/Lzl_0SzbUBo
--
-- Open image under cursor in Finder (macOS)
--
-- THIS ONLY WORKS IF YOU'RE NNNNNOOOOOOTTTTT USING ABSOLUTE PATHS,
-- BUT INSTEAD YOURE USING RELATIVE PATHS
--
-- If using absolute paths, use the default `gx` to open the image instead
vim.keymap.set("n", "<leader>if", function()
  local function get_image_path()
    -- Get the current line
    local line = vim.api.nvim_get_current_line()
    -- Pattern to match image path in Markdown
    local image_pattern = "%[.-%]%((.-)%)"
    -- Extract relative image path
    local _, _, image_path = string.find(line, image_pattern)
    return image_path
  end
  -- Get the image path
  local image_path = get_image_path()
  if image_path then
    -- Check if the image path starts with "http" or "https"
    if string.sub(image_path, 1, 4) == "http" then
      print("URL image, use 'gx' to open it in the default browser.")
    else
      -- Construct absolute image path
      local current_file_path = vim.fn.expand("%:p:h")
      local absolute_image_path = current_file_path .. "/" .. image_path
      -- Open the containing folder in Finder or forklift and select the image file
      -- Line below for finder
      -- local command = "open -R " .. vim.fn.shellescape(absolute_image_path)
      -- Line below for forklift
      local command = "open -a ForkLift " .. vim.fn.shellescape(absolute_image_path)
      local success = vim.fn.system(command)
      if success == 0 then
        print("Opened image in Finder: " .. absolute_image_path)
      else
        print("Failed to open image in Finder: " .. absolute_image_path)
      end
    end
  else
    print("No image found under the cursor")
  end
end, { desc = "[P](macOS) Open image under cursor in Finder" })

-- ############################################################################

-- HACK: Upload images from Neovim to Imgur
-- https://youtu.be/Lzl_0SzbUBo
--
-- Delete image file under cursor using trash app (macOS)
vim.keymap.set("n", "<leader>id", function()
  local function get_image_path()
    local line = vim.api.nvim_get_current_line()
    local image_pattern = "%[.-%]%((.-)%)"
    local _, _, image_path = string.find(line, image_pattern)
    if not image_path then
      local typst_pattern = '#?image%(%s*"([^"]+)"'
      _, _, image_path = string.find(line, typst_pattern)
    end
    return image_path
  end
  local image_path = get_image_path()
  if not image_path then
    vim.api.nvim_echo({ { "No image found under the cursor", "WarningMsg" } }, false, {})
    return
  end
  if string.sub(image_path, 1, 4) == "http" then
    vim.api.nvim_echo({ { "URL image cannot be deleted from disk.", "WarningMsg" } }, false, {})
    return
  end
  local current_file_path = vim.fn.expand("%:p:h")
  local absolute_image_path = current_file_path .. "/" .. image_path
  -- Check if file exists
  if vim.fn.filereadable(absolute_image_path) == 0 then
    vim.api.nvim_echo(
      { { "Image file does not exist:\n", "ErrorMsg" }, { absolute_image_path, "ErrorMsg" } },
      false,
      {}
    )
    return
  end
  if vim.fn.executable("trash") == 0 then
    vim.api.nvim_echo({
      { "- Trash utility not installed. Make sure to install it first\n", "ErrorMsg" },
      { "- In macOS run `brew install trash`\n", nil },
    }, false, {})
    return
  end
  -- Cannot see the popup as the cursor is on top of the image name, so saving
  -- its position, will move it to the top and then move it back
  local current_pos = vim.api.nvim_win_get_cursor(0) -- Save cursor position
  vim.api.nvim_win_set_cursor(0, { 1, 0 }) -- Move to top
  vim.ui.select({ "yes", "no" }, { prompt = "Delete image file? " }, function(choice)
    vim.api.nvim_win_set_cursor(0, current_pos) -- Move back to image line
    if choice == "yes" then
      local success, _ = pcall(function()
        vim.fn.system({ "trash", vim.fn.fnameescape(absolute_image_path) })
      end)
      -- Verify if file still exists after deletion attempt
      if success and vim.fn.filereadable(absolute_image_path) == 1 then
        -- Try with rm if trash deletion failed
        -- Keep in mind that if deleting with `rm` the images won't go to the
        -- macos trash app, they'll be gone
        -- This is useful in case trying to delete imaes mounted in a network
        -- drive, like for my blogpost lamw25wmal
        --
        -- Cannot see the popup as the cursor is on top of the image name, so saving
        -- its position, will move it to the top and then move it back
        current_pos = vim.api.nvim_win_get_cursor(0) -- Save cursor position
        vim.api.nvim_win_set_cursor(0, { 1, 0 }) -- Move to top
        vim.ui.select({ "yes", "no" }, { prompt = "Trash deletion failed. Try with rm command? " }, function(rm_choice)
          vim.api.nvim_win_set_cursor(0, current_pos) -- Move back to image line
          if rm_choice == "yes" then
            local rm_success, _ = pcall(function()
              vim.fn.system({ "rm", vim.fn.fnameescape(absolute_image_path) })
            end)
            if rm_success and vim.fn.filereadable(absolute_image_path) == 0 then
              vim.api.nvim_echo({
                { "Image file deleted from disk using rm:\n", "Normal" },
                { absolute_image_path, "Normal" },
              }, false, {})
              -- require("image").clear()
              vim.cmd("edit!")
              vim.cmd("normal! dd")
            else
              vim.api.nvim_echo({
                { "Failed to delete image file with rm:\n", "ErrorMsg" },
                { absolute_image_path, "ErrorMsg" },
              }, false, {})
            end
          end
        end)
      elseif success and vim.fn.filereadable(absolute_image_path) == 0 then
        vim.api.nvim_echo({
          { "Image file deleted from disk:\n", "Normal" },
          { absolute_image_path, "Normal" },
        }, false, {})
        -- require("image").clear()
        vim.cmd("edit!")
        vim.cmd("normal! dd")
      else
        vim.api.nvim_echo({
          { "Failed to delete image file:\n", "ErrorMsg" },
          { absolute_image_path, "ErrorMsg" },
        }, false, {})
      end
    else
      vim.api.nvim_echo({ { "Image deletion canceled.", "Normal" } }, false, {})
    end
  end)
end, { desc = "[P](macOS) Delete image file under cursor" })

-- ############################################################################

-- -- HACK: Upload images from Neovim to Imgur
-- -- https://youtu.be/Lzl_0SzbUBo
-- --
-- -- Refresh the images in the current buffer
-- -- Useful if you delete an actual image file and want to see the changes
-- -- without having to re-open neovim
-- vim.keymap.set("n", "<leader>ir", function()
--   -- First I clear the images
--   -- require("image").clear()
--   -- I'm using [[ ]] to escape the special characters in a command
--   -- vim.cmd([[lua require("image").clear()]])
--   -- Reloads the file to reflect the changes
--   vim.cmd("edit!")
--   print("Images refreshed")
-- end, { desc = "[P]Refresh images" })

-- ############################################################################

-- -- HACK: Upload images from Neovim to Imgur
-- -- https://youtu.be/Lzl_0SzbUBo
-- --
-- -- Set up a keymap to clear all images in the current buffer
-- vim.keymap.set("n", "<leader>ic", function()
--   -- This is the command that clears the images
--   -- require("image").clear()
--   -- I'm using [[ ]] to escape the special characters in a command
--   -- vim.cmd([[lua require("image").clear()]])
--   print("Images cleared")
-- end, { desc = "[P]Clear images" })

-- ############################################################################
--                         Begin of markdown section
-- ############################################################################

-- Copy all HTTPS links in current buffer to clipboard (one per line) lamw26wmal
vim.keymap.set("n", "<leader>ml", function()
  -- Get all lines in current buffer
  local lines = vim.api.nvim_buf_get_lines(0, 0, -1, false)
  -- Prepare a set for unique URLs and an ordered list to preserve first-seen order
  local seen = {}
  local urls = {}
  -- Lua pattern for https URLs
  local pat = "https://%S+"
  -- Characters to trim from the end of a found URL (common closers/punctuation)
  local function rtrim_url(u)
    -- Remove trailing ), ], }, ., ,, ;, :, ?, !, ', ", >
    while u:match("[%)%]%}%.%,%;%:%?%!%'%\">%)]$") do
      u = u:sub(1, #u - 1)
    end
    -- Balance a trailing unmatched ')' from markdown links like (https://...))
    local open_paren = select(2, u:gsub("%(", ""))
    local close_paren = select(2, u:gsub("%)", ""))
    if close_paren > open_paren and u:sub(-1) == ")" then
      u = u:sub(1, #u - 1)
    end
    return u
  end
  -- Scan each line and collect matches
  for _, line in ipairs(lines) do
    for m in line:gmatch(pat) do
      local url = rtrim_url(m)
      if not seen[url] then
        seen[url] = true
        table.insert(urls, url)
      end
    end
  end
  -- If none found, inform and exit
  if #urls == 0 then
    print("No https URLs found in buffer")
    return
  end
  -- Join and copy to system clipboard register +
  local blob = table.concat(urls, "\n")
  vim.fn.setreg("+", blob)
  -- Also put into unnamed register
  vim.fn.setreg('"', blob)
  -- Notify how many were copied
  print(("Copied %d URL(s) to clipboard"):format(#urls))
end, { desc = "[P]Markdown: copy all https links in buffer to clipboard" })

-- Check if Marksman LSP is running, start it if not, otherwise restart lamw26wmal
vim.keymap.set("n", "<leader>mR", function()
  local is_running = false
  for _, client in ipairs(vim.lsp.get_clients()) do
    if client.name == "marksman" then
      is_running = true
      break
    end
  end
  if is_running then
    vim.cmd("LspRestart marksman")
    vim.notify("Marksman LSP restarted", vim.log.levels.INFO)
  else
    vim.cmd("LspStart marksman")
    vim.notify("Marksman LSP started", vim.log.levels.INFO)
  end
end, { desc = "[P]Start/Restart Marksman LSP" })

-- Select text inside codeblocks lamw26wmal
-- Select everything between the opening ```<lang> and the closing ``` fences
vim.keymap.set("n", "vio", function()
  -- Find opening fence above cursor
  local cur = vim.fn.line(".")
  local open = nil
  for l = cur, 1, -1 do
    if vim.fn.getline(l):match("^%s*```%S+") then
      open = l
      break
    end
  end
  if not open then
    print("No opening ```<lang> fence found")
    return
  end
  -- Find closing fence below the opening one
  local close = nil
  for l = open + 1, vim.fn.line("$") do
    if vim.fn.getline(l):match("^%s*```%s*$") then
      close = l
      break
    end
  end
  if not close then
    print("No closing ``` fence found")
    return
  end
  if close - open <= 1 then
    print("Code-block is empty")
    return
  end
  -- Visual-select lines open+1 .. close-1
  vim.cmd(("normal! %dGV%dG"):format(open + 1, close - 1))
end, { desc = "[P]Select inside fenced code-block" })

-- Keymap to auto-format and save all Markdown files in the CURRENT REPOSITORY,
-- lamw26wmal if the TOC is not updated, this will take care of it
vim.keymap.set("n", "<leader>mfA", function()
  -- Get the root directory of the git repository
  local git_root = vim.fn.systemlist("git rev-parse --show-toplevel")[1]
  if not git_root or git_root == "" then
    print("Could not determine the root directory for the Git repository.")
    return
  end
  -- Find all Markdown files in the repository
  local find_command = string.format("find %s -type f -name '*.md'", vim.fn.shellescape(git_root))
  local handle = io.popen(find_command)
  if not handle then
    print("Failed to execute the find command.")
    return
  end
  local result = handle:read("*a")
  handle:close()
  if result == "" then
    print("No Markdown files found in the repository.")
    return
  end
  -- Format and save each Markdown file
  for file in result:gmatch("[^\r\n]+") do
    local bufnr = vim.fn.bufadd(file)
    vim.fn.bufload(bufnr)
    require("conform").format({ bufnr = bufnr })
    -- Save the buffer to write changes to disk
    vim.api.nvim_buf_call(bufnr, function()
      vim.cmd("write")
    end)
    print("Formatted and saved: " .. file)
  end
end, { desc = "[P]Format and save all Markdown files in the repo" })

local function process_embeds_in_buffer(bufnr)
  local lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
  local embeds = {}
  local seen = {}
  local target_line = nil
  local current_section = nil
  local lines_to_remove = {}
  local protected_sections = {
    ["YouTube video"] = true,
    ["Other videos mentioned"] = true,
  }
  -- Collect embeds and find target section
  for i, line in ipairs(lines) do
    if line:match("^##%s+") then
      current_section = line:match("^##%s+(.-)%s*$")
    end
    if line:match("^## If you like my content, and want to support me") then
      target_line = i
    end
    if line:match("^{%% include embed/youtube.html id=") then
      if not protected_sections[current_section] then
        if not seen[line] then
          table.insert(embeds, line)
          seen[line] = true
        end
        table.insert(lines_to_remove, i)
      end
    end
  end
  if not target_line then
    return { error = "Target section 'If you like my content...' not found" }
  end
  -- Existing section handling
  local existing_section_start, existing_section_end = nil, nil
  for i = 1, #lines do
    if lines[i]:match("^## Other videos mentioned") then
      existing_section_start = i
      for j = i + 1, #lines do
        if lines[j]:match("^## ") then
          existing_section_end = j - 1
          break
        end
        existing_section_end = j
      end
      break
    end
  end
  -- Build new lines
  local new_lines = {}
  for i, line in ipairs(lines) do
    local in_removed = vim.tbl_contains(lines_to_remove, i)
    local in_existing_section = existing_section_start and i >= existing_section_start and i <= existing_section_end
    if not in_removed and not in_existing_section then
      table.insert(new_lines, line)
    end
  end
  -- Find new target position
  local new_target_pos = nil
  for i, line in ipairs(new_lines) do
    if line:match("^## If you like my content") then
      new_target_pos = i
      break
    end
  end
  if not new_target_pos then
    return { error = "Couldn't find target position after processing" }
  end
  -- Insert new section if embeds found
  if #embeds > 0 then
    local section_content = { "## Other videos mentioned", "" }
    for _, embed in ipairs(embeds) do
      table.insert(section_content, embed)
      table.insert(section_content, "")
    end
    table.insert(section_content, "")
    for i = #section_content, 1, -1 do
      table.insert(new_lines, new_target_pos, section_content[i])
    end
  end
  vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, new_lines)
  return {
    moved = #embeds,
    message = #embeds > 0 and ("Moved " .. #embeds .. " embeds to 'Other videos mentioned' section")
      or "No embeds to move",
  }
end

-- Move youtube embeds in my blogpost to their own section for the current
-- buffer lamw26wmal
-- http://youtube.com/post/Ugkx5K4nL8AtcH2Fjg6pyzQPamyqEugK-HNh?si=-pONtWziiB58yqmT
vim.keymap.set("n", "<leader>mfy", function()
  local result = process_embeds_in_buffer(0)
  if result.error then
    print(result.error)
  else
    print(result.message)
  end
end, { desc = "[P]Move YouTube embeds to dedicated section" })

-- Keymap youtube embeds for ALL the markdown files in the current repository
-- This will auto-format them, so don't worry about running and auto format for
-- all markdown files afterwards
vim.keymap.set("n", "<leader>mfY", function()
  local git_root = vim.fn.systemlist("git rev-parse --show-toplevel")[1]
  if not git_root or git_root == "" then
    print("Could not determine Git repository root.")
    return
  end
  local find_command = string.format("find %s -type f -name '*.md'", vim.fn.shellescape(git_root))
  local handle = io.popen(find_command)
  if not handle then
    print("Failed to find Markdown files.")
    return
  end
  local files = {}
  for file in handle:lines() do
    table.insert(files, file)
  end
  handle:close()
  if #files == 0 then
    print("No Markdown files found in repository.")
    return
  end
  for _, file in ipairs(files) do
    local bufnr = vim.fn.bufadd(file)
    vim.fn.bufload(bufnr)
    local result = process_embeds_in_buffer(bufnr)
    vim.api.nvim_buf_call(bufnr, function()
      vim.cmd("write")
    end)
    local status = result.error and ("Error: " .. result.error) or result.message
    print(string.format("%s: %s", file, status))
  end
end, { desc = "[P]Move YouTube embeds in all repo Markdown files" })

-- HACK: My complete Neovim markdown setup and workflow in 2024
-- https://youtu.be/c0cuvzK1SDo

-- Mappings for creating new groups that don't exist
-- When I press leader, I want to modify the name of the options shown
-- "m" is for "markdown" and "t" is for "todo"
-- https://github.com/folke/which-key.nvim?tab=readme-ov-file#%EF%B8%8F-mappings
local wk = require("which-key")
wk.add({
  {
    mode = { "n" },
    { "<leader>t", group = "[P]todo" },
  },
  {
    mode = { "n", "v" },
    { "<leader>m", group = "[P]markdown" },
    { "<leader>mf", group = "[P]fold" },
    { "<leader>mh", group = "[P]headings increase/decrease" },
    { "<leader>ml", group = "[P]links" },
    { "<leader>ms", group = "[P]spell" },
    { "<leader>msl", group = "[P]language" },
  },
})

-- Summon Claude from an H2 of the daily note, see config/modules/claude_ideas.lua
-- Still being tested, so it only loads on a machine that has the switch file
-- ~/github/dotfiles-private/neovim/claude-ideas-on (empty is fine), delete
-- that file to turn it off
if vim.uv.fs_stat(vim.fn.expand("~/github/dotfiles-private/neovim/claude-ideas-on")) then
  wk.add({ { "<leader>a", group = "[P]Claude ideas" } })
  local claude_ideas = require("config.modules.claude_ideas")
  claude_ideas.setup()
  vim.keymap.set("n", "<leader>aa", claude_ideas.summon, { desc = "[P]Send this idea's @claude lines" })
  -- Ctrl-s sends too, in normal and insert mode, when the cursor is under an
  -- idea with @claude lines (or on an @newcl; block); anywhere else it saves
  -- like LazyVim's <C-s>. summon saves the note itself before it sends. The
  -- ask boxes and the Harper picker keep their own buffer <C-s>
  vim.keymap.set({ "n", "i" }, "<C-s>", function()
    if not claude_ideas.can_send() then
      vim.api.nvim_feedkeys(vim.keycode("<cmd>w<cr><esc>"), "n", false)
      return
    end
    -- leave insert mode first, so the save that formats the note runs on a
    -- normal mode buffer, like <leader>aa
    vim.cmd("stopinsert")
    vim.schedule(claude_ideas.summon)
  end, { desc = "[P]Send this idea's @claude lines, or save" })
  vim.keymap.set("n", "<leader>aq", claude_ideas.answer, { desc = "[P]Answer waiting question, or show the last answer" })
  vim.keymap.set("n", "<leader>al", claude_ideas.conversation, { desc = "[P]Conversation sidebar" })
  vim.keymap.set("n", "<leader>af", claude_ideas.float, { desc = "[P]This idea in a float" })
  vim.keymap.set("n", "<leader>ad", claude_ideas.changes, { desc = "[P]Changes since the last run" })
  vim.keymap.set("n", "<leader>ag", claude_ideas.run_diff, { desc = "[P]Diff of this idea's last run" })
  vim.keymap.set("n", "<leader>aG", claude_ideas.run_diffs, { desc = "[P]Diffs of this idea's runs, pick one" })
  vim.keymap.set("n", "<leader>ah", claude_ideas.history, { desc = "[P]Ideas, latest first" })
  vim.keymap.set("n", "<leader>ap", function()
    claude_ideas.history({ pending = true })
  end, { desc = "[P]Ideas pending or with prompts not sent, every day" })
  vim.keymap.set("n", "<leader>as", claude_ideas.stop, { desc = "[P]Stop this idea" })
  vim.keymap.set("n", "<leader>ai", claude_ideas.interrupt, { desc = "[P]Stop this idea and send new lines now" })
  vim.keymap.set("n", "<leader>aA", claude_ideas.archive_all, { desc = "[P]Archive every done idea" })
  vim.keymap.set("n", "<leader>au", claude_ideas.archive_toggle, { desc = "[P]Archive or unarchive this idea" })
  vim.keymap.set("n", "<leader>an", function()
    claude_ideas.new_section({ keymap = true })
  end, { desc = "[P]New idea (like ;newcl), on a task moves it in" })
  vim.keymap.set("x", "<leader>an", function()
    local first, last = vim.fn.line("v"), vim.fn.line(".")
    if first > last then
      first, last = last, first
    end
    vim.cmd("normal! \27")
    claude_ideas.new_section({ keymap = true, first = first - 1, last = last - 1 })
  end, { desc = "[P]New idea with the selected tasks moved in" })
  vim.keymap.set("n", "<leader>aN", function()
    claude_ideas.new_linked()
  end, { desc = "[P]New idea linking the one I'm in as context" })
  vim.keymap.set("n", "<leader>aH", function()
    claude_ideas.new_linked({ handoff = true })
  end, { desc = "[P]Hand off this idea to a new one, linked both ways" })
  vim.keymap.set("n", "<leader>ar", claude_ideas.prompt_below, { desc = "[P]Reply with an @cl; line below (like o ;cl)" })
end

-- Alternative solution proposed by @cashplease-s9m in my video
-- My complete Neovim markdown setup and workflow in 2025
-- https://youtu.be/1YEbKDlxfss
vim.keymap.set(
  "v",
  "<leader>mj",
  ":g/^\\s*$/d<CR>:nohlsearch<CR>",
  { desc = "[P]Delete newlines in selected text (join)" }
)

-- Convert an IPv4 address to an integer so subnet math stays simple.
local subnet_hover_focus_id = "subnet_hover"

-- Convert an IPv4 address to an integer so subnet math stays simple.
local function ip_to_int(ip_str)
  local a, b, c, d = ip_str:match("^(%d+)%.(%d+)%.(%d+)%.(%d+)$")
  a, b, c, d = tonumber(a), tonumber(b), tonumber(c), tonumber(d)
  if not a or not b or not c or not d then
    return nil
  end
  if a > 255 or b > 255 or c > 255 or d > 255 then
    return nil
  end
  return (((a * 256 + b) * 256 + c) * 256 + d)
end

-- Convert the integer representation back to a dotted IPv4 string.
local function int_to_ip(num)
  local bit = bit or bit32
  local a = bit.band(bit.rshift(num, 24), 0xFF)
  local b = bit.band(bit.rshift(num, 16), 0xFF)
  local c = bit.band(bit.rshift(num, 8), 0xFF)
  local d = bit.band(num, 0xFF)
  return table.concat({ a, b, c, d }, ".")
end

-- Parse and validate a CIDR string like 10.10.10.1/24.
local function parse_cidr(cidr_text)
  local ip, prefix = cidr_text:match("^(%d+%.%d+%.%d+%.%d+)%/(%d+)$")
  if not ip or not prefix then
    return nil, "No CIDR found"
  end

  local ip_int = ip_to_int(ip)
  if not ip_int then
    return nil, "No CIDR found"
  end

  local prefix_num = tonumber(prefix)
  if not prefix_num or prefix_num < 0 or prefix_num > 32 then
    return nil, "Invalid CIDR prefix"
  end

  return {
    ip = ip,
    ip_int = ip_int,
    prefix = prefix_num,
    cidr = cidr_text,
  }
end

-- Calculate subnet details once so both mappings can reuse the same values.
local function get_subnet_info(cidr_text)
  local cidr, err = parse_cidr(cidr_text)
  if not cidr then
    return nil, err
  end

  local bit = bit or bit32
  local mask = cidr.prefix == 0 and 0 or bit.band(bit.lshift(0xFFFFFFFF, 32 - cidr.prefix), 0xFFFFFFFF)
  local network = bit.band(cidr.ip_int, mask)
  local broadcast = bit.bor(network, bit.band(bit.bnot(mask), 0xFFFFFFFF))

  local first_host = network
  local last_host = broadcast
  local usable_hosts = broadcast - network + 1

  -- Follow RFC-style handling for point-to-point and host routes.
  if cidr.prefix < 31 then
    first_host = network + 1
    last_host = broadcast - 1
    usable_hosts = math.max(broadcast - network - 1, 0)
  end

  return {
    cidr = cidr.cidr,
    prefix = cidr.prefix,
    network = network,
    broadcast = broadcast,
    mask = mask,
    first_host = first_host,
    last_host = last_host,
    usable_hosts = usable_hosts,
  }
end

-- Reuse the same subnet math for future networks with the current prefix.
local function get_subnet_info_from_network(network, prefix)
  return get_subnet_info(string.format("%s/%d", int_to_ip(network), prefix))
end

-- Show the next 5 same-size subnets as: CIDR first_usable-last_usable.
local function get_next_subnet_lines(subnet)
  local next_subnet_lines = { "", "Next 5 subnets:" }
  local subnet_size = 2 ^ (32 - subnet.prefix)
  local next_subnets = {}
  local max_cidr_len = 0

  for i = 1, 5 do
    local next_network = subnet.network + (subnet_size * i)
    local next_subnet = get_subnet_info_from_network(next_network, subnet.prefix)
    local cidr = string.format("%s/%d", int_to_ip(next_subnet.network), next_subnet.prefix)
    local range = string.format("%s-%s", int_to_ip(next_subnet.first_host), int_to_ip(next_subnet.last_host))

    max_cidr_len = math.max(max_cidr_len, #cidr)
    next_subnets[#next_subnets + 1] = {
      cidr = cidr,
      range = range,
    }
  end

  -- Pad shorter CIDRs so every range starts in the same column.
  for _, next_subnet in ipairs(next_subnets) do
    next_subnet_lines[#next_subnet_lines + 1] =
      string.format("%-" .. max_cidr_len .. "s %s", next_subnet.cidr, next_subnet.range)
  end

  return next_subnet_lines
end

-- Grab the exact token under the cursor, using spaces as the boundaries.
local function get_token_under_cursor()
  local line = vim.api.nvim_get_current_line()
  if line == "" then
    return nil
  end

  local col = vim.api.nvim_win_get_cursor(0)[2] + 1
  col = math.min(col, #line)

  if line:sub(col, col):match("%s") then
    return nil
  end

  local start_col = col
  while start_col > 1 and not line:sub(start_col - 1, start_col - 1):match("%s") do
    start_col = start_col - 1
  end

  local end_col = col
  while end_col < #line and not line:sub(end_col + 1, end_col + 1):match("%s") do
    end_col = end_col + 1
  end

  return line:sub(start_col, end_col)
end

-- Show subnet information in the same hover-style popup used by LSP docs.
local function show_subnet_popup(cidr_text)
  local subnet, err = get_subnet_info(cidr_text)
  if not subnet then
    local msg = err == "Invalid CIDR prefix" and "Invalid CIDR prefix" or "No CIDR found under cursor"
    vim.notify(msg, vim.log.levels.WARN)
    return
  end

  local popup_lines = {
    string.format("%s-%s", int_to_ip(subnet.first_host), int_to_ip(subnet.last_host)),
    int_to_ip(subnet.mask),
    string.format("Usable hosts: %d", subnet.usable_hosts),
  }

  vim.list_extend(popup_lines, get_next_subnet_lines(subnet))

  vim.lsp.util.open_floating_preview(popup_lines, "markdown", {
    border = "rounded",
    focus_id = subnet_hover_focus_id,
  })
end

-- Visual mode usage:
-- 1. Select a CIDR like 10.110.167.0/24
-- 2. Press <space>mS
-- 3. Copies "- RANGE <network> - <broadcast>" to the clipboard
vim.keymap.set("v", "<space>mS", function()
  local start_row, start_col = unpack(vim.fn.getpos("'<"), 2, 3)
  local end_row, end_col = unpack(vim.fn.getpos("'>"), 2, 3)
  local lines = vim.api.nvim_buf_get_lines(0, start_row - 1, end_row, false)
  local selected_text = table.concat(lines, "\n"):sub(start_col, #lines == 1 and end_col or -1)

  local subnet, err = get_subnet_info(selected_text)
  if not subnet then
    if err == "Invalid CIDR prefix" then
      vim.notify("Invalid CIDR prefix", vim.log.levels.WARN)
      return
    end
    vim.notify("No CIDR found in selection", vim.log.levels.WARN)
    return
  end

  local output = string.format("- RANGE %s - %s", int_to_ip(subnet.network), int_to_ip(subnet.broadcast))
  vim.fn.setreg("+", output)
  vim.notify("Subnet range copied to clipboard", vim.log.levels.INFO)
end, { desc = "[P]Markdown: copy subnet range" })

vim.keymap.set("n", "<space>mS", function()
  show_subnet_popup(get_token_under_cursor())
end, { desc = "[P]Markdown: show subnet info" })

-- -- In visual mode, delete all newlines within selected text
-- -- I like keeping my bulletpoints one after the next, sometimes formatting gets
-- -- in the way and they mess up, so this allows me to select all of them and just
-- -- delete newlines in between lamw25wmal
-- vim.keymap.set("v", "<leader>mj", function()
--   -- Get the visual selection range
--   local start_row = vim.fn.line("v")
--   local end_row = vim.fn.line(".")
--   -- Ensure start_row is less than or equal to end_row
--   if start_row > end_row then
--     start_row, end_row = end_row, start_row
--   end
--   -- Loop through each line in the selection
--   local current_row = start_row
--   while current_row <= end_row do
--     local line = vim.api.nvim_buf_get_lines(0, current_row - 1, current_row, false)[1]
--     -- vim.notify("Checking line " .. current_row .. ": " .. (line or ""), vim.log.levels.INFO)
--     -- If the line is empty, delete it and adjust end_row
--     if line == "" then
--       vim.cmd(current_row .. "delete")
--       end_row = end_row - 1
--     else
--       current_row = current_row + 1
--     end
--   end
-- end, { desc = "[P]Delete newlines in selected text (join)" })

-- Toggle bullet point at the beginning of the current line in normal mode
-- If in a multiline paragraph, make sure the cursor is on the line at the top
-- "d" is for "dash" lamw25wmal
vim.keymap.set("n", "<leader>md", function()
  -- Get the current cursor position
  local cursor_pos = vim.api.nvim_win_get_cursor(0)
  local current_buffer = vim.api.nvim_get_current_buf()
  local start_row = cursor_pos[1] - 1
  local col = cursor_pos[2]
  -- Get the current line
  local line = vim.api.nvim_buf_get_lines(current_buffer, start_row, start_row + 1, false)[1]
  -- Check if the line already starts with a bullet point
  if line:match("^%s*%-") then
    -- Remove the bullet point from the start of the line
    line = line:gsub("^%s*%-", "")
    vim.api.nvim_buf_set_lines(current_buffer, start_row, start_row + 1, false, { line })
    return
  end
  -- Search for newline to the left of the cursor position
  local left_text = line:sub(1, col)
  local bullet_start = left_text:reverse():find("\n")
  if bullet_start then
    bullet_start = col - bullet_start
  end
  -- Search for newline to the right of the cursor position and in following lines
  local right_text = line:sub(col + 1)
  local bullet_end = right_text:find("\n")
  local end_row = start_row
  while not bullet_end and end_row < vim.api.nvim_buf_line_count(current_buffer) - 1 do
    end_row = end_row + 1
    local next_line = vim.api.nvim_buf_get_lines(current_buffer, end_row, end_row + 1, false)[1]
    if next_line == "" then
      break
    end
    right_text = right_text .. "\n" .. next_line
    bullet_end = right_text:find("\n")
  end
  if bullet_end then
    bullet_end = col + bullet_end
  end
  -- Extract lines
  local text_lines = vim.api.nvim_buf_get_lines(current_buffer, start_row, end_row + 1, false)
  local text = table.concat(text_lines, "\n")
  -- Add bullet point at the start of the text
  local new_text = "- " .. text
  local new_lines = vim.split(new_text, "\n")
  -- Set new lines in buffer
  vim.api.nvim_buf_set_lines(current_buffer, start_row, end_row + 1, false, new_lines)
end, { desc = "[P]Toggle bullet point (dash)" })

local function find_markdown_bullet_chunk(lines, start_line)
  local total_lines = #lines
  if start_line < 0 or start_line >= total_lines then
    return nil
  end
  while start_line > 0 do
    local line_text = lines[start_line + 1]
    if line_text == "" or line_text:match("^%s*%-") then
      break
    end
    start_line = start_line - 1
  end
  if lines[start_line + 1] == "" and start_line < (total_lines - 1) then
    start_line = start_line + 1
  end
  local bullet_line = lines[start_line + 1]
  if not bullet_line then
    return nil
  end
  local bullet_prefix = bullet_line:match("^(%s*%- )")
  if not bullet_prefix then
    return nil
  end
  local chunk_start = start_line
  local chunk_end = start_line
  while chunk_end + 1 < total_lines do
    local next_line = lines[chunk_end + 2]
    if next_line == "" or next_line:match("^%s*%-") then
      break
    end
    chunk_end = chunk_end + 1
  end
  return chunk_start, chunk_end, bullet_prefix
end

local function toggle_markdown_bullet_strikethrough(lines, chunk_start, chunk_end, bullet_prefix)
  local first_content = lines[chunk_start + 1]:sub(#bullet_prefix + 1)
  local last_line = lines[chunk_end + 1]
  if first_content:sub(1, 1) == "~" and last_line:sub(-1) == "~" then
    if chunk_start == chunk_end then
      lines[chunk_start + 1] = bullet_prefix .. first_content:sub(2, -2)
    else
      lines[chunk_start + 1] = bullet_prefix .. first_content:sub(2)
      lines[chunk_end + 1] = last_line:sub(1, -2)
    end
    return "removed"
  end
  lines[chunk_start + 1] = bullet_prefix .. "~" .. first_content
  lines[chunk_end + 1] = lines[chunk_end + 1] .. "~"
  return "added"
end

-- Toggle strikethrough for the bullet/task chunk under the cursor.
vim.keymap.set("n", "<M-d>", function()
  vim.cmd("mkview")
  local api = vim.api
  local buf = api.nvim_get_current_buf()
  local cursor_pos = vim.api.nvim_win_get_cursor(0)
  local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
  local chunk_start, chunk_end, bullet_prefix = find_markdown_bullet_chunk(lines, cursor_pos[1] - 1)
  if not chunk_start then
    print("Not a bullet: no action taken.")
    vim.cmd("loadview")
    return
  end
  local action = toggle_markdown_bullet_strikethrough(lines, chunk_start, chunk_end, bullet_prefix)
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.notify(
    action == "removed" and "Removed bullet strikethrough" or "Added bullet strikethrough",
    vim.log.levels.INFO
  )
  vim.cmd("silent update")
  vim.cmd("loadview")
end, { desc = "[P]Toggle bullet strikethrough" })

-- Toggle strikethrough for each selected bullet/task chunk.
vim.keymap.set("v", "<M-d>", function()
  vim.cmd("mkview")
  local api = vim.api
  local buf = api.nvim_get_current_buf()
  local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
  local start_line = vim.fn.line("v") - 1
  local end_line = vim.fn.line(".") - 1
  if start_line > end_line then
    start_line, end_line = end_line, start_line
  end
  local changed = 0
  local line_idx = start_line
  while line_idx <= end_line and line_idx < #lines do
    local chunk_start, chunk_end, bullet_prefix = find_markdown_bullet_chunk(lines, line_idx)
    if chunk_start and chunk_start <= end_line and chunk_end >= start_line then
      toggle_markdown_bullet_strikethrough(lines, chunk_start, chunk_end, bullet_prefix)
      changed = changed + 1
      line_idx = chunk_end + 1
    else
      line_idx = line_idx + 1
    end
  end
  if changed == 0 then
    print("No bullets found in selection: no action taken.")
    vim.cmd("loadview")
    return
  end
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.notify("Toggled " .. changed .. " bullet strikethrough" .. (changed == 1 and "" or "s"), vim.log.levels.INFO)
  vim.cmd("silent update")
  vim.cmd("loadview")
end, { desc = "[P]Toggle selected bullet strikethroughs" })

-- HACK: Manage Markdown tasks in Neovim similar to Obsidian | Telescope to List Completed and Pending Tasks
-- https://youtu.be/59hvZl077hM
--
-- If there is no `untoggled` or `done` label on an item, mark it as done
-- and move it to the "## completed tasks" markdown heading in the same file, if
-- the heading does not exist, it will be created, if it exists, items will be
-- appended to it at the top lamw25wmal
--
-- If an item is moved to that heading, it will be added the `done` label
vim.keymap.set("n", "<M-x>", function()
  require("config.modules.markdown_tasks").toggle_done()
end, { desc = "[P]Toggle task and move it to 'done'" })

-- -- Toggle bullet point at the beginning of the current line in normal mode
-- vim.keymap.set("n", "<leader>ml", function()
--   -- Notify that the function is being executed
--   vim.notify("Executing bullet point toggle function", vim.log.levels.INFO)
--   -- Get the current cursor position
--   local cursor_pos = vim.api.nvim_win_get_cursor(0)
--   vim.notify("Cursor position: row " .. cursor_pos[1] .. ", col " .. cursor_pos[2], vim.log.levels.INFO)
--   local current_buffer = vim.api.nvim_get_current_buf()
--   local row = cursor_pos[1] - 1
--   -- Get the current line
--   local line = vim.api.nvim_buf_get_lines(current_buffer, row, row + 1, false)[1]
--   vim.notify("Current line: " .. line, vim.log.levels.INFO)
--   if line:match("^%s*%-") then
--     -- If the line already starts with a bullet point, remove it
--     vim.notify("Bullet point detected, removing it", vim.log.levels.INFO)
--     line = line:gsub("^%s*%-", "", 1)
--     vim.api.nvim_buf_set_lines(current_buffer, row, row + 1, false, { line })
--   else
--     -- Otherwise, delete the line, add a bullet point, and paste the text
--     vim.notify("No bullet point detected, adding it", vim.log.levels.INFO)
--     line = "- " .. line
--     vim.api.nvim_buf_set_lines(current_buffer, row, row + 1, false, { line })
--   end
-- end, { desc = "Toggle bullet point at the beginning of the current line" })

-- HACK: neovim spell multiple languages
-- https://youtu.be/uLFAMYFmpkE
--
-- Keymap to switch spelling language to English lamw25wmal
-- To save the language settings configured on each buffer, you need to add
-- "localoptions" to vim.opt.sessionoptions in the `lua/config/options.lua` file
vim.keymap.set("n", "<leader>msle", function()
  vim.opt_local.spelllang = "en"
  vim.cmd("echo 'Spell language set to English'")
end, { desc = "[P]Spelling language English" })

-- HACK: neovim spell multiple languages
-- https://youtu.be/uLFAMYFmpkE
--
-- Keymap to switch spelling language to Spanish lamw25wmal
vim.keymap.set("n", "<leader>msls", function()
  vim.opt_local.spelllang = "es"
  vim.cmd("echo 'Spell language set to Spanish'")
end, { desc = "[P]Spelling language Spanish" })

-- HACK: neovim spell multiple languages
-- https://youtu.be/uLFAMYFmpkE
--
-- Keymap to switch spelling language to both spanish and english lamw25wmal
vim.keymap.set("n", "<leader>mslb", function()
  vim.opt_local.spelllang = "en,es"
  vim.cmd("echo 'Spell language set to Spanish and English'")
end, { desc = "[P]Spelling language Spanish and English" })

-- HACK: neovim spell multiple languages
-- https://youtu.be/uLFAMYFmpkE
--
-- Show spelling suggestions / spell suggestions
-- NOTE: I changed this to accept the first spelling suggestion
vim.keymap.set("n", "<leader>mss", function()
  -- Simulate pressing "z=" with "m" option using feedkeys
  -- vim.api.nvim_replace_termcodes ensures "z=" is correctly interpreted
  -- 'm' is the {mode}, which in this case is 'Remap keys'. This is default.
  -- If {mode} is absent, keys are remapped.
  --
  -- I tried this keymap as usually with
  vim.cmd("normal! 1z=")
  -- But didn't work, only with nvim_feedkeys
  -- vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes("z=", true, false, true), "m", true)
end, { desc = "[P]Spelling suggestions" })

-- HACK: neovim spell multiple languages
-- https://youtu.be/uLFAMYFmpkE
--
-- markdown good, accept spell suggestion
-- Add word under the cursor as a good word
vim.keymap.set("n", "<leader>msg", function()
  vim.cmd("normal! zg")
  -- I do a write so that harper is updated
  vim.cmd("silent write")
end, { desc = "[P]Spelling add word to spellfile" })

-- HACK: neovim spell multiple languages
-- https://youtu.be/uLFAMYFmpkE
--
-- Undo zw, remove the word from the entry in 'spellfile'.
vim.keymap.set("n", "<leader>msu", function()
  vim.cmd("normal! zug")
end, { desc = "[P]Spelling undo, remove word from list" })

-- HACK: neovim spell multiple languages
-- https://youtu.be/uLFAMYFmpkE
--
-- Repeat the replacement done by |z=| for all matches with the replaced word
-- in the current window.
vim.keymap.set("n", "<leader>msr", function()
  -- vim.cmd(":spellr")
  vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes(":spellr\n", true, false, true), "m", true)
end, { desc = "[P]Spelling repeat" })

-- Apply Harper's first "Replace with" fix to every Harper diagnostic in the
-- file. A box shows every fix in its sentence first: Space skips one, a skips
-- it and adds the word to the dictionary, Ctrl-s applies the rest.
-- See config/modules/harper.lua
vim.keymap.set("n", "<leader>aS", function()
  require("config.modules.harper").fix_all()
end, { desc = "[P]Harper fix all in file" })

-- Surround the http:// url that the cursor is currently in with ``
vim.keymap.set("n", "gsu", function()
  local line = vim.api.nvim_get_current_line()
  local col = vim.api.nvim_win_get_cursor(0)[2] + 1 -- Adjust for 0-index in Lua
  -- This makes the `s` optional so it matches both http and https
  local pattern = "https?://[^ ,;'\"<>%s)]*"
  -- Find the starting and ending positions of the URL
  local s, e = string.find(line, pattern)
  while s and e do
    if s <= col and e >= col then
      -- When the cursor is within the URL
      local url = string.sub(line, s, e)
      -- Update the line with backticks around the URL
      local new_line = string.sub(line, 1, s - 1) .. "`" .. url .. "`" .. string.sub(line, e + 1)
      vim.api.nvim_set_current_line(new_line)
      vim.cmd("silent write")
      return
    end
    -- Find the next URL in the line
    s, e = string.find(line, pattern, e + 1)
    -- Save the file to update trouble list
  end
  print("No URL found under cursor")
end, { desc = "[P]Add surrounding to URL" })

-- Remap 'gss' to 'gsa`' in visual mode
-- This surrounds with inline code, that I use a lot lamw25wmal
vim.keymap.set("v", "gss", function()
  -- Use nvim_replace_termcodes to handle special characters like backticks
  local keys = vim.api.nvim_replace_termcodes("gsa`", true, false, true)
  -- Feed the keys in visual mode ('x' for visual mode)
  vim.api.nvim_feedkeys(keys, "x", false)
  -- I tried these 3, but they didn't work, I assume because of the backtick character
  -- vim.cmd("normal! gsa`")
  -- vim.cmd([[normal! gsa`]])
  -- vim.cmd("normal! gsa\\`")
end, { desc = "[P] Surround selection with backticks (inline code)" })

-- This surrounds CURRENT WORD with inline code in NORMAL MODE lamw25wmal
vim.keymap.set("n", "gss", function()
  -- Use nvim_replace_termcodes to handle special characters like backticks
  local keys = vim.api.nvim_replace_termcodes("gsaiw`", true, false, true)
  -- Feed the keys in visual mode ('x' for visual mode)
  vim.api.nvim_feedkeys(keys, "x", false)
  -- I tried these 3, but they didn't work, I assume because of the backtick character
  -- vim.cmd("normal! gsa`")
  -- vim.cmd([[normal! gsa`]])
  -- vim.cmd("normal! gsa\\`")
end, { desc = "[P] Surround selection with backticks (inline code)" })

-- In visual mode, check if the selected text is already striked through and show a message if it is
-- If not, surround it
vim.keymap.set("v", "<leader>mx", function()
  -- Get the selected text range
  local start_row, start_col = unpack(vim.fn.getpos("'<"), 2, 3)
  local end_row, end_col = unpack(vim.fn.getpos("'>"), 2, 3)
  -- Get the selected lines
  local lines = vim.api.nvim_buf_get_lines(0, start_row - 1, end_row, false)
  local selected_text = table.concat(lines, "\n"):sub(start_col, #lines == 1 and end_col or -1)
  if selected_text:match("^%~%~.*%~%~$") then
    vim.notify("Text already has strikethrough", vim.log.levels.INFO)
  else
    vim.cmd("normal 2gsa~")
  end
end, { desc = "[P]Strike through current selection" })

-- In visual mode, check if the selected text is already bold and show a message if it is
-- If not, surround it with double asterisks for bold
vim.keymap.set("v", "<leader>mb", function()
  -- Get the selected text range
  local start_row, start_col = unpack(vim.fn.getpos("'<"), 2, 3)
  local end_row, end_col = unpack(vim.fn.getpos("'>"), 2, 3)
  -- Get the selected lines
  local lines = vim.api.nvim_buf_get_lines(0, start_row - 1, end_row, false)
  local selected_text = table.concat(lines, "\n"):sub(start_col, #lines == 1 and end_col or -1)
  if selected_text:match("^%*%*.*%*%*$") then
    vim.notify("Text already bold", vim.log.levels.INFO)
  else
    vim.cmd("normal 2gsa*")
  end
end, { desc = "[P]BOLD current selection" })

-- -- Multiline unbold attempt
-- -- In normal mode, bold the current word under the cursor
-- -- If already bold, it will unbold the word under the cursor
-- -- If you're in a multiline bold, it will unbold it only if you're on the
-- -- first line
vim.keymap.set("n", "<leader>mb", function()
  local cursor_pos = vim.api.nvim_win_get_cursor(0)
  local current_buffer = vim.api.nvim_get_current_buf()
  local start_row = cursor_pos[1] - 1
  local col = cursor_pos[2]
  -- Get the current line
  local line = vim.api.nvim_buf_get_lines(current_buffer, start_row, start_row + 1, false)[1]
  -- Check if the cursor is on an asterisk
  if line:sub(col + 1, col + 1):match("%*") then
    vim.notify("Cursor is on an asterisk, run inside the bold text", vim.log.levels.WARN)
    return
  end
  -- Search for '**' to the left of the cursor position
  local left_text = line:sub(1, col)
  local bold_start = left_text:reverse():find("%*%*")
  if bold_start then
    bold_start = col - bold_start
  end
  -- Search for '**' to the right of the cursor position and in following lines
  local right_text = line:sub(col + 1)
  local bold_end = right_text:find("%*%*")
  local end_row = start_row
  while not bold_end and end_row < vim.api.nvim_buf_line_count(current_buffer) - 1 do
    end_row = end_row + 1
    local next_line = vim.api.nvim_buf_get_lines(current_buffer, end_row, end_row + 1, false)[1]
    if next_line == "" then
      break
    end
    right_text = right_text .. "\n" .. next_line
    bold_end = right_text:find("%*%*")
  end
  if bold_end then
    bold_end = col + bold_end
  end
  -- Remove '**' markers if found, otherwise bold the word
  if bold_start and bold_end then
    -- Extract lines
    local text_lines = vim.api.nvim_buf_get_lines(current_buffer, start_row, end_row + 1, false)
    local text = table.concat(text_lines, "\n")
    -- Calculate positions to correctly remove '**'
    -- vim.notify("bold_start: " .. bold_start .. ", bold_end: " .. bold_end)
    local new_text = text:sub(1, bold_start - 1) .. text:sub(bold_start + 2, bold_end - 1) .. text:sub(bold_end + 2)
    local new_lines = vim.split(new_text, "\n")
    -- Set new lines in buffer
    vim.api.nvim_buf_set_lines(current_buffer, start_row, end_row + 1, false, new_lines)
    -- vim.notify("Unbolded text", vim.log.levels.INFO)
  else
    -- Bold the word at the cursor position if no bold markers are found
    local before = line:sub(1, col)
    local after = line:sub(col + 1)
    local inside_surround = before:match("%*%*[^%*]*$") and after:match("^[^%*]*%*%*")
    if inside_surround then
      vim.cmd("normal gsd*.")
    else
      vim.cmd("normal viw")
      vim.cmd("normal 2gsa*")
    end
    vim.notify("Bolded current word", vim.log.levels.INFO)
  end
end, { desc = "[P]BOLD toggle bold markers" })

-- -- Single word/line bold
-- -- In normal mode, bold the current word under the cursor
-- -- If already bold, it will unbold the word under the cursor
-- -- This does NOT unbold multilines
-- vim.keymap.set("n", "<leader>mb", function()
--   local cursor_pos = vim.api.nvim_win_get_cursor(0)
--   -- local row = cursor_pos[1] -- Removed the unused variable
--   local col = cursor_pos[2]
--   local line = vim.api.nvim_get_current_line()
--   -- Check if the cursor is on an asterisk
--   if line:sub(col + 1, col + 1):match("%*") then
--     vim.notify("Cursor is on an asterisk, run inside the bold text", vim.log.levels.WARN)
--     return
--   end
--   -- Check if the cursor is inside surrounded text
--   local before = line:sub(1, col)
--   local after = line:sub(col + 1)
--   local inside_surround = before:match("%*%*[^%*]*$") and after:match("^[^%*]*%*%*")
--   if inside_surround then
--     vim.cmd("normal gsd*.")
--   else
--     vim.cmd("normal viw")
--     vim.cmd("normal 2gsa*")
--   end
-- end, { desc = "[P]BOLD toggle on current word or selection" })

-- -- Crate task or checkbox lamw25wmal
-- -- These are marked with <leader>x using bullets.vim
-- vim.keymap.set("n", "<leader>ml", function()
--   vim.cmd("normal! i- [ ]  ")
--   vim.cmd("startinsert")
-- end, { desc = "[P]Toggle checkbox" })

-- HACK: Manage Markdown tasks in Neovim similar to Obsidian | Telescope to List Completed and Pending Tasks
-- https://youtu.be/59hvZl077hM
--
-- Crate task or checkbox lamw26wmal
-- These are marked with <leader>x using bullets.vim
-- I used <C-l> before, but that is used for pane navigation
vim.keymap.set({ "n", "i" }, "<M-t>", function()
  -- Get the current line/row/column
  local cursor_pos = vim.api.nvim_win_get_cursor(0)
  local row, _ = cursor_pos[1], cursor_pos[2]
  local line = vim.api.nvim_get_current_line()
  -- 1) If line is empty => replace it with "- [ ] " and set cursor after the brackets
  if line:match("^%s*$") then
    local final_line = "- [ ] "
    vim.api.nvim_set_current_line(final_line)
    -- "- [ ] " is 6 characters, so cursor col = 6 places you *after* that space
    vim.api.nvim_win_set_cursor(0, { row, 6 })
    return
  end
  -- 2) Check if line already has a bullet with possible indentation: e.g. "  - Something"
  --    We'll capture "  -" (including trailing spaces) as `bullet` plus the rest as `text`.
  local bullet, text = line:match("^([%s]*[-*]%s+)(.*)$")
  if bullet then
    -- Convert bullet => bullet .. "[ ] " .. text
    local final_line = bullet .. "[ ] " .. text
    vim.api.nvim_set_current_line(final_line)
    -- Place the cursor right after "[ ] "
    -- bullet length + "[ ] " is bullet_len + 4 characters,
    -- but bullet has trailing spaces, so #bullet includes those.
    local bullet_len = #bullet
    -- We want to land after the brackets (four characters: `[ ] `),
    -- so col = bullet_len + 4 (0-based).
    vim.api.nvim_win_set_cursor(0, { row, bullet_len + 4 })
    return
  end
  -- 3) If there's text, but no bullet => prepend "- [ ] "
  --    and place cursor after the brackets
  local final_line = "- [ ] " .. line
  vim.api.nvim_set_current_line(final_line)
  -- "- [ ] " is 6 characters
  vim.api.nvim_win_set_cursor(0, { row, 6 })
end, { desc = "Convert bullet to a task or insert new task bullet" })

-- -- This was not as reliable, and is now retired
-- -- replaced with a luasnip snippet `;linkc`
-- -- In visual mode, surround the selected text with markdown link syntax
-- vim.keymap.set("v", "<leader>mll", function()
--   -- Copy what's currently in my clipboard to the register "a lamw25wmal
--   vim.cmd("let @a = getreg('+')")
--   -- delete selected text
--   vim.cmd("normal d")
--   -- Insert the following in insert mode
--   vim.cmd("startinsert")
--   vim.api.nvim_put({ "[]() " }, "c", true, true)
--   -- Move to the left, paste, and then move to the right
--   vim.cmd("normal F[pf(")
--   -- Copy what's on the "a register back to the clipboard
--   vim.cmd("call setreg('+', @a)")
--   -- Paste what's on the clipboard
--   vim.cmd("normal p")
--   -- Leave me in normal mode or command mode
--   vim.cmd("stopinsert")
--   -- Leave me in insert mode to start typing
--   -- vim.cmd("startinsert")
-- end, { desc = "[P]Convert to link" })
--
-- -- This was not as reliable, and is now retired
-- -- replaced with a luasnip snippet `;linkcex`
-- -- In visual mode, surround the selected text with markdown link syntax
-- vim.keymap.set("v", "<leader>mlt", function()
--   -- Copy what's currently in my clipboard to the register "a lamw25wmal
--   vim.cmd("let @a = getreg('+')")
--   -- delete selected text
--   vim.cmd("normal d")
--   -- Insert the following in insert mode
--   vim.cmd("startinsert")
--   vim.api.nvim_put({ '[](){:target="_blank"} ' }, "c", true, true)
--   vim.cmd("normal F[pf(")
--   -- Copy what's on the "a register back to the clipboard
--   vim.cmd("call setreg('+', @a)")
--   -- Paste what's on the clipboard
--   vim.cmd("normal p")
--   -- Leave me in normal mode or command mode
--   vim.cmd("stopinsert")
--   -- Leave me in insert mode to start typing
--   -- vim.cmd("startinsert")
-- end, { desc = "[P]Convert to link (new tab)" })

-- Paste a github link and add it in this format
-- [folke/noice.nvim](https://github.com/folke/noice.nvim)
vim.keymap.set({ "n", "v", "i" }, "<M-;>", function()
  -- Insert the text in the desired format
  vim.cmd("normal! a[]() ")
  vim.cmd("normal! F(pv2F/lyF[p")
  -- Leave me in normal mode or command mode
  vim.cmd("stopinsert")
end, { desc = "[P]Paste Github link" })

-- Paste a github link and add it in this format
-- [folke/noice.nvim](https://github.com/folke/noice.nvim){:target="\_blank"}
vim.keymap.set({ "n", "v", "i" }, "<M-:>", function()
  -- Insert the text in the desired format
  vim.cmd('normal! a[](){:target="_blank"} ')
  vim.cmd("normal! F(pv2F/lyF[p")
  -- Leave me in normal mode or command mode
  vim.cmd("stopinsert")
end, { desc = "[P]Paste Github link" })

-- -- The following are related to indentation with tab, may not work perfectly
-- -- but get the job done
-- -- To indent in insert mode use C-T and C-D and in normal mode >> and <<
-- --
-- -- I disabled these as they interfere when jumpting to different sections of
-- -- my snippets, and probably other stuff, not a good idea
-- -- Maybe look for a different key, but not tab
-- --
-- -- Increase indent with tab in normal mode
-- vim.keymap.set("n", "<Tab>", function()
--   vim.cmd("normal >>")
-- end, { desc = "[P]Increase Indent" })
--
-- -- Decrease indent with tab in normal mode
-- vim.keymap.set("n", "<S-Tab>", function()
--   vim.cmd("normal <<")
-- end, { desc = "[P]Decrease Indent" })
--
-- -- Increase indent with tab in insert mode
-- vim.keymap.set("i", "<Tab>", function()
--   vim.api.nvim_input("<C-T>")
-- end, { desc = "[P]Increase Indent" })
--
-- -- Decrease indent with tab in insert mode
-- vim.keymap.set("i", "<S-Tab>", function()
--   vim.api.nvim_input("<C-D>")
-- end, { desc = "[P]Decrease Indent" })

local markdown_heading_query

local function get_markdown_heading_list(buf, notify_missing_parser)
  buf = buf or vim.api.nvim_get_current_buf()
  local ok, parser = pcall(vim.treesitter.get_parser, buf, "markdown")
  if not ok or not parser then
    if notify_missing_parser ~= false then
      vim.notify("Markdown parser not available", vim.log.levels.ERROR)
    end
    return nil
  end
  local tree = parser:parse()[1]
  if not markdown_heading_query then
    markdown_heading_query = vim.treesitter.query.parse(
      "markdown",
      [[
      (atx_heading (atx_h1_marker)) @h1
      (atx_heading (atx_h2_marker)) @h2
      (atx_heading (atx_h3_marker)) @h3
      (atx_heading (atx_h4_marker)) @h4
      (atx_heading (atx_h5_marker)) @h5
      (atx_heading (atx_h6_marker)) @h6
      (setext_heading (setext_h1_underline)) @h1
      (setext_heading (setext_h2_underline)) @h2
    ]]
    )
  end
  local headings = {}
  for id, node in markdown_heading_query:iter_captures(tree:root(), buf) do
    local start_line = node:start() + 1 -- Convert to 1-based
    local level = tonumber(markdown_heading_query.captures[id]:match("^h(%d)$"))
    table.insert(headings, { line = start_line, level = level })
  end
  table.sort(headings, function(a, b)
    return a.line < b.line
  end)
  return headings
end

local function get_markdown_headings()
  local cursor_line = vim.fn.line(".")
  local headings = get_markdown_heading_list()
  if not headings then
    return nil, nil, nil, nil, nil, nil
  end
  -- Find current heading and track its index
  local current_heading, current_idx, next_heading, next_same_heading
  for idx, h in ipairs(headings) do
    if h.line <= cursor_line then
      current_heading = h
      current_idx = idx
    elseif not next_heading then
      next_heading = h -- First heading after cursor
    end
  end
  -- Find next same-level heading if current exists
  if current_heading then
    -- Look for next same-level after current index
    for i = current_idx + 1, #headings do
      local h = headings[i]
      if h.level == current_heading.level then
        next_same_heading = h
        break
      end
    end
  end
  -- Return all values (nil if not found)
  return current_heading and current_heading.line or nil,
    current_heading and current_heading.level or nil,
    next_heading and next_heading.line or nil,
    next_heading and next_heading.level or nil,
    next_same_heading and next_same_heading.line or nil,
    next_same_heading and next_same_heading.level or nil
end

-- Print details of current markdown heading, next heading and next same level heading
vim.keymap.set("n", "<leader>mT", function()
  local cl, clvl, nl, nlvl, nsl, nslvl = get_markdown_headings()
  local message_parts = {}
  if cl then
    table.insert(message_parts, string.format("Current: H%d (line %d)", clvl, cl))
  else
    table.insert(message_parts, "Not in a section")
  end
  if nl then
    table.insert(message_parts, string.format("Next: H%d (line %d)", nlvl, nl))
  end
  if nsl then
    table.insert(message_parts, string.format("Next H%d: line %d", nslvl, nsl))
  end
  vim.notify(table.concat(message_parts, " | "), vim.log.levels.INFO)
end, { desc = "Show current, next, and same-level Markdown headings" })

-- -- Create next heading similar to the way its done in emacs lamw26wmal
-- -- When inside tmux
-- -- C-CR does not work because Neovim recognizes both CR and C-CR as the same "\r",
-- -- you can see this with:
-- -- :lua print(vim.inspect(vim.fn.getcharstr()))
-- --
-- -- If I run this outside tmux, for C-CR, in Ghostty I get
-- -- "<80><fc>\4\r"
-- -- So to fix this, I'm sending the keys in my tmux.conf file
vim.keymap.set({ "n", "i" }, "<C-CR>", function()
  -- Capture all needed return values
  local _, level, next_line, next_level, next_same_line = get_markdown_headings()
  if not level then
    vim.notify("No heading context found", vim.log.levels.WARN)
    return
  end
  local heading_prefix = string.rep("#", level) .. " "
  local insert_line = next_same_line and next_same_line or vim.fn.line("$") + 1
  -- If there’s a higher-level heading coming next, insert above it
  if next_line and next_level and (next_level < level) then
    insert_line = next_line
  end
  -- Insert heading line and an empty line after it
  vim.api.nvim_buf_set_lines(0, insert_line - 1, insert_line - 1, false, { heading_prefix, "" })
  -- Move cursor to the end of heading marker
  vim.api.nvim_win_set_cursor(0, { insert_line, #heading_prefix })
  -- Enter insert mode and type a space
  vim.api.nvim_feedkeys("i ", "n", false)
end, { desc = "[P]Insert heading emacs style" })

-- -- When inside tmux
-- -- C-CR does not work because Neovim recognizes both CR and C-CR as the same "\r",
-- -- you can see this with:
-- -- :lua print(vim.inspect(vim.fn.getcharstr()))
-- --
-- -- If I run this outside tmux, for C-CR, in Ghostty I get
-- -- "<80><fc>\4\r"
-- -- So to fix this, I'm sending the keys in my tmux.conf file
-- vim.keymap.set({ "n", "i" }, "<C-CR>", function()
--   vim.notify("Ctrl+Enter detected", vim.log.levels.INFO)
-- end, { desc = "Ctrl+Enter CSIu mapping" })

-------------------------------------------------------------------------------
--                           Folding section
-------------------------------------------------------------------------------

local markdown_fold_cache = {}
local markdown_fold_gaps_namespace = vim.api.nvim_create_namespace("linkarzu_markdown_fold_gaps")

-- Fallback for configs that do not set this before keymaps.lua loads.
vim.g.markdown_fold_spacing = vim.g.markdown_fold_spacing or "gapped"

local function get_markdown_fold_spacing(buf)
  local mode = vim.b[buf].markdown_fold_spacing or vim.g.markdown_fold_spacing
  return mode == "gapless" and "gapless" or "gapped"
end

local function set_markdown_fold_spacing(enabled)
  local buf = vim.api.nvim_get_current_buf()
  vim.api.nvim_buf_clear_namespace(buf, markdown_fold_gaps_namespace, 0, -1)
  local active = enabled and vim.bo[buf].filetype == "markdown"
  vim.b[buf].markdown_fold_spacing_active = active
  if not active then
    return
  end
  if get_markdown_fold_spacing(buf) == "gapped" then
    return
  end

  local headings = get_markdown_heading_list(buf, false)
  if not headings then
    return
  end
  local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
  for _, heading in ipairs(headings) do
    local row = heading.line - 2
    while row >= 0 and lines[row + 1]:match("^%s*$") do
      vim.api.nvim_buf_set_extmark(buf, markdown_fold_gaps_namespace, row, 0, {
        end_row = row, -- conceal_lines treats end_row as inclusive
        end_col = 0,
        conceal_lines = "",
      })
      row = row - 1
    end
  end
end

local function is_markdown_fold_gap(buf, row)
  return #vim.api.nvim_buf_get_extmarks(buf, markdown_fold_gaps_namespace, { row, 0 }, { row, 0 }, { limit = 1 }) > 0
end

local function move_skipping_markdown_fold_gaps(key)
  local count = vim.v.count
  if count > 0 then
    vim.cmd("normal! " .. count .. key)
    return
  end

  local buf = vim.api.nvim_get_current_buf()
  local spacing_active = vim.bo[buf].filetype == "markdown" and vim.b[buf].markdown_fold_spacing_active
  local previous_line = vim.fn.line(".")
  vim.cmd("normal! " .. key)
  while spacing_active and vim.fn.line(".") ~= previous_line and is_markdown_fold_gap(buf, vim.fn.line(".") - 1) do
    previous_line = vim.fn.line(".")
    vim.cmd("normal! " .. key)
  end
end

vim.keymap.set("n", "j", function()
  move_skipping_markdown_fold_gaps("j")
end, { desc = "[P]Down (skip Markdown fold gaps)" })

vim.keymap.set("n", "k", function()
  move_skipping_markdown_fold_gaps("k")
end, { desc = "[P]Up (skip Markdown fold gaps)" })

vim.keymap.set("n", "<leader>mfg", function()
  if vim.bo.filetype ~= "markdown" then
    vim.notify("Markdown fold spacing is only available in Markdown buffers", vim.log.levels.WARN)
    return
  end
  local buf = vim.api.nvim_get_current_buf()
  local mode = get_markdown_fold_spacing(buf) == "gapped" and "gapless" or "gapped"
  vim.b[buf].markdown_fold_spacing = mode
  if vim.b[buf].markdown_fold_spacing_active then
    set_markdown_fold_spacing(true)
  end
  vim.notify("Markdown fold spacing: " .. mode, vim.log.levels.INFO)
end, { desc = "[P]Toggle gapped/gapless fold spacing" })

function _G.markdown_foldexpr()
  local buf = vim.api.nvim_get_current_buf()
  local changedtick = vim.api.nvim_buf_get_changedtick(buf)
  local cache = markdown_fold_cache[buf]
  if not cache or cache.changedtick ~= changedtick then
    local heading_levels = {}
    local separator_levels = {}
    local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
    local last_heading
    for _, heading in ipairs(get_markdown_heading_list(buf, false) or {}) do
      heading_levels[heading.line] = heading.level
      if not last_heading or heading.line > last_heading.line then
        last_heading = heading
      end
      local line = heading.line - 1
      while line >= 1 and lines[line]:match("^%s*$") do
        separator_levels[line] = math.max(heading.level - 1, 0)
        line = line - 1
      end
    end
    -- The blank line(s) at the end of the file (markdown_boundary_newlines in
    -- conform.lua leaves one) stay outside the last heading's fold, like the
    -- gap before any other heading, so a folded last section still has a
    -- blank line under it (claude_ideas.lua draws an idea's tag and status
    -- there). Level 0, outside every fold: the last section can end in deeper
    -- headings (an idea's ### reports), and their level would keep the line
    -- inside the H2's fold
    if last_heading then
      local line = #lines
      while line > last_heading.line and lines[line]:match("^%s*$") do
        separator_levels[line] = 0
        line = line - 1
      end
    end
    local expressions = {}
    local current_level = 0
    for line = 1, vim.api.nvim_buf_line_count(buf) do
      local heading_level = heading_levels[line]
      if heading_level then
        current_level = heading_level
        expressions[line] = ">" .. heading_level
      elseif separator_levels[line] ~= nil then
        expressions[line] = separator_levels[line]
      else
        expressions[line] = current_level
      end
    end
    cache = { changedtick = changedtick, expressions = expressions }
    markdown_fold_cache[buf] = cache
  end
  return cache.expressions[vim.v.lnum] or 0
end

function _G.typst_foldexpr()
  local lnum = vim.v.lnum
  local line = vim.fn.getline(lnum)
  local heading = line:match("^(=+)%s")
  if heading then
    local level = #heading
    if level >= 1 and level <= 6 then
      return ">" .. level
    end
  end
  return "="
end

local function set_markdown_folding(args)
  local buf = args and args.buf or vim.api.nvim_get_current_buf()
  if vim.bo[buf].buftype == "nofile" and vim.api.nvim_buf_get_name(buf):match("fffile preview$") then
    for _, win in ipairs(vim.fn.win_findbuf(buf)) do
      vim.wo[win].foldenable = false
    end
    return
  end

  vim.opt_local.foldmethod = "expr"
  vim.opt_local.foldexpr = "v:lua.markdown_foldexpr()"
  -- Keep folded headings rendered as the real heading line so EOL codelens stays visible.
  vim.opt_local.foldtext = ""
  -- Every note opens folded, daily notes included
  vim.opt_local.foldlevel = 1
  pcall(vim.cmd, "normal! zX")
  set_markdown_fold_spacing(true)
end

local function set_typst_folding()
  vim.opt_local.foldmethod = "expr"
  vim.opt_local.foldexpr = "v:lua.typst_foldexpr()"
  vim.opt_local.foldlevel = 99
end

local folding_group = vim.api.nvim_create_augroup("LinkarzuHeadingFolding", { clear = true })

vim.api.nvim_create_autocmd("FileType", {
  group = folding_group,
  pattern = "markdown",
  callback = set_markdown_folding,
})

vim.api.nvim_create_autocmd("FileType", {
  group = folding_group,
  pattern = "typst",
  callback = set_typst_folding,
})

vim.api.nvim_create_autocmd("BufWipeout", {
  group = folding_group,
  callback = function(args)
    markdown_fold_cache[args.buf] = nil
  end,
})

-- Neovim doesn't evaluate foldexpr again for a line typed on in insert mode,
-- so a line that was blank when it was made keeps a blank line's level: o at
-- the end of a note gave the new line level 0 (the trailing blank rule), and
-- it stayed outside the last H2's fold, showing under the folded heading and
-- pushing the Claude idea's tag and status onto the heading (2026-12-07). The
-- same for a line typed in the gap before a heading. Leaving insert mode
-- refreshes the levels, like treesitter folds do, and keeps open and closed
-- folds as they are (zx would reset them)
vim.api.nvim_create_autocmd("InsertLeave", {
  group = folding_group,
  callback = function(args)
    if vim.bo[args.buf].filetype ~= "markdown" and vim.bo[args.buf].filetype ~= "typst" then
      return
    end
    for _, win in ipairs(vim.fn.win_findbuf(args.buf)) do
      if vim.wo[win].foldmethod == "expr" then
        pcall(vim._foldupdate, win, 0, vim.api.nvim_buf_line_count(args.buf))
      end
    end
  end,
})

local function ensure_heading_folding()
  -- The snacks picker preview disables folds (see plugins/snacks.lua). A loaded buffer
  -- that was never shown in the target window inherits that foldenable=false when
  -- opened there, so remember it was previewed and re-enable folds on the next open
  if vim.w.snacks_picker_preview then
    vim.b.heading_folds_disabled_by_preview = true
    return
  end
  if vim.b.heading_folds_disabled_by_preview then
    vim.b.heading_folds_disabled_by_preview = nil
    vim.wo.foldenable = true
  end
  if vim.bo.filetype == "markdown" then
    if vim.wo.foldmethod ~= "expr" or vim.wo.foldexpr ~= "v:lua.markdown_foldexpr()" or vim.wo.foldtext ~= "" then
      set_markdown_folding()
    elseif vim.b.markdown_fold_spacing_active == nil then
      set_markdown_fold_spacing(vim.wo.foldlevel < 99)
    end
  elseif
    vim.bo.filetype == "typst" and (vim.wo.foldmethod ~= "expr" or vim.wo.foldexpr ~= "v:lua.typst_foldexpr()")
  then
    set_typst_folding()
  end
end

vim.api.nvim_create_autocmd("BufWinEnter", {
  group = folding_group,
  callback = ensure_heading_folding,
})

for _, win in ipairs(vim.api.nvim_list_wins()) do
  vim.api.nvim_win_call(win, ensure_heading_folding)
end

local function fold_headings_from_level(level)
  if vim.bo.filetype ~= "markdown" and vim.bo.filetype ~= "typst" then
    vim.notify("Heading folds are only available for Markdown and Typst", vim.log.levels.WARN)
    return
  end
  local saved_view = vim.fn.winsaveview()
  vim.opt_local.foldlevel = level - 1
  vim.cmd("normal! zX")
  set_markdown_fold_spacing(true)
  vim.fn.winrestview(saved_view)
  vim.cmd("normal! zz")
end

-- HACK: Fold markdown headings in Neovim with a keymap
-- https://youtu.be/EYczZLNEnIY
--
-- Keymap for folding markdown headings of level 1 or above
vim.keymap.set("n", "zj", function()
  fold_headings_from_level(1)
end, { desc = "[P]Fold all headings level 1 or above" })

-- HACK: Fold markdown headings in Neovim with a keymap
-- https://youtu.be/EYczZLNEnIY
--
-- Keymap for folding markdown headings of level 2 or above
-- I know, it reads like "madafaka" but "k" for me means "2"
vim.keymap.set("n", "zk", function()
  fold_headings_from_level(2)
end, { desc = "[P]Fold all headings level 2 or above" })

-- HACK: Fold markdown headings in Neovim with a keymap
-- https://youtu.be/EYczZLNEnIY
--
-- Keymap for folding markdown headings of level 3 or above
vim.keymap.set("n", "zl", function()
  fold_headings_from_level(3)
end, { desc = "[P]Fold all headings level 3 or above" })

-- HACK: Fold markdown headings in Neovim with a keymap
-- https://youtu.be/EYczZLNEnIY
--
-- Keymap for folding markdown headings of level 4 or above
vim.keymap.set("n", "z;", function()
  fold_headings_from_level(4)
end, { desc = "[P]Fold all headings level 4 or above" })

-- HACK: Fold markdown headings in Neovim with a keymap
-- https://youtu.be/EYczZLNEnIY
--
-- Use <CR> to fold when in normal mode
-- To see help about folds use `:help fold`
vim.keymap.set("n", "<CR>", function()
  -- Get the current line number
  local line = vim.fn.line(".")
  -- Get the fold level of the current line
  local foldlevel = vim.fn.foldlevel(line)
  if foldlevel == 0 then
    vim.notify("No fold found", vim.log.levels.INFO)
  else
    vim.cmd("normal! za")
    vim.cmd("normal! zz") -- center the cursor line on screen
  end
end, { desc = "[P]Toggle fold" })

-- HACK: Fold markdown headings in Neovim with a keymap
-- https://youtu.be/EYczZLNEnIY
--
-- Keymap for unfolding markdown headings of level 2 or above
-- Changed all the markdown folding and unfolding keymaps from <leader>mfj to
-- zj, zk, zl, z; and zu respectively lamw25wmal
vim.keymap.set("n", "zu", function()
  vim.cmd("normal! zR") -- Unfold all headings
  set_markdown_fold_spacing(false)
  vim.cmd("normal! zz") -- center the cursor line on screen
end, { desc = "[P]Unfold all headings level 2 or above" })

-- HACK: Fold markdown headings in Neovim with a keymap
-- https://youtu.be/EYczZLNEnIY
--
-- gK jumps to the markdown heading above (any level) and then folds it
-- zi by default toggles folding, but I don't need it lamw25wmal
vim.keymap.set("n", "zi", function()
  -- Difference between normal and normal!
  -- - `normal` executes the command and respects any mappings that might be defined.
  -- - `normal!` executes the command in a "raw" mode, ignoring any mappings.
  vim.cmd("normal gK")
  -- This is to fold the line under the cursor
  vim.cmd("normal! za")
  vim.cmd("normal! zz") -- center the cursor line on screen
end, { desc = "[P]Fold the heading cursor currently on" })

-------------------------------------------------------------------------------
--                         End Folding section
-------------------------------------------------------------------------------

-- Detect todos and toggle between ":" and ";", or show a message if not found
-- This is to "mark them as done"
vim.keymap.set("n", "<leader>td", function()
  -- Get the current line
  local current_line = vim.fn.getline(".")
  -- Get the current line number
  local line_number = vim.fn.line(".")
  if string.find(current_line, "TODO:") then
    -- Replace the first occurrence of ":" with ";"
    local new_line = current_line:gsub("TODO:", "TODO;")
    -- Set the modified line
    vim.fn.setline(line_number, new_line)
  elseif string.find(current_line, "TODO;") then
    -- Replace the first occurrence of ";" with ":"
    local new_line = current_line:gsub("TODO;", "TODO:")
    -- Set the modified line
    vim.fn.setline(line_number, new_line)
  else
    vim.cmd("echo 'todo item not detected'")
  end
end, { desc = "[P]TODO toggle item done or not" })

-- New task on top of the "## Daily Note" tasks of today's daily note, opens the
-- note and leaves me typing it. <M-t> is for tasks I add inline
vim.keymap.set("n", "<leader>tn", function()
  require("config.modules.markdown_tasks").new_daily_task()
end, { desc = "[P]New task in today's daily note" })

-- HACK: Create table of contents in neovim with markdown-toc
-- https://youtu.be/BVyrXsZ_ViA
--
-- Generate/update a Markdown TOC
-- To generate the TOC I use the markdown-toc plugin
-- https://github.com/jonschlinkert/markdown-toc
-- And the markdown-toc plugin installed as a LazyExtra
-- Function to update the Markdown TOC with customizable headings
local function update_markdown_toc(heading2, heading3)
  local path = vim.fn.expand("%") -- Expands the current file name to a full path
  local bufnr = 0 -- The current buffer number, 0 references the current active buffer
  -- Save the current view
  -- If I don't do this, my folds are lost when I run this keymap
  vim.cmd("mkview")
  -- Retrieves all lines from the current buffer
  local lines = vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)
  local toc_exists = false -- Flag to check if TOC marker exists
  local frontmatter_end = 0 -- To store the end line number of frontmatter
  -- Check for frontmatter and TOC marker
  for i, line in ipairs(lines) do
    if i == 1 and line:match("^---$") then
      -- Frontmatter start detected, now find the end
      for j = i + 1, #lines do
        if lines[j]:match("^---$") then
          frontmatter_end = j
          break
        end
      end
    end
    -- Checks for the TOC marker
    if line:match("^%s*<!%-%-%s*toc%s*%-%->%s*$") then
      toc_exists = true
      break
    end
  end
  -- Inserts H2 and H3 headings and <!-- toc --> at the appropriate position
  if not toc_exists then
    local insertion_line = 1 -- Default insertion point after first line
    if frontmatter_end > 0 then
      -- Find H1 after frontmatter
      for i = frontmatter_end + 1, #lines do
        if lines[i]:match("^#%s+") then
          insertion_line = i + 1
          break
        end
      end
    else
      -- Find H1 from the beginning
      for i, line in ipairs(lines) do
        if line:match("^#%s+") then
          insertion_line = i + 1
          break
        end
      end
    end
    -- Insert the specified headings and <!-- toc --> without blank lines
    -- Insert the TOC inside a H2 and H3 heading right below the main H1 at the top lamw25wmal
    vim.api.nvim_buf_set_lines(bufnr, insertion_line, insertion_line, false, { heading2, heading3, "<!-- toc -->" })
  end
  -- Silently save the file, in case TOC is being created for the first time
  vim.cmd("silent write")
  -- Silently run markdown-toc to update the TOC without displaying command output
  -- vim.fn.system("markdown-toc -i " .. path)
  -- I want my bulletpoints to be created only as "-" so passing that option as
  -- an argument according to the docs
  -- https://github.com/jonschlinkert/markdown-toc?tab=readme-ov-file#optionsbullets
  vim.fn.system('markdown-toc --bullets "-" -i ' .. path)
  vim.cmd("edit!") -- Reloads the file to reflect the changes made by markdown-toc
  vim.cmd("silent write") -- Silently save the file
  vim.notify("TOC updated and file saved", vim.log.levels.INFO)
  -- -- In case a cleanup is needed, leaving this old code here as a reference
  -- -- I used this code before I implemented the frontmatter check
  -- -- Moves the cursor to the top of the file
  -- vim.api.nvim_win_set_cursor(bufnr, { 1, 0 })
  -- -- Deletes leading blank lines from the top of the file
  -- while true do
  --   -- Retrieves the first line of the buffer
  --   local line = vim.api.nvim_buf_get_lines(bufnr, 0, 1, false)[1]
  --   -- Checks if the line is empty
  --   if line == "" then
  --     -- Deletes the line if it's empty
  --     vim.api.nvim_buf_set_lines(bufnr, 0, 1, false, {})
  --   else
  --     -- Breaks the loop if the line is not empty, indicating content or TOC marker
  --     break
  --   end
  -- end
  -- Restore the saved view (including folds)
  vim.cmd("loadview")
end

-- HACK: Create table of contents in neovim with markdown-toc
-- https://youtu.be/BVyrXsZ_ViA
--
-- Keymap for English TOC
vim.keymap.set("n", "<leader>mtt", function()
  update_markdown_toc("## Contents", "### Table of contents")
end, { desc = "[P]Insert/update Markdown TOC (English)" })

-- HACK: Create table of contents in neovim with markdown-toc
-- https://youtu.be/BVyrXsZ_ViA
--
-- Keymap for Spanish TOC lamw25wmal
vim.keymap.set("n", "<leader>mts", function()
  update_markdown_toc("## Contenido", "### Tabla de contenido")
end, { desc = "[P]Insert/update Markdown TOC (Spanish)" })

-- Save the cursor position globally to access it across different mappings
_G.saved_positions = {}

-- Mapping to jump to the first line of the TOC
vim.keymap.set("n", "<leader>mm", function()
  -- Save the current cursor position
  _G.saved_positions["toc_return"] = vim.api.nvim_win_get_cursor(0)
  -- Perform a silent search for the <!-- toc --> marker and move the cursor two lines below it
  vim.cmd("silent! /<!-- toc -->\\n\\n\\zs.*")
  -- Clear the search highlight without showing the "search hit BOTTOM, continuing at TOP" message
  vim.cmd("nohlsearch")
  -- Retrieve the current cursor position (after moving to the TOC)
  local cursor_pos = vim.api.nvim_win_get_cursor(0)
  local row = cursor_pos[1]
  -- local col = cursor_pos[2]
  -- Move the cursor to column 15 (starts counting at 0)
  -- I like just going down on the TOC and press gd to go to a section
  vim.api.nvim_win_set_cursor(0, { row, 14 })
end, { desc = "[P]Jump to the first line of the TOC" })

-- Mapping to return to the previously saved cursor position
vim.keymap.set("n", "<leader>mn", function()
  local pos = _G.saved_positions["toc_return"]
  if pos then
    vim.api.nvim_win_set_cursor(0, pos)
  end
end, { desc = "[P]Return to position before jumping" })

-- -- Search UP for a markdown header
-- -- If you have comments inside a codeblock, they can start with `# ` but make
-- -- sure that the line either below or above of the comment is not empty
-- -- Headings are considered the ones that have both an empty line above and also below
-- -- My markdown headings are autoformatted, so I always make sure about that
-- vim.keymap.set("n", "gk", function()
--   local foundHeader = false
--   -- Function to check if the given line number is blank
--   local function isBlankLine(lineNum)
--     return vim.fn.getline(lineNum):match("^%s*$") ~= nil
--   end
--   -- Function to search up for a markdown header
--   local function searchBackwardForHeader()
--     vim.cmd("silent! ?^\\s*#\\+\\s.*$")
--     local currentLineNum = vim.fn.line(".")
--     local aboveIsBlank = isBlankLine(currentLineNum - 1)
--     local belowIsBlank = isBlankLine(currentLineNum + 1)
--     -- Check if both above and below lines are blank, indicating a markdown header
--     if aboveIsBlank and belowIsBlank then
--       foundHeader = true
--     end
--     return currentLineNum
--   end
--   -- Initial search
--   local lastLineNum = searchBackwardForHeader()
--   -- Continue searching if the initial search did not find a header
--   while not foundHeader and vim.fn.line(".") > 1 do
--     local currentLineNum = searchBackwardForHeader()
--     -- Break the loop if the search doesn't change line number to prevent infinite loop
--     if currentLineNum == lastLineNum then
--       break
--     else
--       lastLineNum = currentLineNum
--     end
--   end
--   -- Clear search highlighting after operation
--   vim.cmd("nohlsearch")
-- end, { desc = "[P]Go to previous markdown header" })
--
-- -- Search DOWN for a markdown header
-- -- If you have comments inside a codeblock, they can start with `# ` but make
-- -- sure that the line either below or above of the comment is not empty
-- -- Headings are considered the ones that have both an empty line above and also below
-- -- My markdown headings are autoformatted, so I always make sure about that
-- vim.keymap.set("n", "gj", function()
--   local foundHeader = false
--   -- Function to check if the given line number is blank
--   local function isBlankLine(lineNum)
--     return vim.fn.getline(lineNum):match("^%s*$") ~= nil
--   end
--   -- Function to search down for a markdown header
--   local function searchForwardForHeader()
--     vim.cmd("silent! /^\\s*#\\+\\s.*$")
--     local currentLineNum = vim.fn.line(".")
--     local aboveIsBlank = isBlankLine(currentLineNum - 1)
--     local belowIsBlank = isBlankLine(currentLineNum + 1)
--     -- Check if both above and below lines are blank, indicating a markdown header
--     if aboveIsBlank and belowIsBlank then
--       foundHeader = true
--     end
--     return currentLineNum
--   end
--   -- Initial search
--   local lastLineNum = searchForwardForHeader()
--   -- Continue searching if the initial search did not find a header
--   while not foundHeader and vim.fn.line(".") < vim.fn.line("$") do
--     local currentLineNum = searchForwardForHeader()
--     -- Break the loop if the search doesn't change line number to prevent infinite loop
--     if currentLineNum == lastLineNum then
--       break
--     else
--       lastLineNum = currentLineNum
--     end
--   end
--   -- Clear search highlighting after operation
--   vim.cmd("nohlsearch")
-- end, { desc = "[P]Go to next markdown header" })

-- HACK: Jump between markdown headings in lazyvim
-- https://youtu.be/9S7Zli9hzTE
--
-- only_h2 stops at H2 headings only, otherwise at every heading H2 or deeper.
-- When the target sits inside a closed fold, the folds around it open so the
-- heading shows; a fold that starts at the heading itself stays closed
local function jump_to_markdown_heading(direction, only_h2)
  local headings = get_markdown_heading_list()
  if not headings then
    return
  end
  local function wanted(heading)
    if only_h2 then
      return heading.level == 2
    end
    return heading.level >= 2
  end
  local cursor_line = vim.fn.line(".")
  local target
  if direction == "previous" then
    for index = #headings, 1, -1 do
      local heading = headings[index]
      if wanted(heading) and heading.line < cursor_line then
        target = heading.line
        break
      end
    end
  else
    for _, heading in ipairs(headings) do
      if wanted(heading) and heading.line > cursor_line then
        target = heading.line
        break
      end
    end
  end
  if target then
    if not vim.api.nvim_get_mode().mode:match("^[vV\22]") then
      vim.cmd("normal! m'")
    end
    vim.api.nvim_win_set_cursor(0, { target, 0 })
    -- zo opens the outermost closed fold under the cursor, one per call
    local closed = vim.fn.foldclosed(target)
    while closed ~= -1 and closed ~= target do
      vim.cmd("normal! zo")
      local now = vim.fn.foldclosed(target)
      if now == closed then
        break
      end
      closed = now
    end
  end
end

-- Typst headings: H2 is "== ", every heading is "=" or more
local function jump_to_typst_heading(direction, only_h2)
  local pattern = only_h2 and "^==\\s.*$" or "^==\\+\\s.*$"
  vim.cmd("silent! " .. (direction == "previous" and "?" or "/") .. pattern)
  -- Clear the search highlight
  vim.cmd("nohlsearch")
end

local function heading_jump(direction, only_h2)
  return function()
    if vim.bo.filetype == "typst" then
      jump_to_typst_heading(direction, only_h2)
    else
      jump_to_markdown_heading(direction, only_h2)
    end
  end
end

-- Make sure to follow proper markdown convention, and you have a single H1
-- heading at the very top of the file
-- gk and gj only stop at H2 headings, gK and gJ stop at every heading H2 or
-- deeper (gJ replaces the built-in join without spaces)
-- hardtime.nvim causes issues with gk and gj, you have to unrestrict them in
-- the plugin config
vim.keymap.set({ "n", "v" }, "gk", heading_jump("previous", true), { desc = "[P]Go to previous H2 heading" })
vim.keymap.set({ "n", "v" }, "gj", heading_jump("next", true), { desc = "[P]Go to next H2 heading" })
vim.keymap.set({ "n", "v" }, "gK", heading_jump("previous", false), { desc = "[P]Go to previous heading" })
vim.keymap.set({ "n", "v" }, "gJ", heading_jump("next", false), { desc = "[P]Go to next heading" })

-- Function to delete the current file with confirmation
local function delete_current_file()
  local current_file = vim.fn.expand("%:p")
  if current_file and current_file ~= "" then
    -- Check if trash utility is installed
    if vim.fn.executable("trash") == 0 then
      vim.api.nvim_echo({
        { "- Trash utility not installed. Make sure to install it first\n", "ErrorMsg" },
        { "- In macOS run `brew install trash`\n", nil },
      }, false, {})
      return
    end
    -- Prompt for confirmation before deleting the file
    vim.ui.input({
      prompt = "Type 'del' to delete the file '" .. current_file .. "': ",
    }, function(input)
      if input == "del" then
        -- Delete the file using trash app
        local success, _ = pcall(function()
          vim.fn.system({ "trash", vim.fn.fnameescape(current_file) })
        end)
        if success then
          vim.api.nvim_echo({
            { "File deleted from disk:\n", "Normal" },
            { current_file, "Normal" },
          }, false, {})
          -- Close the buffer after deleting the file
          vim.cmd("bd!")
        else
          vim.api.nvim_echo({
            { "Failed to delete file:\n", "ErrorMsg" },
            { current_file, "ErrorMsg" },
          }, false, {})
        end
      else
        vim.api.nvim_echo({
          { "File deletion canceled.", "Normal" },
        }, false, {})
      end
    end)
  else
    vim.api.nvim_echo({
      { "No file to delete", "WarningMsg" },
    }, false, {})
  end
end

-- Keymap to delete the current file
vim.keymap.set("n", "<leader>fD", function()
  delete_current_file()
end, { desc = "[P]Delete current file" })

-- These create the a markdown heading based on the level specified, and also
-- dynamically add the date below in the [[2024-03-01-Friday]] format
local function insert_heading_and_date(level)
  local date = os.date("%Y-%m-%d-%A")
  local heading = string.rep("#", level) .. " " -- Generate heading based on the level
  local dateLine = "[[" .. date .. "]]" -- Formatted date line
  local row, _ = unpack(vim.api.nvim_win_get_cursor(0)) -- Get the current row number
  -- Insert both lines: heading and dateLine
  vim.api.nvim_buf_set_lines(0, row, row, false, { heading, dateLine })
  -- Move the cursor to the end of the heading
  vim.api.nvim_win_set_cursor(0, { row + 1, 0 })
  -- Enter insert mode at the end of the current line
  vim.cmd("startinsert!")
  return dateLine
  -- vim.api.nvim_win_set_cursor(0, { row, #heading })
end

local daily_note = require("config.modules.daily_note")
local personal_daily_note_dir = daily_note.personal_dir
local daily_note_dir_for_gt = daily_note.dir_for_cwd

-- parse date line and generate file path components for the daily note
local function parse_date_line(date_line, daily_note_dir)
  local year, month, day, weekday = date_line:match("%[%[(%d+)%-(%d+)%-(%d+)%-(%w+)%]%]")
  if not (year and month and day and weekday) then
    print("No valid date found in the line")
    return nil
  end
  local month_abbr = os.date("%b", os.time({ year = year, month = month, day = day }))
  local note_dir = string.format("%s/%s/%s-%s", daily_note_dir or personal_daily_note_dir, year, month, month_abbr)
  local note_name = string.format("%s-%s-%s-%s.md", year, month, day, weekday)
  return note_dir, note_name
end

-- get the full path of the daily note
local function get_daily_note_path(date_line, daily_note_dir)
  local note_dir, note_name = parse_date_line(date_line, daily_note_dir)
  if not note_dir or not note_name then
    return nil
  end
  return note_dir .. "/" .. note_name
end

-- Updated create_daily_note function using helper functions
-- Create or find a daily note based on a date line format and open it in Neovim
-- This is used in obsidian markdown files that have the "Link to non-existent
-- document" warning
local function create_daily_note(date_line, daily_note_dir)
  local full_path = get_daily_note_path(date_line, daily_note_dir)
  if not full_path then
    return
  end
  local note_dir = full_path:match("(.*/)") -- Extract directory path from full path
  -- Ensure the directory exists
  vim.fn.mkdir(note_dir, "p")
  -- Check if the file exists and create it if it doesn't
  if vim.fn.filereadable(full_path) == 0 then
    local file = io.open(full_path, "w")
    if file then
      local note_name = vim.fn.fnamemodify(full_path, ":t:r")
      file:write(string.format("# %s\n\n## Daily Note\n\n", note_name))
      file:close()
      vim.cmd("edit " .. vim.fn.fnameescape(full_path))
      vim.cmd("bd!")
      vim.api.nvim_echo({
        { "CREATED DAILY NOTE\n", "WarningMsg" },
        { full_path, "WarningMsg" },
      }, false, {})
    else
      print("Failed to create file: " .. full_path)
    end
    -- else
    --   print("Daily note already exists: " .. full_path)
  end
end

-- Function to switch to the daily note or create it if it does not exist
local function switch_to_daily_note(date_line, daily_note_dir)
  local full_path = get_daily_note_path(date_line, daily_note_dir)
  if not full_path then
    return
  end
  create_daily_note(date_line, daily_note_dir)
  vim.cmd("edit " .. vim.fn.fnameescape(full_path))
end

-- HACK: Open your daily note in Neovim with a single keymap
-- https://youtu.be/W3hgsMoUcqo
--
-- Keymap to switch to the daily note or create it if it does not exist
-- changing it to gt, which is for "go today"
vim.keymap.set("n", "gt", function()
  local current_line = vim.api.nvim_get_current_line()
  local date_line = current_line:match("%[%[%d+%-%d+%-%d+%-%w+%]%]") or ("[[" .. os.date("%Y-%m-%d-%A") .. "]]")
  switch_to_daily_note(date_line, daily_note_dir_for_gt())
end, { desc = "[P]Go to or create daily note" })

-- These create the the markdown heading
-- H1
vim.keymap.set("n", "<leader>jj", function()
  local date_line = insert_heading_and_date(1)
  -- If you just want to add the heading, comment the line below
  create_daily_note(date_line)
end, { desc = "[P]H1 heading and date" })

-- H2
vim.keymap.set("n", "<leader>kk", function()
  local date_line = insert_heading_and_date(2)
  -- If you just want to add the heading, comment the line below
  create_daily_note(date_line)
end, { desc = "[P]H2 heading and date" })

-- H3
vim.keymap.set("n", "<leader>ll", function()
  local date_line = insert_heading_and_date(3)
  -- If you just want to add the heading, comment the line below
  create_daily_note(date_line)
end, { desc = "[P]H3 heading and date" })

-- H4
vim.keymap.set("n", "<leader>;;", function()
  local date_line = insert_heading_and_date(4)
  -- If you just want to add the heading, comment the line below
  create_daily_note(date_line)
end, { desc = "[P]H4 heading and date" })

-- H5
vim.keymap.set("n", "<leader>uu", function()
  local date_line = insert_heading_and_date(5)
  -- If you just want to add the heading, comment the line below
  create_daily_note(date_line)
end, { desc = "[P]H5 heading and date" })

-- H6
vim.keymap.set("n", "<leader>ii", function()
  local date_line = insert_heading_and_date(6)
  -- If you just want to add the heading, comment the line below
  create_daily_note(date_line)
end, { desc = "[P]H6 heading and date" })

-- Create or find a daily note
vim.keymap.set("n", "<leader>fC", function()
  -- Use the current line for date extraction
  local current_line = vim.api.nvim_get_current_line()
  create_daily_note(current_line)
end, { desc = "[P]Create daily note" })

-- Extract the Y-M-D parts from the current filename
local function current_file_date()
  local fname = vim.fn.expand("%:t")
  local y, m, d = fname:match("^(%d+)%-(%d+)%-(%d+)%-%w+%.md$")
  return y, m, d
end

local function current_daily_note_dir()
  local full_path = vim.fn.expand("%:p")
  return full_path:match("^(.*)/%d%d%d%d/%d%d%-%a+/%d%d%d%d%-%d%d%-%d%d%-%w+%.md$")
end

-- Create N consecutive daily notes, starting tomorrow
local function create_next_n_days(n)
  local y, m, d = current_file_date()
  if not (y and m and d) then
    vim.api.nvim_echo({ { "Current file is not a valid daily note filename", "ErrorMsg" } }, false, {})
    return
  end
  local daily_note_dir = current_daily_note_dir()
  if not daily_note_dir then
    vim.api.nvim_echo({ { "Current file is not in a valid daily note directory", "ErrorMsg" } }, false, {})
    return
  end

  for i = 1, n do
    local t = os.date("*t", os.time({ year = y, month = m, day = tonumber(d) + i }))
    local link = string.format(
      "[[%04d-%02d-%02d-%s]]",
      t.year,
      t.month,
      t.day,
      os.date("%A", os.time({ year = t.year, month = t.month, day = t.day }))
    )
    create_daily_note(link, daily_note_dir)
  end
end

-- Create a daily note for the next day based on the current filename lamw26wmal
vim.keymap.set("n", "<leader>mA", function()
  create_next_n_days(1)
end, { desc = "[P]Create next day's daily note from current file" })

-- Create the next 7 daily notes (one week) lamw26wmal
vim.keymap.set("n", "<leader>mW", function()
  create_next_n_days(7)
end, { desc = "[P]Create next week's daily notes from current file" })

-- Create the next N daily notes (prompt) lamw26wmal
vim.keymap.set("n", "<leader>mD", function()
  -- Ask for number of days starting from tomorrow
  vim.ui.input({ prompt = "How many days to create (starting tomorrow): ", default = "7" }, function(answer)
    -- Validate empty input
    if not answer or answer == "" then
      vim.api.nvim_echo({ { "Creation cancelled", "WarningMsg" } }, false, {})
      return
    end
    -- Convert to number
    local n = tonumber(answer)
    -- Validate number
    if not n then
      vim.api.nvim_echo({ { "Please enter a valid number", "ErrorMsg" } }, false, {})
      return
    end
    -- Ensure integer > 0
    n = math.floor(n)
    if n <= 0 then
      vim.api.nvim_echo({ { "Enter a number greater than zero", "ErrorMsg" } }, false, {})
      return
    end
    create_next_n_days(n)
  end)
end, { desc = "[P]Create N next daily notes from current file" })

local function change_markdown_heading_levels(start_line, end_line, direction)
  local cursor_pos = vim.api.nvim_win_get_cursor(0)
  local buf = vim.api.nvim_get_current_buf()

  if start_line > end_line then
    start_line, end_line = end_line, start_line
  end

  local ok, parser = pcall(vim.treesitter.get_parser, buf, "markdown")
  if not ok or not parser then
    vim.notify("Markdown parser not available", vim.log.levels.ERROR)
    return
  end

  local query = vim.treesitter.query.parse(
    "markdown",
    [[
      (atx_h1_marker) @h1
      (atx_h2_marker) @h2
      (atx_h3_marker) @h3
      (atx_h4_marker) @h4
      (atx_h5_marker) @h5
      (atx_h6_marker) @h6
    ]]
  )
  local tree = parser:parse()[1]
  local markers = {}
  for id, node in query:iter_captures(tree:root(), buf, start_line - 1, end_line) do
    local level = tonumber(query.captures[id]:match("^h(%d)$"))
    local row, node_start_col = node:range()
    local marker_text = vim.treesitter.get_node_text(node, buf)
    local hash_start, hash_end = marker_text:find("#+")
    table.insert(markers, {
      level = level,
      row = row,
      start_col = node_start_col + hash_start - 1,
      end_col = node_start_col + hash_end,
    })
  end
  table.sort(markers, function(a, b)
    return a.row > b.row or (a.row == b.row and a.start_col > b.start_col)
  end)

  for _, marker in ipairs(markers) do
    local new_level = direction == "increase" and math.min(marker.level + 1, 6) or math.max(marker.level - 1, 1)
    if new_level ~= marker.level then
      vim.api.nvim_buf_set_text(
        buf,
        marker.row,
        marker.start_col,
        marker.row,
        marker.end_col,
        { string.rep("#", new_level) }
      )
    end
  end

  vim.api.nvim_win_set_cursor(0, cursor_pos)
  vim.cmd("nohlsearch")
  vim.cmd("normal! zx")
end

-- - I have several `.md` documents that do not follow markdown guidelines
-- - There are some old ones that have more than one H1 heading in them, so when I
--   open one of those old documents, I want to add one more `#` to each heading
--
-- This doesn't ask for confirmation and just increases all the headings.
vim.keymap.set("n", "<leader>mhI", function()
  change_markdown_heading_levels(1, vim.api.nvim_buf_line_count(0), "increase")
end, { desc = "[P]Increase headings without confirmation" })

vim.keymap.set("n", "<leader>mhD", function()
  change_markdown_heading_levels(1, vim.api.nvim_buf_line_count(0), "decrease")
end, { desc = "[P]Decrease headings without confirmation" })

-- Increase markdown headings for text selected in visual mode.
vim.keymap.set("v", "<leader>mhI", function()
  change_markdown_heading_levels(vim.fn.line("v"), vim.fn.line("."), "increase")
end, { desc = "Increase headings in visual selection" })

-- Decrease markdown headings for text selected in visual mode.
vim.keymap.set("v", "<leader>mhD", function()
  change_markdown_heading_levels(vim.fn.line("v"), vim.fn.line("."), "decrease")
end, { desc = "Decrease headings in visual selection" })

-- -- This goes 1 heading at a time and asks for **confirmation**
-- -- - keep pressing `n` to NOT increase, but you can see it detects headings
-- --  - `y` (yes): Replace this instance and continue to the next match.
-- --  - `n` (no): Do not replace this instance and continue to the next match.
-- --  - `a` (all): Replace all remaining instances without further prompting.
-- --  - `q` (quit): Quit without making any further replacements.
-- --  - `l` (last): Replace this instance and then quit
-- --  - `^E` (`Ctrl+E`): Scroll the text window down one line
-- --  - `^Y` (`Ctrl+Y`): Scroll the text window up one line
-- vim.keymap.set("n", "<leader>mhi", function()
--   -- Save the current cursor position
--   local cursor_pos = vim.api.nvim_win_get_cursor(0)
--   -- I'm using [[ ]] to escape the special characters in a command
--   vim.cmd([[:g/\(^$\n\s*#\+\s.*\n^$\)/ .+1 s/^#\+\s/#&/c]])
--   -- Restore the cursor position
--   vim.api.nvim_win_set_cursor(0, cursor_pos)
--   -- Clear search highlight
--   vim.cmd("nohlsearch")
-- end, { desc = "[P]Increase headings with confirmation" })

-- -- These are similar, but instead of adding an # they remove it
-- vim.keymap.set("n", "<leader>mhd", function()
--   -- Save the current cursor position
--   local cursor_pos = vim.api.nvim_win_get_cursor(0)
--   -- I'm using [[ ]] to escape the special characters in a command
--   vim.cmd([[:g/^\s*#\{2,}\s/ s/^#\(#\+\s.*\)/\1/c]])
--   -- Restore the cursor position
--   vim.api.nvim_win_set_cursor(0, cursor_pos)
--   -- Clear search highlight
--   vim.cmd("nohlsearch")
-- end, { desc = "[P]Decrease headings with confirmation" })

-- -- NOTE: Ignore this, it works out of the box, see
-- -- https://www.reddit.com/r/neovim/comments/1jozord/comment/mkvmp7s/?utm_source=share&utm_medium=web3x&utm_name=web3xcss&utm_term=1&utm_content=share_button
-- -- To open markdown links, the cursor usually has to be in this position for gx
-- -- to work [link text](https://test<cursor>site.com)
-- -- I want to open links if I run gx in the `link text` section too lamw26wmal
-- --
-- -- Switched this keymap to an autocmd as links in non markdown files were not
-- -- being called correctly
-- vim.api.nvim_create_autocmd("FileType", {
--   pattern = "markdown",
--   callback = function()
--     vim.keymap.set("n", "gx", function()
--       local line = vim.fn.getline(".")
--       local cursor_col = vim.fn.col(".")
--       local pos = 1
--       while pos <= #line do
--         local open_bracket = line:find("%[", pos)
--         if not open_bracket then
--           break
--         end
--         local close_bracket = line:find("%]", open_bracket + 1)
--         if not close_bracket then
--           break
--         end
--         local open_paren = line:find("%(", close_bracket + 1)
--         if not open_paren then
--           break
--         end
--         local close_paren = line:find("%)", open_paren + 1)
--         if not close_paren then
--           break
--         end
--         if
--           (cursor_col >= open_bracket and cursor_col <= close_bracket)
--           or (cursor_col >= open_paren and cursor_col <= close_paren)
--         then
--           local url = line:sub(open_paren + 1, close_paren - 1)
--           vim.ui.open(url)
--           return
--         end
--         pos = close_paren + 1
--       end
--       -- fallback to default gx behavior
--       vim.cmd("normal! gx")
--     end, { buffer = true, desc = "[P]Better URL opener for markdown" })
--   end,
-- })

-- Schedule livestreams from a block in my notes (<leader>my keymaps and
-- ;livestream snippets). The code and guest data live in my private OBS Meeting
-- Manager repo, so nothing happens if that repo is not on this machine
local obs_livestream =
  vim.fn.expand("~/github/dotfiles-private/scripts/macos/mac/obs-meeting-manager/neovim/obs-livestream.lua")
if vim.uv.fs_stat(obs_livestream) then
  dofile(obs_livestream).setup()
end

-- ############################################################################
--                       End of markdown section
-- ############################################################################

-- Convert current markdown buffer to a .docx using pandoc
-- Assumes pandoc is installed and available in PATH (brew install pandoc)
vim.keymap.set("n", "<leader>mcw", function()
  -- Save first so pandoc exports the latest content
  vim.cmd("write")
  local md = vim.fn.expand("%:p")
  if md == "" then
    print("No file name")
    return
  end
  local docx = vim.fn.expand("%:p:r") .. ".docx"
  local cmd = { "pandoc", md, "-o", docx }
  vim.fn.jobstart(cmd, {
    on_exit = function(_, code)
      if code == 0 then
        print("Wrote " .. docx)
      else
        print("pandoc failed (exit " .. code .. ")")
      end
    end,
  })
end, { desc = "[P]Markdown convert to word" })

-- Marks keep coming back even after deleting them, this deletes them all
-- This deletes all marks in the current buffer, including lowercase, uppercase, and numbered marks
-- Fix should be applied on April 2024
-- https://github.com/chentoast/marks.nvim/issues/13
vim.keymap.set("n", "<leader>mZ", function()
  -- Delete all marks in the current buffer
  vim.cmd("delmarks!")
  print("All marks deleted.")
end, { desc = "[P]Delete all marks" })

-- Function to open current file in Finder or ForkLift
local function open_in_file_manager()
  local file_path = vim.fn.expand("%:p")
  if file_path ~= "" then
    -- -- Open in Finder or in ForkLift
    local command = "open -R " .. vim.fn.shellescape(file_path)
    -- local command = "open -a ForkLift " .. vim.fn.shellescape(file_path)
    vim.fn.system(command)
    print("Opened file in Finder: " .. file_path)
  else
    print("No file is currently open")
  end
end

vim.keymap.set({ "n", "v", "i" }, "<M-f>", open_in_file_manager, { desc = "[P]Open current file in Finder" })
vim.keymap.set("n", "<leader>fO", open_in_file_manager, { desc = "[P]Open current file in Finder" })

-- HACK: Is Neovide just for Visual Effects? | Open LazyGit files, Disable Plugins, TMUX and more
-- https://youtu.be/rNYtfA4zlO4
--
-- Open current file in Neovide
vim.keymap.set("n", "<leader>fN", function()
  local file_path = vim.fn.expand("%:p")
  if file_path ~= "" then
    -- local command = "open -a Neovide " .. vim.fn.shellescape(file_path)
    -- -- Open neovide in the correct directory, have to cd first for it to work
    -- -- lamw26wmal
    local command = 'bash -c "(cd '
      .. vim.fn.shellescape(vim.fn.getcwd())
      .. " && NVIM_APPNAME=neobean Neovide "
      .. vim.fn.shellescape(vim.fn.expand("%:p"))
      .. ')"'
    -- -- I'm not using the --no-tabs arg, because if I do, my alternate neovim
    -- -- buffer doesn't work
    -- local command = "open -a Neovide --args --no-tabs " .. vim.fn.shellescape(file_path)
    vim.fn.system(command)
    print("Opened file in Neovide: " .. file_path)
  else
    print("No file is currently open")
  end
end, { desc = "[N]Open current file in Neovide" })

-- Open current file's PWD in VSCode
vim.keymap.set("n", "<leader>fV", function()
  local dir_path = vim.fn.getcwd()
  if dir_path ~= "" then
    local command = "code " .. vim.fn.shellescape(dir_path)
    vim.fn.system(command)
    print("Opened PWD in VSCode: " .. dir_path)
  else
    print("No file is currently open")
  end
end, { desc = "[C]Open current file's PWD in VSCode" })

-- Function to get the GitHub URL of the current file
local function get_github_url_of_current_file()
  local file_path = vim.fn.expand("%:p")
  if file_path == "" then
    vim.notify("No file is currently open", vim.log.levels.WARN)
    return nil
  end

  local git_root = vim.fn.systemlist("git rev-parse --show-toplevel")[1]
  if not git_root or git_root == "" then
    vim.notify("Could not determine the root directory for the GitHub repository", vim.log.levels.WARN)
    return nil
  end

  local origin_url = vim.fn.systemlist("git config --get remote.origin.url")[1]
  if not origin_url or origin_url == "" then
    vim.notify("Could not determine the origin URL for the GitHub repository", vim.log.levels.WARN)
    return nil
  end

  local branch_name = vim.fn.systemlist("git rev-parse --abbrev-ref HEAD")[1]
  if not branch_name or branch_name == "" then
    vim.notify("Could not determine the current branch name", vim.log.levels.WARN)
    return nil
  end

  local repo_url = origin_url:gsub("git@github.com[^:]*:", "https://github.com/"):gsub("%.git$", "")
  local relative_path = file_path:sub(#git_root + 2)
  return repo_url .. "/blob/" .. branch_name .. "/" .. relative_path
end

-- Open current file's GitHub repo link lamw25wmal
vim.keymap.set("n", "<leader>fG", function()
  local github_url = get_github_url_of_current_file()
  if github_url then
    local command = "open " .. vim.fn.shellescape(github_url)
    vim.fn.system(command)
    print("Opened GitHub link: " .. github_url)
  end
end, { desc = "[P]Open current file's GitHub repo link" })

-- Keymap to copy current file's GitHub URL to clipboard
vim.keymap.set({ "n", "v", "i" }, "<M-C>", function()
  local github_url = get_github_url_of_current_file()
  if github_url then
    vim.fn.setreg("+", github_url)
    vim.notify(github_url, vim.log.levels.INFO)
    vim.notify("GitHub URL copied to clipboard", vim.log.levels.INFO)
  end
end, { desc = "[P]Copy GitHub URL of file to clipboard" })

-- Function to copy file path to clipboard
local function copy_filepath_to_clipboard()
  local filePath = vim.fn.expand("%:p:~") -- Gets the full file path, shortened to ~ under the home directory
  vim.fn.setreg("+", filePath) -- Copy the file path to the clipboard register
  vim.notify(filePath, vim.log.levels.INFO)
end
-- Keymaps for copying file path to clipboard
-- vim.keymap.set("n", "<leader>fp", copy_filepath_to_clipboard, { desc = "[P]Copy file path to clipboard" })
-- I couldn't use <M-p> because its used for previous reference
vim.keymap.set({ "n", "v", "i" }, "<M-c>", copy_filepath_to_clipboard, { desc = "[P]Copy file path to clipboard" })

-- Keymap to create a GitHub repository
-- It uses the github CLI, which in macOS is installed with:
-- brew install gh
vim.keymap.set("n", "<leader>gC", function()
  -- Check if GitHub CLI is installed
  local gh_installed = vim.fn.system("command -v gh")
  if gh_installed == "" then
    print("GitHub CLI is not installed. Please install it using 'brew install gh'.")
    return
  end
  -- Get the current working directory and extract the repository name
  local cwd = vim.fn.getcwd()
  local repo_name = vim.fn.fnamemodify(cwd, ":t")
  if repo_name == "" then
    print("Failed to extract repository name from the current directory.")
    return
  end
  -- Display the message and ask for confirmation
  vim.ui.select({ "yes", "no" }, {
    prompt = 'The name of the repo will be: "' .. repo_name .. '". Continue?',
    default = "no",
  }, function(choice)
    if choice ~= "yes" then
      print("Operation canceled.")
      return
    end
    -- Check if the repository already exists on GitHub
    local check_repo_command =
      string.format("gh repo view %s/%s", vim.fn.system("gh api user --jq '.login'"):gsub("%s+", ""), repo_name)
    local check_repo_result = vim.fn.systemlist(check_repo_command)
    if not string.find(table.concat(check_repo_result), "Could not resolve to a Repository") then
      print("Repository '" .. repo_name .. "' already exists on GitHub.")
      return
    end
    -- Prompt for repository type
    vim.ui.select({ "private", "public" }, {
      prompt = "Select the repository type:",
      default = "private",
    }, function(repo_type)
      if not repo_type then
        print("Operation canceled.")
        return
      end
      -- Set the repository type flag
      local repo_type_flag = repo_type == "private" and "--private" or "--public"
      -- Initialize the git repository and create the GitHub repository
      local init_command = string.format("cd %s && git init", vim.fn.shellescape(cwd))
      vim.fn.system(init_command)
      local create_command =
        string.format("cd %s && gh repo create %s %s --source=.", vim.fn.shellescape(cwd), repo_name, repo_type_flag)
      local create_result = vim.fn.system(create_command)
      -- Print the result of the repository creation command
      if string.find(create_result, "https://github.com") then
        print("Repository '" .. repo_name .. "' created successfully.")
      else
        print("Failed to create the repository: " .. create_result)
      end
    end)
  end)
end, { desc = "[P]Create GitHub repository" })

-- Reload zsh configuration by sourcing ~/.zshrc in a separate shell
vim.keymap.set("n", "<leader>fz", function()
  -- Define the command to source zshrc
  local command = "source ~/.zshrc"
  -- Execute the command in a new Zsh shell
  local full_command = "zsh -c '" .. command .. "'"
  -- Run the command and capture the output
  local output = vim.fn.system(full_command)
  -- Check the exit status of the command
  local exit_code = vim.v.shell_error
  if exit_code == 0 then
    vim.api.nvim_echo({ { "Successfully sourced ~/.zshrc", "NormalMsg" } }, false, {})
  else
    vim.api.nvim_echo({
      { "Failed to source ~/.zshrc:", "ErrorMsg" },
      { output, "ErrorMsg" },
    }, false, {})
  end
end, { desc = "[P]source ~/.zshrc" })

-- Execute my 400-autoPushGithub.sh script
vim.keymap.set("n", "<leader>gP", function()
  local script_path = "~/github/dotfiles-latest/scripts/macos/mac/400-autoPushGithub.sh --nowait"
  -- Expand the home directory in the path
  script_path = vim.fn.expand(script_path)
  -- Execute the script and capture the output
  local output = vim.fn.system(script_path)
  -- Check the exit status
  local exit_code = vim.v.shell_error
  if exit_code == 0 then
    vim.api.nvim_echo({ { "Git push successful", "NormalMsg" } }, false, {})
  else
    vim.api.nvim_echo({
      { "Git push failed:", "ErrorMsg" },
      { output, "ErrorMsg" },
    }, false, {})
  end
end, { desc = "[P] execute 400-autoPushGithub.sh" })

-- -- From Primeagen's tmux-sessionizer
-- -- ctrl+f in normal mode will silently run a command to create a new tmux window and execute the tmux-sessionizer.
-- -- Allowing quick creation and navigation of tmux sessions directly from the editor.
-- vim.keymap.set(
--   "n",
--   "<C-f>",
--   "<cmd>silent !tmux neww ~/github/dotfiles-latest/tmux/tools/prime/tmux-sessionizer.sh<CR>"
-- )

return M
