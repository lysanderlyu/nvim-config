return {
  {
    "CoreyKaylor/diffbandit.nvim",
    tag = "v0.3.0", -- pin to latest release; bump manually after reading changelog
    module = "diffbandit", -- let require("diffbandit") lazily load it
    cmd = {
      "DiffBandit",
      "DiffBanditBuffers",
      "DiffBanditFolderDiff",
      "DiffBanditGit",
      "DiffBanditGitCurrent",
      "DiffBanditCommitPanel",
      "DiffBanditGitMenu",
      "DiffBanditGitLog",
      "DiffBanditGitCommit",
      "DiffBanditGitCompare",
      "DiffBanditGitCheckout",
      "DiffBanditMerge",
      "DiffBanditLaunch",
      "DiffBanditMarked",
      "DiffBanditMarkClear",
    },
    config = function()
      require("diffbandit").setup({
        folder = {
          keys = {
            -- The folder view maps <Space> buffer-locally with nowait to
            -- expand/collapse. Since <Space> is the leader, that mapping
            -- swallows every <leader>… sequence there. Use <Tab> instead
            -- (za still works too).
            toggle_expand = "<Tab>",
          },
        },
      })

      -- Diff the two paths marked with `b` in nvim-tree (see
      -- utils.diffbandit_marks): folders open the folder diff, files a file diff.
      vim.api.nvim_create_user_command("DiffBanditMarked", function()
        require("utils.diffbandit_marks").diff()
      end, { desc = "DiffBandit: diff the two nvim-tree A/B marks" })
      vim.api.nvim_create_user_command("DiffBanditMarkClear", function()
        require("utils.diffbandit_marks").clear()
      end, { desc = "DiffBandit: clear the nvim-tree A/B marks" })

      -- Folder sessions opened outside utils.diffbandit_folder (e.g. the
      -- :DiffBanditFolderDiff command) get the same scroll-synced panes.
      vim.api.nvim_create_autocmd("BufWinEnter", {
        callback = function(args)
          if not vim.api.nvim_buf_get_name(args.buf):find("diffbandit%-folder%-left%-%d+$") then
            return
          end
          local wins = vim.fn.win_findbuf(args.buf)
          if #wins == 0 then
            return
          end
          local tabpage = vim.api.nvim_win_get_tabpage(wins[1])
          -- Folder.start registers the session after its layout is built.
          vim.schedule(function()
            local state = package.loaded["diffbandit.state"]
            local session = state and state.sessions[tabpage]
            if session then
              require("utils.diffbandit_folder").bind_panes(session)
            end
          end)
        end,
      })
    end,
  },
}
