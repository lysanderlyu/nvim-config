return {
  {
    "lewis6991/gitsigns.nvim",
    config = function()
      require("gitsigns").setup({
        signs = {
          add          = { text = '|' },
          change       = { text = '|' },
          delete       = { text = '_' },
          topdelete    = { text = '‾' },
          changedelete = { text = '~' },
          untracked    = { text = '┆' },
        },
        signs_staged = {
          add          = { text = '|' },
          change       = { text = '|' },
          delete       = { text = '_' },
          topdelete    = { text = '‾' },
          changedelete = { text = '~' },
          untracked    = { text = '┆' },
        },
        signs_staged_enable = true,
        numhl = true,
        linehl = false,
        _threaded_diff = true,
        watch_gitdir = { 
            enable = true,
            follow_files = true,
            interval = 3000
        },
        current_line_blame = true, -- Toggle with `:Gitsigns toggle_current_line_blame`
        current_line_blame_opts = {
          virt_text = true,
          virt_text_pos = 'eol', -- 'eol' | 'overlay' | 'right_align'
          delay = 500,
          ignore_whitespace = false,
          virt_text_priority = 100,
          use_focus = true,
        },
        current_line_blame_formatter = '<author>, <author_time:%R> - <summary>',
        sign_priority = 6,
        update_debounce = 100,
        status_formatter = nil, -- Use default
        max_file_length = 40000, -- Disable if file is longer than this (in lines)
        on_attach = function(bufnr)
          -- Fugitive/gitsigns revision buffers use buftype '' and a commit rev.
          -- current_line_blame then runs: git blame --contents - <rev> -- path
          -- which fatals on git < 2.41 ("cannot use --contents with final commit
          -- object name"). Diff is already shown by Gvdiffsplit; skip attach.
          local name = vim.api.nvim_buf_get_name(bufnr)
          if vim.startswith(name, "fugitive://") or vim.startswith(name, "gitsigns://") then
            return false
          end

          local gs = package.loaded.gitsigns
          local map = function(mode, lhs, rhs, desc)
            vim.keymap.set(mode, lhs, rhs, { buffer = bufnr, silent = true, desc = desc })
          end

          -- Stage specific line hunk
          map("n", "<leader>hs", gs.stage_hunk, "Git: Stage hunk")
          -- Reset hunk
          map("n", "<leader>hr", gs.reset_hunk, "Git: Reset hunk")
          -- Stage the whole buffer
          map("n", "<leader>hS", gs.stage_buffer, "Git: Stage buffer")
          -- Undo stage
          map("n", "<leader>hu", gs.undo_stage_hunk, "Git: Undo stage hunk")
          -- Preview hunk
          map("n", "<leader>hp", gs.preview_hunk, "Git: Preview hunk")
          -- Jump to the next / previous diff hunk (差异点)
          map("n", "]h", function() gs.nav_hunk("next") end, "Git: Next hunk")
          map("n", "[h", function() gs.nav_hunk("prev") end, "Git: Previous hunk")
          -- Blame line
          map("n", "<leader>hb", gs.blame_line, "Git: Blame line")
        end,
      })
    end,
  },
}

