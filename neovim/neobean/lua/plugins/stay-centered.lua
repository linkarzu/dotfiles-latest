-- https://github.com/arnamak/stay-centered.nvim
return {
  {
    "arnamak/stay-centered.nvim",
    enabled = vim.g.scrollback_mode ~= "neobean" and vim.g.simpler_scrollback ~= "deeznuts",
    config = function()
      require("stay-centered").setup({
        -- Snacks dashboard manages its own cursor placement, so don't recenter it.
        -- The claude ideas question box opens at its top so I can read it.
        skip_filetypes = { "snacks_dashboard", "claude_ideas_box" },
      })
      -- Define the keymap to toggle the stay-centered plugin
      -- I had to move this keymap here inside, otherwise the plugin started
      -- disabled if I set the keymap outside under "keys"
      vim.keymap.set("n", "<leader>US", function()
        require("stay-centered").toggle()
        vim.notify("Toggled stay-centered", vim.log.levels.INFO)
      end, { desc = "[P]Toggle stay-centered.nvim" })
    end,
  },
}
