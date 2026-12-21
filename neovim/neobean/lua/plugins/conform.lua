-- Filename: ~/github/dotfiles-latest/neovim/neobean/lua/plugins/conform.lua
-- ~/github/dotfiles-latest/neovim/neobean/lua/plugins/conform.lua
--
-- https://github.com/stevearc/conform.nvim

-- Relationship with auto-save.nvim:
-- LazyVim normally formats through conform.nvim on BufWritePre. auto-save.nvim
-- saves from events like BufLeave and explicitly calls LazyVim.format() before
-- writing, because nested BufWritePre formatting is skipped in that path. Keep
-- save-on-leave behavior in auto-save.lua; keep formatter definitions and
-- formatter-specific safety guards here.
-- In other words: conform.nvim does not decide when to save. auto-save.nvim
-- decides when a save should happen, then calls LazyVim formatting, which calls
-- conform.nvim with the formatter rules configured in this file.

local conform_group = vim.api.nvim_create_augroup("linkarzu_conform", { clear = true })

-- Keep mini.files out of LazyVim/conform formatting. Auto-save skips these
-- buffers too, but this protects any other formatting path because tinymist can
-- panic when it receives a minifiles:// URI.
vim.api.nvim_create_autocmd("FileType", {
  pattern = "minifiles",
  group = conform_group,
  callback = function(args)
    vim.b[args.buf].autoformat = false
  end,
})

-- This custom BufLeave/FocusLost formatter is disabled because auto-save.nvim
-- now writes on those events, and that write triggers LazyVim's BufWritePre
-- formatting through conform.nvim. Keeping this delayed formatter caused a
-- second format after auto-save had already written the file, leaving the
-- buffer modified after switching with `:e #` / alternate-buffer keymaps.
--
-- -- Auto-format when focus is lost or I leave the buffer
-- -- Useful if on skitty-notes or a regular buffer and switch somewhere else the
-- -- formatting doesn't stay all messed up
-- -- I found this autocmd example in the readme
-- -- https://github.com/stevearc/conform.nvim/blob/master/README.md#setup
-- -- "FocusLost" used when switching from skitty-notes
-- -- "BufLeave" is used when switching between 2 buffers
--
-- vim.api.nvim_create_autocmd({ "FocusLost", "BufLeave" }, {
--   pattern = "*",
--   callback = function(args)
--     local buf = args.buf or vim.api.nvim_get_current_buf()
--     -- Don't format mini.files buffers
--     -- tinymist panics when it receives a minifiles:// URI during formatting
--     if vim.bo[buf].filetype == "minifiles" then
--       return
--     end
--     if vim.api.nvim_buf_get_name(buf):match("^minifiles://") then
--       return
--     end
--     -- Only format if the current mode is normal mode
--     -- Only format if autoformat is enabled for the current buffer (if
--     -- autoformat disabled globally the buffers inherits it, see :LazyFormatInfo)
--     if LazyVim.format.enabled(buf) and vim.fn.mode() == "n" then
--       -- Add a small delay to the formatting so it doesn’t interfere with
--       -- CopilotChat’s or grug-far buffer initialization, this helps me to not
--       -- get errors when using the "BufLeave" event above, if not using
--       -- "BufLeave" the delay is not needed
--       vim.defer_fn(function()
--         if vim.api.nvim_buf_is_valid(buf) then
--           require("conform").format({ bufnr = buf })
--         end
--       end, 100)
--     end
--   end,
-- })

-- Guard against a killed formatter cutting the file (2026-12-21: a daily note of
-- 86 KiB was cut to its first 64 KiB, lines 1201 to the end were lost).
-- A save that starts while another save's format is still waiting (vim.wait
-- runs events, so WinLeave/FocusLost can fire) makes conform kill the previous
-- prettier (runner.lua, `exclusive`). libuv reports a process killed by a
-- signal as code 0, conform only checks the code, so it applied whatever was in
-- the pipe (65536 bytes) as the formatted buffer.
-- 1. A formatter conform starts that dies from a signal counts as a failure.
local system = vim.system
---@diagnostic disable-next-line: duplicate-set-field
vim.system = function(cmd, opts, on_exit)
  if type(on_exit) == "function" then
    local from_conform = false
    for level = 2, 4 do
      local info = debug.getinfo(level, "S")
      if info and info.source and info.source:find("conform/runner.lua", 1, true) then
        from_conform = true
        break
      end
    end
    if from_conform then
      local callback = on_exit
      on_exit = function(result)
        if result.signal and result.signal ~= 0 and result.code == 0 then
          result.code = 128 + result.signal
        end
        return callback(result)
      end
    end
  end
  return system(cmd, opts, on_exit)
end

-- 2. A whole-buffer format that would drop more than 30% of a file bigger than
-- 16 KiB is refused, the buffer stays as it was.
local function guard_apply_format()
  local ok, runner = pcall(require, "conform.runner")
  if not ok or runner.linkarzu_guarded then
    return
  end
  runner.linkarzu_guarded = true
  local apply_format = runner.apply_format
  runner.apply_format = function(bufnr, original_lines, new_lines, range, ...)
    if range == nil and original_lines and new_lines then
      local before = #table.concat(original_lines, "\n")
      local after = #table.concat(new_lines, "\n")
      if before > 16 * 1024 and after < before * 0.7 then
        vim.notify(
          string.format(
            "Format refused for %s: output %d bytes vs %d, it looks cut off",
            vim.fn.fnamemodify(vim.api.nvim_buf_get_name(bufnr), ":t"),
            after,
            before
          ),
          vim.log.levels.WARN
        )
        return false
      end
    end
    return apply_format(bufnr, original_lines, new_lines, range, ...)
  end
