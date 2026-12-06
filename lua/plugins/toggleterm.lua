return {
  {
    'akinsho/toggleterm.nvim',
    version = "*",
    config = function()
      require("toggleterm").setup({
        size = 20,
        open_mapping = [[<c-\>]], -- Shortcut to toggle
        hide_numbers = true,
        shade_terminals = true,
        start_in_insert = true,
        insert_mappings = true,
        terminal_mappings = true,
        persist_size = true,
        direction = 'horizontal', -- 'vertical' | 'horizontal' | 'window' | 'float'
        close_on_exit = true,
        shell = vim.o.shell,
      })

      -- Custom Keymaps
      local opts = { noremap = true, silent = true }
      -- Terminals by position (count keeps them independent: 1 = bottom, 2 = right)
      vim.keymap.set('n', '<leader>sc', '<cmd>1ToggleTerm direction=horizontal<cr>', { desc = "Terminal (bottom)" })
      -- toggleterm's vertical split opens on the right by default (botright vsplit);
      -- size is half the current column count.
      vim.keymap.set('n', '<leader>sC', function()
        local term = require("toggleterm.terminal").get_or_create_term(2, nil, "vertical")
        if term:is_open() then
          term:close()
          return
        end
        term:open(math.floor(vim.o.columns / 2), "vertical")
      end, { desc = "Terminal (right, 50%)" })

      function _G.set_terminal_keymaps()
        local opts = {buffer = 0}
        vim.keymap.set('t', '<esc>', [[<C-\><C-n>]], opts)
        vim.keymap.set('t', 'jk', [[<C-\><C-n>]], opts)
        vim.keymap.set('t', '<C-h>', [[<Cmd>wincmd h<CR>]], opts)
        vim.keymap.set('t', '<C-j>', [[<Cmd>wincmd j<CR>]], opts)
        vim.keymap.set('t', '<C-k>', [[<Cmd>wincmd k<CR>]], opts)
        vim.keymap.set('t', '<C-l>', [[<Cmd>wincmd l<CR>]], opts)
      end
      
      -- only apply to toggleterm buffers
      vim.cmd('autocmd! TermOpen term://*toggleterm#* lua set_terminal_keymaps()')
    end
  }
}
