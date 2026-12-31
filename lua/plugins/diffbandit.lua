return {
  {
    "CoreyKaylor/diffbandit.nvim",
    tag = "v0.5.0", -- pin to latest release; bump manually after reading changelog
    -- Local patch: folder compare / folder-diff list pairs renamed files by
    -- content similarity (R old → new). Re-applied after (re)install/update;
    -- re-check against upstream when bumping the tag.
    build = function(plugin)
      local patch = vim.fn.stdpath("config") .. "/patches/diffbandit-folder-renames.patch"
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
        vim.notify("diffbandit rename patch failed: " .. vim.trim(apply.stderr or ""), vim.log.levels.ERROR)
      end
    end,
    module = "diffbandit", -- let require("diffbandit") lazily load it
    cmd = {
      "DiffBandit",
      "DiffBanditBuffers",
      "DiffBanditFromDiff",
      "DiffBanditOrig",
      "DiffBanditFolderDiff",
      "DiffBanditGit",
      "DiffBanditGitFolder",
      "DiffBanditGitCurrent",
      "DiffBanditCommitPanel",
      "DiffBanditGitMenu",
      "DiffBanditGitLog",
      "DiffBanditGitBranches",
      "DiffBanditGitStashes",
      "DiffBanditGitRebase",
      "DiffBanditGitReflog",
      "DiffBanditJjOps",
      "DiffBanditGitCommit",
      "DiffBanditGitCompare",
      "DiffBanditGitCheckout",
      "DiffBanditMerge",
      "DiffBanditClose",
      "DiffBanditLaunch",
      "DiffBanditInstallNative",
      "DiffBanditNativeStatus",
      "DiffBanditMarked",
      "DiffBanditMarkClear",
      "DiffBanditIgnore",
    },
    config = function()
      -- <Space> is the leader. DiffBandit binds these keys buffer-locally
      -- with nowait, so a <Space> default swallows every <leader>… sequence
      -- in its views. Move them to <Tab> (za still expands folders).
      require("diffbandit").setup({
        -- Scroll each pane on its own; ]c / [c still align both views on the
        -- chunk. (v0.5.0 turns the lock on by default.)
        ui = {
          scroll_lock = false,
          horizontal_scroll_lock = false,
        },
        actions = {
          keys = {
            toggle_stage = "<Tab>",
          },
        },
        git = {
          panel = {
            keys = {
              toggle_stage = "<Tab>",
              toggle_amend = "<Tab>",
            },
          },
        },
        folder = {
          keys = {
            toggle_expand = "<Tab>",
          },
        },
      })

      -- Entering a diff pane fires WinEnter, and the session handler calls
      -- document.ensure_language_features(buf, ft), which redoes
      -- vim.deepcopy(<lsp config>) + vim.lsp.start + :LspStart on every visit
      -- even when the client is already attached. From the file list ]c / [c
      -- hops list -> right pane -> list, so each jump paid ~150 ms of repeated
      -- LSP startup; run it once per buffer + filetype instead.
      local document = require("diffbandit.util.document")
      if type(document.ensure_language_features) == "function"
          and not document._ensure_language_features_patched then
        document._ensure_language_features_patched = true
        local ensure_once = document.ensure_language_features
        local seen = {}
        document.ensure_language_features = function(bufnr, filetype)
          local key = tostring(bufnr) .. ":" .. tostring(filetype)
          if seen[key] then
            return
          end
          seen[key] = true
          return ensure_once(bufnr, filetype)
        end
      end

      -- Snacks' smooth scroll turns each hunk jump into a 300+ ms animated
      -- scroll that rebuilds the windows step by step. Keep it everywhere
      -- else, but turn it off inside DiffBandit buffers.
      vim.api.nvim_create_autocmd({ "BufWinEnter", "BufEnter" }, {
        group = vim.api.nvim_create_augroup("DiffBanditNoScrollAnim", { clear = true }),
        callback = function(args)
          local tab = vim.api.nvim_get_current_tabpage()
          if vim.t[tab].diffbandit_no_outline then
            vim.b[args.buf].snacks_scroll = false
          end
        end,
      })

      -- Folder diff pane lists have no line numbers: the plugin builds them
      -- with layout.win_opts.source ({ number = false }). Turn them back on
      -- for the left/right tree buffers only (not the middle status gutter).
      vim.api.nvim_create_autocmd("BufWinEnter", {
        group = vim.api.nvim_create_augroup("DiffBanditFolderNumbers", { clear = true }),
        pattern = "*diffbandit-folder-*",
        callback = function(args)
          local buf = args.buf
          if vim.api.nvim_buf_get_name(buf):find("gutter", 1, true) then
            return
          end
          -- Folder:init() sets its window options right after attaching the
          -- buffer, so wait one tick before overriding 'number'.
          vim.schedule(function()
            if not vim.api.nvim_buf_is_valid(buf) then
              return
            end
            local win = vim.fn.bufwinid(buf)
            if win == -1 then
              return
            end
            vim.wo[win].number = true
            vim.wo[win].relativenumber = true
            vim.wo[win].numberwidth = 3
          end)
        end,
      })

      -- The folder lists paint every row to the full window width, so once
      -- 'number' takes its columns the right edge (size / mtime / diff count)
      -- is cut off. Render the text that much narrower than the window.
      local Folder = require("diffbandit.folder")
      local folder_render = Folder.render
      if type(folder_render) == "function" and not Folder._numbers_patched then
        Folder._numbers_patched = true
        Folder.render = function(self, ...)
          local real_width = vim.api.nvim_win_get_width
          local gutter = math.max(3, #tostring(#(self.visible_rows or {}) + 1)) + 1
          vim.api.nvim_win_get_width = function(win)
            local width = real_width(win)
            if win == self.left_win or win == self.right_win then
              return math.max(1, width - gutter)
            end
            return width
          end
          local ok, err = pcall(folder_render, self, ...)
          vim.api.nvim_win_get_width = real_width
          if not ok then
            error(err)
          end
        end
      end

      -- Ignored rows (filtered by the preset ignore groups) stay in the folder
      -- diff list after the active ones; mark them ⊘ and dim them via a
      -- display-only overlay so the row text and highlights stay untouched.
      local Panel = require("diffbandit.panel")
      local panel_render_nav = Panel.render_nav
      if type(panel_render_nav) == "function" and not Panel._ignored_rows_patched then
        Panel._ignored_rows_patched = true
        Panel.render_nav = function(session, ...)
          local nav_win = session and session.panel and session.panel.nav_win
          if nav_win and vim.api.nvim_win_is_valid(nav_win) then
            vim.wo[nav_win].number = true
            vim.wo[nav_win].relativenumber = true
          end
          panel_render_nav(session, ...)
          local panel = session.panel
          if not (panel and panel.nav_buf and vim.api.nvim_buf_is_valid(panel.nav_buf)) then
            return
          end
          local ns = vim.api.nvim_create_namespace("DiffBanditIgnoredRows")
          vim.api.nvim_buf_clear_namespace(panel.nav_buf, ns, 0, -1)
          for i, row in ipairs(panel.rows or {}) do
            local entry = row.type == "file" and row.entry
            if entry and entry.ignored then
              pcall(vim.api.nvim_buf_set_extmark, panel.nav_buf, ns, i - 1, 0, {
                end_row = i,
                end_col = 0,
                hl_group = "Comment",
                hl_eol = true,
                priority = 5,
                virt_text = { { "⊘ ", "Comment" } },
                virt_text_pos = "overlay",
              })
            end
          end
        end
      end

      -- In the left file list (folder diff panel and git status panel), j/k
      -- accept a count: 5j / 3k moves 5 / 3 selectable rows (Panel.move skips
      -- folder/section rows and previews the final selection).
      if type(Panel.setup_keymaps) == "function" and not Panel._count_nav_patched then
        Panel._count_nav_patched = true
        local setup_panel_keymaps = Panel.setup_keymaps
        Panel.setup_keymaps = function(session)
          setup_panel_keymaps(session)
          local panel = session and session.panel
          if not (panel and panel.nav_buf and vim.api.nvim_buf_is_valid(panel.nav_buf)) then
            return
          end
          local ok_keyhelp, panel_keyhelp = pcall(require, "diffbandit.util.keyhelp")
          local base = { buffer = panel.nav_buf, nowait = true, noremap = true, silent = true }
          local function move_with_count(delta)
            return function()
              for _ = 1, vim.v.count1 do
                Panel.move(session, delta)
              end
            end
          end
          local function map_jk(lhs, delta, desc)
            local map_opts = ok_keyhelp and panel_keyhelp.opts(panel.nav_buf, "Files", desc, base)
              or vim.tbl_extend("force", base, { desc = "DiffBandit: " .. desc })
            vim.keymap.set("n", lhs, move_with_count(delta), map_opts)
          end
          map_jk("j", 1, "Next file (previews it)")
          map_jk("k", -1, "Previous file (previews it)")

          -- Ctrl+t / Ctrl+v / Ctrl+s open the selected file the same way as
          -- gf (at the active hunk), but in a new tab / vertical / horizontal
          -- split. Panel.open_file reads navigation.open_file_cmd, so swap it
          -- for the call and restore it afterwards.
          local function map_open_file(lhs, cmd, desc)
            local map_opts = ok_keyhelp and panel_keyhelp.opts(panel.nav_buf, "Files", desc, base)
              or vim.tbl_extend("force", base, { desc = "DiffBandit: " .. desc })
            vim.keymap.set("n", lhs, function()
              local navigation = session.config and session.config.navigation
              if type(navigation) ~= "table" then
                vim.notify("DiffBandit: session has no navigation config", vim.log.levels.ERROR)
                return
              end
              local previous = navigation.open_file_cmd
              navigation.open_file_cmd = cmd
              local ok, result = pcall(Panel.open_file, session)
              navigation.open_file_cmd = previous
              if not ok then
                vim.notify(tostring(result), vim.log.levels.ERROR)
                return
              end
              return result
            end, map_opts)
          end
          map_open_file("<C-t>", "tabedit", "Open selected file in a new tab at the active hunk")
          map_open_file("<C-v>", "vsplit", "Open selected file in a vertical split at the active hunk")
          map_open_file("<C-s>", "split", "Open selected file in a horizontal split at the active hunk")
        end
      end

      -- ]c / [c at the last / first hunk wrap around inside the same file
      -- (notify, no "open next file with changes?" prompt and no jump to the
      -- next queued file). ]f / [f still switch files when there is a queue.
      local Session = require("diffbandit.session")
      local function wrap_chunk_nav(original, direction)
        return function(self, ...)
          local count = self.view and #(self.view.chunks or {}) or 0
          local index = self.current_chunk
          if count > 0 and index then
            if direction == "next" and index >= count then
              self:goto_chunk(1)
              vim.notify("end of file; starting from the top", vim.log.levels.INFO)
              return
            elseif direction == "prev" and index <= 1 then
              self:goto_chunk(count)
              vim.notify("start of file; jumping to the last change", vim.log.levels.INFO)
              return
            end
          end
          return original(self, ...)
        end
      end
      Session.goto_next_chunk = wrap_chunk_nav(Session.goto_next_chunk, "next")
      Session.goto_prev_chunk = wrap_chunk_nav(Session.goto_prev_chunk, "prev")

      -- Pane buffers get swapped on file switch / deferred editable
      -- materialization; re-apply the no-animation flag after every swap.
      if type(Session.replace_sources) == "function" and not Session._no_scroll_anim_patched then
        Session._no_scroll_anim_patched = true
        local replace_sources = Session.replace_sources
        Session.replace_sources = function(self, ...)
          local result = replace_sources(self, ...)
          local panel = self.panel
          for _, buf in ipairs({ self.left_buf, self.right_buf, panel and panel.nav_buf }) do
            if type(buf) == "number" and vim.api.nvim_buf_is_valid(buf) then
              vim.b[buf].snacks_scroll = false
            end
          end
          return result
        end
      end

      -- Plain folder diff in the commit-panel layout (left changed-file list,
      -- j/k previews the diff on the right) instead of the two-tree folder
      -- comparison. The tree view stays available as
      -- require("diffbandit").folder_diff(left, right).
      vim.api.nvim_create_user_command("DiffBanditFolderDiff", function(opts)
        local args = opts.fargs
        if #args < 2 then
          vim.notify("DiffBanditFolderDiff: provide two folder paths", vim.log.levels.ERROR)
          return
        end
        local ok, err = require("utils.diffbandit_dirqueue").open(args[1], args[2])
        if not ok and err then
          vim.notify(err, vim.log.levels.WARN)
        end
      end, {
        nargs = "+",
        complete = "dir",
        desc = "DiffBandit: diff two folders (file list + preview)",
      })

      -- Diff the two paths marked with `b` in nvim-tree (see
      -- utils.diffbandit_marks): folders open the folder diff, files a file diff.
      vim.api.nvim_create_user_command("DiffBanditMarked", function()
        require("utils.diffbandit_marks").diff()
      end, { desc = "DiffBandit: diff the two nvim-tree A/B marks" })
      vim.api.nvim_create_user_command("DiffBanditMarkClear", function()
        require("utils.diffbandit_marks").clear()
      end, { desc = "DiffBandit: clear the nvim-tree A/B marks" })
      -- Toggle a preset ignore group for folder-diff scans at runtime; with no
      -- argument list which groups are on. Rescans the current panel when open.
      vim.api.nvim_create_user_command("DiffBanditIgnore", function(opts)
        local dq = require("utils.diffbandit_dirqueue")
        local group = vim.trim(opts.args or "")
        if group == "" then
          local names = vim.tbl_keys(dq.ignore_groups)
          table.sort(names)
          local marked = {}
          for _, name in ipairs(names) do
            marked[#marked + 1] = (dq.ignore_state(name) and "✓ " or "○ ") .. name
          end
          vim.notify("DiffBandit ignore (✓ on / ○ off): " .. table.concat(marked, "  "), vim.log.levels.INFO)
          return
        end
        local state, err = dq.ignore(group)
        if not state then
          vim.notify("DiffBanditIgnore: " .. tostring(err), vim.log.levels.ERROR)
          return
        end
        local refreshed = 0
        local ok, st = pcall(require, "diffbandit.state")
        if ok and type(st) == "table" and type(st.sessions) == "table" then
          for _, s in pairs(st.sessions) do
            if s._dirqueue and type(s.refresh_git_queue) == "function" then
              if pcall(function()
                s:refresh_git_queue()
              end) then
                refreshed = refreshed + 1
              end
            end
          end
        end
        vim.notify("DiffBandit ignore " .. state .. (refreshed > 0 and " (rescanned)" or ""))
      end, {
        nargs = "?",
        complete = function(arg)
          local ok, dq = pcall(require, "utils.diffbandit_dirqueue")
          if not ok or type(dq.ignore_groups) ~= "table" then
            return {}
          end
          local items = {}
          local names = vim.tbl_keys(dq.ignore_groups)
          table.sort(names)
          for _, name in ipairs(names) do
            if name:find(arg, 1, true) == 1 then
              items[#items + 1] = name
            end
          end
          return items
        end,
        desc = "DiffBandit: toggle a folder-diff ignore group",
      })

      -- :DiffBanditGitFolder shows the repo's changes as a folder overview (HEAD
      -- snapshot left, working tree right) instead of jumping into the first
      -- changed file's diff. The nearest repo of the current buffer is used,
      -- like <leader>gS; file rows open DiffBandit's git file view against the
      -- editable working tree, so hunks can be applied with <leader>dg /
      -- <leader>dp (aliases for the direction-aware apply actions).
      -- (Upstream owns :DiffBanditGit, hence the different name.)
      vim.api.nvim_create_user_command("DiffBanditGitFolder", function(opts)
        if #opts.fargs > 0 then
          vim.notify(
            "DiffBanditGitFolder: flags and pathspecs are not supported by the folder overview",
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
          local panel = session.panel
          for _, buf in ipairs({ session.left_buf, session.right_buf, panel and panel.nav_buf }) do
            if type(buf) == "number" and vim.api.nvim_buf_is_valid(buf) then
              vim.b[buf].snacks_scroll = false
            end
          end
        end
      end

      -- DiffBandit binds its own pane keys, so map <leader>dg / <leader>dp to
      -- get/put in every file session. Git sessions use DiffBandit's
      -- direction-aware hunk actions; file/buffer sessions use its editable
      -- file/buffer hunk actions (both sides are editable since v0.5.0).
      local git_sessions = {
        git = true,
        git_file = true,
        git_commit = true,
        git_compare = true,
      }
      local file_sessions = {
        files = true,
        buffers = true,
        orig = true,
      }
      local function bind_hunk_keys(method, session)
        if type(session) ~= "table" or not (session.left_buf and session.right_buf) then
          return
        end
        -- A session opened from inside utils.diffbandit_detail (open_pair) sees
        -- the module as still loading; that caller binds its own keys.
        local ok, detail = pcall(require, "utils.diffbandit_detail")
        if not ok or type(detail) ~= "table" then
          return
        end
        if git_sessions[method] then
          detail.attach_git_keys(session)
        elseif file_sessions[method] then
          detail.attach_keys(session)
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
        "open_queue",
        "git_panel",
        "orig",
        "merge",
        "merge_files",
        "folder_diff",
      }) do
        local original = diffbandit[method]
        if type(original) == "function" then
          diffbandit[method] = function(...)
            local session, err = original(...)
            mark_no_outline(session)
            bind_hunk_keys(method, session)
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
