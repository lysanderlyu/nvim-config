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

      -- :DiffBanditGit shows the repo's changes as a folder overview (HEAD
      -- snapshot left, working tree right) instead of jumping into the first
      -- changed file's diff. The nearest repo of the current buffer is used,
      -- like <leader>gS; file rows open DiffBandit's git file view against the
      -- editable working tree, so hunks can be applied with <leader>dg /
      -- <leader>dp (aliases for the direction-aware apply actions).
      vim.api.nvim_create_user_command("DiffBanditGit", function(opts)
        if #opts.fargs > 0 then
          vim.notify(
            "DiffBanditGit: flags and pathspecs are not supported by the folder overview",
            vim.log.levels.WARN
          )
          return
        end
        local ok, err = require("utils.diffbandit_folder").open_git()
        if not ok and err then
          vim.notify(err, vim.log.levels.WARN)
        end
      end, {
        nargs = "*",
        force = true,
        desc = "DiffBandit: git changes as a folder overview",
      })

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

      local diffbandit = require("diffbandit")

      -- DiffBandit's panes are real buffers that keep the file's filetype, so
      -- Aerial's open_automatic would open an outline and split the curated
      -- layout. Mark every session's tab; a manual <leader>ao still works.
      local function mark_no_outline(session)
        if type(session) == "table"
            and session.tabpage
            and vim.api.nvim_tabpage_is_valid(session.tabpage) then
          pcall(vim.api.nvim_tabpage_set_var, session.tabpage, "diffbandit_no_outline", true)
        end
      end
      for _, method in ipairs({
        "files",
        "buffers",
        "git",
        "git_file",
        "git_commit",
        "git_compare",
        "git_compare_branches",
        "merge",
        "folder_diff",
      }) do
        local original = diffbandit[method]
        if type(original) == "function" then
          diffbandit[method] = function(...)
            local session, err = original(...)
            mark_no_outline(session)
            return session, err
          end
        end
      end

      -- Review sessions are read-only but still bind toggle-stage to <Space>
      -- with nowait, which swallows the leader. Drop that key, and add the
      -- missing focus_panel hint (C) so the file list is reachable after <CR>.
      for _, method in ipairs({ "git_commit", "git_compare" }) do
        local original = diffbandit[method]
        if type(original) == "function" then
          diffbandit[method] = function(...)
            local session, err = original(...)
            if session then
              local gitlog = require("utils.gitlog")
              gitlog.free_review_stage_key(session)
              gitlog.add_review_hint(session)
            end
            return session, err
          end
        end
      end
    end,
  },
}
