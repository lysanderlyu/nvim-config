return {
  {
    "folke/noice.nvim",
    lazy = true,
    event = "VeryLazy",
    -- Local patch: for the floating cmdline popup, anchor the completion
    -- popupmenu below the popup and follow the cmdline cursor column.
    -- Re-applied after (re)install/update; re-check against upstream when
    -- updating the plugin.
    build = function(plugin)
      local patch = vim.fn.stdpath("config") .. "/patches/noice-cmdline-popupmenu.patch"
      if vim.fn.filereadable(patch) == 0 then
        return
      end
      local dir = plugin.dir
      local check = vim.system({ "git", "-C", dir, "apply", "--reverse", "--check", patch }, { text = true }):wait()
      if check.code == 0 then
        return
      end
      local apply = vim.system({ "git", "-C", dir, "apply", patch }, { text = true }):wait()
      if apply.code ~= 0 then
        vim.notify("noice cmdline popupmenu patch failed: " .. vim.trim(apply.stderr or ""), vim.log.levels.ERROR)
      end
    end,
    dependencies = {
      "MunifTanjim/nui.nvim",
      "rcarriga/nvim-notify",
    },
    config = function()
      require("noice").setup({
        cmdline = {
          format = {
            cmdline = { pattern = "^:", icon = "", lang = "vim" },
            search_down = { kind = "search", pattern = "^/", icon = " " },
            search_up = { kind = "search", pattern = "^%?", icon = " " },
          },
          view = "cmdline_popup",
          opts = {
            position = { row = 5, col = "50%" },
            size = { width = 90, height = "auto" },
          },
        },
        views = {
          -- Let Noice position the menu relative to the cmdline cursor (the
          -- local patch in noice/ui/popupmenu/nui.lua anchors it just below
          -- the floating cmdline popup and follows the cursor column).
          cmdline_popupmenu = {
            relative = "editor",
            size = { width = "auto", height = "auto", max_height = 15 },
            border = { style = "rounded", padding = { 0, 1 } },
            win_options = {
              winhighlight = { Normal = "Normal", FloatBorder = "NoiceCmdlinePopupBorder" },
            },
          },
        },
        messages = {
          view = "notify",
          view_error = "notify",
          view_warn = "notify",
          view_history = "messages", -- Redirects history to Noice's message view
        },
        commands = {
          -- Used by both `:Noice history` and `:Noice telescope` (<leader>n).
          -- The default filter only keeps `msg_show` events of kind "", so
          -- echo/echomsg/print/command output never reaches the picker; add a
          -- catch-all for every msg_show kind.
          history = {
            filter = {
              any = {
                { event = "notify" },
                { error = true },
                { warning = true },
                { event = "msg_show", kind = { "" } },
                { event = "lsp", kind = "message" },
                { event = "msg_show" },
              },
            },
          },
        },
      })

      -- Noice (Neovim 0.11+) draws a real cursor in the cmdline popup.
      -- Default guicursor maps mode `c` to block; prefer an insert-style bar.
      vim.opt.guicursor:append("c:ver25")

      -- Noice's `notify` view prefers Snacks as its backend when available, so
      -- notifications never enter nvim-notify's history and `:Telescope notify`
      -- stays empty. Use Noice's own history instead: it is backend-agnostic and
      -- also contains errors, warnings, and LSP messages.
      vim.keymap.set("n", "<leader>n", "<cmd>Noice telescope<CR>", { desc = "Search Notification History" })
    end,
  }
}
