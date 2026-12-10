-- ~/github/dotfiles-latest/neovim/neobean/lua/plugins/nvim-lspconfig.lua
-- Filename: ~/github/dotfiles-latest/neovim/neobean/lua/plugins/nvim-lspconfig.lua
--
-- https://github.com/neovim/nvim-lspconfig

return {
  "neovim/nvim-lspconfig",
  opts = {

    -- This disables inlay hints
    -- When programming in Go, these made my experience feel like shit, because were
    -- very intrusive and I never got used to them.
    --
    -- Folke has a keymap to toggle inaly hints with <leader>uh
    inlay_hints = { enabled = false },

    -- Add a border to the diagnostics window or popup
    -- https://github.com/LazyVim/LazyVim/discussions/2825#discussioncomment-8914135
    diagnostics = {
      float = {
        border = "rounded",
      },
      -- Merged into LazyVim's virtual_text (prefix, spacing, source stay).
      -- Harper's message is left out on a Claude idea heading in a note and on
      -- a blank line: a folded idea shows its folder and status on the blank
      -- line above the next heading, and that heading's Harper text covered
      -- it. The squiggles still mark the words, <leader>aS still fixes them.
      -- Two rows are checked: the one Harper reported (d.lnum) and the one
      -- Neovim draws the text on, a mark that follows edits (get_logical_pos
      -- in vim/diagnostic.lua). An edit while Harper checks the note, or an
      -- answer for the note as it was a line ago, puts them a row apart:
      -- 2026-12-10 the Blink heading's 'gx' message sat on the gap line above
      -- it, over the folded Kovid idea's status, because d.lnum was the
      -- heading's row before the shift, a line of the idea above
      virtual_text = {
        format = function(d)
          if d.source == "Harper" and d.bufnr and vim.api.nvim_buf_is_valid(d.bufnr) then
            local rows = { d.lnum }
            local ns = d._extmark_id and d.namespace and vim.diagnostic.get_namespace(d.namespace)
            local loc = ns and ns.user_data and ns.user_data.location_ns
            if loc then
              local pos = vim.api.nvim_buf_get_extmark_by_id(d.bufnr, loc, d._extmark_id, {})
              if pos[1] and pos[1] ~= d.lnum then
                table.insert(rows, pos[1])
              end
            end
            local ideas = package.loaded["config.modules.claude_ideas"]
            for _, row in ipairs(rows) do
              local line = vim.api.nvim_buf_get_lines(d.bufnr, row, row + 1, false)[1]
              if not line or not line:find("%S") then
                return nil
              end
              if ideas and ideas.idea_heading and line:match("^##%s") and ideas.idea_heading(d.bufnr, row) then
                return nil
              end
            end
          end
          return d.message
        end,
      },
    },

    servers = {
      ["*"] = {
        keys = {
          {
            "<leader>cr",
            function()
              local group = vim.api.nvim_create_augroup("LinkarzuSaveAfterLspRename", { clear = true })
              -- LSP rename updates references in other buffers but does not save them.
              -- Autosave usually keeps unrelated files clean, so after rename completes,
              -- write all modified buffers to avoid quit prompts for each updated note.
              local autocmd
              autocmd = vim.api.nvim_create_autocmd("LspRequest", {
                group = group,
                callback = function(ev)
                  local request = ev.data and ev.data.request
                  if not request or request.method ~= "textDocument/rename" or request.type ~= "complete" then
                    return
                  end
                  if autocmd then
                    pcall(vim.api.nvim_del_autocmd, autocmd)
                  end
                  vim.schedule(function()
                    vim.cmd("silent! wall")
                  end)
                end,
              })
              vim.lsp.buf.rename()
            end,
            desc = "Rename",
            has = "rename",
          },
          -- LazyVim's <leader>sS shows the symbols in the order the server sends
          -- them (markdown-oxide's looks random), the picker is live so snacks
          -- never sorts it. Newest modified file first, its symbols top to bottom
          -- Each file's mtime is cached for the life of the picker
          {
            "<leader>sS",
            function()
              local mtimes = {}
              Snacks.picker.lsp_workspace_symbols({
                filter = LazyVim.config.kind_filter,
                transform = function(item)
                  local file = item.file
                  if type(file) ~= "string" then
                    return item
                  end
                  local mtime = mtimes[file]
                  if not mtime then
                    local stat = vim.uv.fs_stat(file)
                    mtime = stat and (stat.mtime.sec + stat.mtime.nsec / 1e9) or 0
                    mtimes[file] = mtime
                  end
                  item.mtime = mtime
                  item.lnum = item.pos and item.pos[1] or 0
                  return item
                end,
                sort = { fields = { "mtime:desc", "file", "lnum" } },
                matcher = { sort_empty = true },
              })
            end,
            desc = "LSP Workspace Symbols (newest file first)",
            has = "workspace/symbols",
          },
        },
      },
      marksman = {
        enabled = false,
      },
      -- My Lua lesson files break rules on purpose (2editor = "Vim") and sit in
      -- my notes, which lua_ls would check as one big project. No root there, so
      -- lua_ls never starts for them and no toggle can bring its warnings back
      -- ~/github/dotfiles-latest/neovim/neobean/lua/config/modules/lesson_output.lua
      lua_ls = {
        root_dir = function(bufnr, on_dir)
          local lessons = vim.fs.normalize(vim.fn.expand("~/github/notes/010-newNotes/lua-lessons"))
          local path = vim.fs.normalize(vim.api.nvim_buf_get_name(bufnr))
          if vim.startswith(path, lessons .. "/") then
            return
          end
          -- The same markers nvim-lspconfig's lua_ls uses
          on_dir(vim.fs.root(bufnr, {
            { ".emmyrc.json", ".luarc.json", ".luarc.jsonc" },
            { ".luacheckrc", ".stylua.toml", "stylua.toml", "selene.toml", "selene.yml" },
            { ".git" },
          }))
        end,
      },
      -- markdown-oxide
      markdown_oxide = {
        -- gd also follows [[file#heading]] links that are broken over lines or
        -- point to a heading with [ ] in it, markdown-oxide can't do those
        -- ~/github/dotfiles-latest/neovim/neobean/lua/config/modules/wikilink.lua
        keys = {
          {
            "gd",
            function()
              require("config.modules.wikilink").goto_definition()
            end,
            desc = "Goto Definition (wiki links too)",
            has = "definition",
          },
          -- K in a Claude idea's section shows what it waits on, with r
          -- reply, C continue and D done (claude_ideas.lua, "K: the idea
          -- box"); on a link or outside ideas it's the hover like before
          {
            "K",
            function()
              require("config.modules.claude_ideas").hover()
            end,
            desc = "Hover, or the Claude idea box in an idea",
            has = "hover",
          },
        },
        -- markdown-oxide reports routine vault activity as warnings and errors,
        -- causing lsp.log to grow rapidly without providing useful diagnostics.
        handlers = {
          ["window/logMessage"] = function() end,
        },
        -- Ensure that dynamicRegistration is enabled
        -- This allows the LS to take into account actions like Create Unresolved File, etc
        capabilities = vim.tbl_deep_extend(
          "force",
          vim.lsp.protocol.make_client_capabilities(),
          require("blink.cmp").get_lsp_capabilities(),
          {
            workspace = {
              didChangeWatchedFiles = {
                dynamicRegistration = true,
              },
            },
          }
        ),
      },
      -- https://www.reddit.com/r/neovim/comments/1j7ookn/comment/mgysste/?utm_source=share&utm_medium=web3x&utm_name=web3xcss&utm_term=1&utm_content=share_button
      -- The hover window configuration for the diagnostics is done in lamw26wmal
      -- ~/github/dotfiles-latest/neovim/neobean/lua/config/autocmds.lua
      harper_ls = {
        enabled = true,
        filetypes = { "markdown", "typst" },
        root_dir = function(bufnr, on_dir)
          local umg_root = vim.fs.normalize(vim.fn.expand("~/github/obsidian_main/075-umg"))
          local path = vim.api.nvim_buf_get_name(bufnr)
          if path ~= "" then
            path = vim.fs.normalize(path)
            if vim.bo[bufnr].filetype == "markdown" and (path == umg_root or vim.startswith(path, umg_root .. "/")) then
              return
            end
          end
          local root = vim.fs.root(bufnr, { ".harper-dictionary.txt", ".git" })
          if root then
            on_dir(root)
          end
        end,
        settings = {
          ["harper-ls"] = {
            userDictPath = "~/github/dotfiles-latest/neovim/neobean/spell/en.utf-8.add",
            linters = {
              --   -- Disabling ToDoHyphen because of
              --   -- https://github.com/Automattic/harper/issues/1573#issuecomment-3777776431
              --   -- -- ToDoHyphen = false,
              --   -- SentenceCapitalization = true,
              --   -- SpellCheck = true,
              UseTitleCase = false,
              UnclosedQuotes = false,
              AvoidCurses = false,
              SentenceCapitalization = false,
              -- "config" is the word I use, and slide ids like config-is-a-table must stay
              ExpandConfiguration = false,
            },
            isolateEnglish = true,
            markdown = {
              -- [ignores this part]()
              -- [[ also ignores my marksman links ]]
              IgnoreLinkTitle = true,
            },
          },
        },
      },
    },
  },
}
