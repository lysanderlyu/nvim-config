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
    },
    config = function()
      require("diffbandit").setup()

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