end

if package.loaded["conform"] then
  guard_apply_format()
else
  vim.api.nvim_create_autocmd("User", {
    pattern = "LazyLoad",
    group = conform_group,
    callback = function(ev)
      if ev.data == "conform.nvim" then
        guard_apply_format()
        return true
      end
    end,
  })
end

return {
  "stevearc/conform.nvim",
  optional = true,
  opts = {
    formatters = {
      ["prettypst"] = {
        prepend_args = { "--use-configuration" },
      },
      ["typstyle"] = {
        prepend_args = { "--wrap-text" },
      },
      ["codeblock_blankline"] = {
        command = "perl",
        args = {
          "-0777",
          "-pe",
          -- Add 1 blank line right after the opening fence, and 1 blank line
          -- right before the closing fence
          [[s/^(\s*```[^\n]*)\n(?!\n)/$1\n\n/gm; s/(?<!\n)\n(?=^\s*```\s*$)/\n\n/gm;]],
        },
        stdin = true,
      },
      ["codeblock_remove_opening_blank"] = {
        command = "perl",
        args = {
          "-0777",
          "-pe",
          [[
my @lines = split(/\n/, $_, -1);
my $in = 0;
my $drop_next_blank = 0;
my @out;

for my $line (@lines) {
  if (!$in) {
    if ($line =~ /^\s*```/) {
      $in = 1;
      $drop_next_blank = 1;
      push @out, $line;
      next;
    }
    push @out, $line;
    next;
  }

  if ($line =~ /^\s*```\s*$/) {
    # Remove ONE blank line right above the closing fence (only if it exists)
    if (@out && $out[-1] =~ /^\s*$/) {
      pop @out;
    }
    $in = 0;
    $drop_next_blank = 0;
    push @out, $line;
    next;
  }

  # Remove ONE blank line right after the opening fence (only if it exists)
  if ($drop_next_blank && $line =~ /^\s*$/) {
    $drop_next_blank = 0;
    next;
  }

  $drop_next_blank = 0;
  push @out, $line;
}

$_ = join("\n", @out);
]],
        },
        stdin = true,
      },
      ["markdown-toc"] = {
        condition = function(_, ctx)
          for _, line in ipairs(vim.api.nvim_buf_get_lines(ctx.buf, 0, -1, false)) do
            if line:find("<!%-%- toc %-%->") then
              return true
            end
          end
        end,
      },
      ["markdownlint-cli2"] = {
        condition = function(_, ctx)
          local diag = vim.tbl_filter(function(d)
            return d.source == "markdownlint"
          end, vim.diagnostic.get(ctx.buf))
          return #diag > 0
        end,
      },
      -- Leave a blank line at the very top and also bottom of markdown files
      ["markdown_boundary_newlines"] = {
        command = "perl",
        args = {
          "-0777",
          "-pe",
          [[
s/\A\n+//;
if ($_ !~ /\A---[ \t]*\n/) {
  $_ = "\n" . $_;
}
s/\n*\z/\n\n/;
]],
        },
        stdin = true,
      },
    },
    formatters_by_ft = {
      -- -- I was having issues formatting .templ files, all the lines were aligned
      -- -- to the left.
      -- -- When I ran :ConformInfo I noticed that 2 formatters showed up:
      -- -- "LSP: html, templ"
      -- -- But none showed as `ready` This fixed that issue and now templ files
      -- -- are formatted correctly and :ConformInfo shows:
      -- -- "LSP: html, templ"
      -- -- "templ ready (templ) /Users/linkarzu/.local/share/neobean/mason/bin/templ"
      -- templ = { "templ" },

      -- Not sure why I couldn't make ruff work, so I'll use ruff_format instead
      -- it didn't work even if I added the pyproject.toml in the project or
      -- root of my dots, I was getting the error [LSP][ruff] timeout
      ["python"] = { "ruff_format" },
      -- php = { nil },

      -- sqeeze_blanks is a conform formatter that removes extra blank lines. So
      -- below, first the typstyle formatter is ran, then the sqeeze_blanks one
      --
      -- codeblock_blankline adds a single blank line right after the opening
      -- triple backticks in code blocks (example: ```bash), so the content starts
      -- separated from the fence for better readability
      -- typst = { "typstyle", "squeeze_blanks", "codeblock_blankline", lsp_format = "never" },
      ["typst"] = { "typstyle", "squeeze_blanks", "codeblock_remove_opening_blank", lsp_format = "never" },
      -- typst = { "typstyle", lsp_format = "prefer" },
      -- typst = { "prettypst" },
      ["markdown"] = { "prettier", "markdownlint-cli2", "markdown-toc", "markdown_boundary_newlines" },
      ["markdown.mdx"] = { "prettier", "markdownlint-cli2", "markdown-toc", "markdown_boundary_newlines" },
    },
  },
}
