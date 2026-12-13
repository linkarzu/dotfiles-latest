-- Filename: ~/github/dotfiles-latest/neovim/neobean/lua/plugins/noice.lua
-- ~/github/dotfiles-latest/neovim/neobean/lua/plugins/noice.lua

-- I want to change the default notifications to be less obtrussive (if that's even a word)
-- https://github.com/folke/noice.nvim

return {
  {
    "folke/noice.nvim",
    event = "VeryLazy",
    opts = {
      presets = {
        -- This is the search bar or popup that shows up when you press /
        -- Setting this to false makes it a popup and true the search bar at the bottom
        -- search middle
        bottom_search = false,
        -- This enables the border on vim.lsp.buf.hover() that I bring up with
        -- uppercase K, solution provided by @abhra-linux in my video:
        -- https://youtu.be/SXKsIyYJIrU
        lsp_doc_border = true, -- add a border to hover docs and signature help
      },
      messages = {
        -- NOTE: If you enable messages, then the cmdline is enabled automatically.
        -- This is a current Neovim limitation.
        enabled = true, -- enables the Noice messages UI
        view = "mini", -- default view for messages
        view_error = "mini", -- view for errors
        view_warn = "mini", -- view for warnings
        view_history = "mini", -- view for :messages
        view_search = "mini", -- view for search count messages. Set to `false` to disable
      },
      notify = {
        -- Noice can be used as `vim.notify` so you can route any notification like other messages
        -- Notification messages have their level and other properties set.
        -- event is always "notify" and kind can be any log level as a string
        -- The default routes will forward notifications to nvim-notify
        -- Benefit of using Noice for this is the routing and consistent history view
        enabled = true,
        view = "mini",
      },
      lsp = {
        message = {
          -- Messages shown by lsp servers
          enabled = true,
          view = "mini",
        },
      },
      views = {
        -- This sets the position for the search popup that shows up with / or with :
        cmdline_popup = {
          position = {
            row = "40%",
            col = "50%",
          },
        },
        mini = {
          -- timeout = 5000, -- timeout in milliseconds
          timeout = vim.g.neovim_mode == "skitty" and 2000 or 5000,
          align = "center",
          position = {
            -- Centers messages top to bottom
            row = "95%",
            -- Aligns messages to the far right
            col = "100%",
          },
        },
      },
    },
  },
  {
    -- Stream lessons: with <leader>uR on, a : command's result shows in a popup
    -- with the command (config/modules/lesson_output.lua).
    -- A function, so the route goes in front of LazyVim's instead of replacing them
    "folke/noice.nvim",
    opts = function(_, opts)
      local lesson_output = require("config.modules.lesson_output")
      lesson_output.setup()
      opts.routes = opts.routes or {}
      table.insert(opts.routes, 1, {
        filter = { event = "msg_show", cond = lesson_output.takes },
        opts = { skip = true },
      })
    end,
  },
  {
    -- markdown-oxide rebuilds the whole vault every time a file in it changes on
    -- disk (didChangeWatchedFiles), so auto-save and Claude writing to the note
    -- showed "Constructing Vault markdown_oxide" after almost every save.
    -- Skip that progress message, other LSP progress still shows
    "folke/noice.nvim",
    opts = function(_, opts)
      opts.routes = opts.routes or {}
      table.insert(opts.routes, 1, {
        filter = {
          event = "lsp",
          kind = "progress",
          cond = function(message)
            local progress = message.opts.progress or {}
            return progress.client == "markdown_oxide" and progress.title == "Constructing Vault"
          end,
        },
        opts = { skip = true },
      })
    end,
  },
  {
    -- noice drops a message that is the same as the last one it showed (Neovim
    -- sends some again on redraw), so :=answer a second time showed nothing.
    -- Every : command I run forgets that last message, so its answer shows again
    "folke/noice.nvim",
    init = function()
      vim.api.nvim_create_autocmd("CmdlineLeave", {
        group = vim.api.nvim_create_augroup("noice_repeat_answers", { clear = true }),
        pattern = ":",
        callback = function()
          pcall(function()
            require("noice.ui.state").clear("msg_show")
          end)
        end,
      })
    end,
  },
}
