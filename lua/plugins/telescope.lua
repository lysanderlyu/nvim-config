return {
  {
    "nvim-telescope/telescope.nvim",
    -- tag = "0.1.8", -- unpinned: 0.1.8 called nvim-treesitter.parsers.ft_to_lang, removed on main
    dependencies = {
      "nvim-lua/plenary.nvim",
      -- "nvim-telescope/telescope-fzf-native.nvim",
    },

    config = function()
      local telescope = require("telescope")
      local previewers = require("telescope.previewers")
      local actions = require("telescope.actions")
      local action_state = require("telescope.actions.state")
      local finders = require("telescope.finders")
      local tele_utils = require("telescope.utils")

      local telescope_multi = require("utils.telescope_multi")
      telescope_multi.patch_open_actions()

      -- Refresh the git_status picker after stage/unstage/checkout without
      -- moving the cursor. Telescope's default selection_strategy re-selects
      -- the top row on every finder run, so re-select the same file (or the
      -- same list position) after the fresh results are applied. The prompt
      -- is kept too, so an active filter does not get cleared.
      local function refresh_git_status(prompt_bufnr)
        local picker = action_state.get_current_picker(prompt_bufnr)
        if not picker then
          return
        end

        local selection = action_state.get_selected_entry()
        local selected_value = selection and selection.value
        local selected_index = selection and picker.manager:find_entry(selection)

        local output = tele_utils.get_os_command_output(
          { "git", "status", "-z", "-u", "--", "." },
          picker.cwd
        )
        if type(output) ~= "table" then
          return
        end
        local results = {}
        if output[1] and output[1] ~= "" then
          results = vim.split(output[1], "\0", { trimempty = true })
        end

        local entry_maker = picker.finder.entry_maker
        local base = finders.new_table({ results = results, entry_maker = entry_maker })

        local function restore_selection()
          if picker.closed or not picker.manager then
            return
          end
          local count = picker.manager:num_results()
          if count == 0 then
            return
          end

          -- Same file if it is still listed; otherwise the same position.
          local index
          if selected_value then
            for i = 1, count do
              local entry = picker.manager:get_entry(i)
              if entry and entry.value == selected_value then
                index = i
                break
              end
            end
          end
          index = index or math.max(1, math.min(selected_index or 1, count))
          picker:set_selection(picker:get_row(index))
        end

        -- The picker's completor is schedule_wrapped, so queue the restore
        -- behind it to run after Telescope has reset the selection.
        local restore = setmetatable({
          entry_maker = entry_maker,
          close = base.close,
        }, {
          __call = function(_, prompt, process_result, process_complete)
            base(prompt, process_result, function()
              process_complete()
              vim.schedule(restore_selection)
            end)
          end,
        })

        picker:refresh(restore)
      end

      local function run_git(picker, args, label)
        local _, ret, stderr = tele_utils.get_os_command_output(args, picker.cwd)
        if ret ~= 0 then
          vim.notify(
            string.format("git %s failed: %s", label, vim.trim(table.concat(stderr or {}, " "))),
            vim.log.levels.ERROR
          )
          return false
        end
        return true
      end

      local function git_add_selected(prompt_bufnr)
        local picker = action_state.get_current_picker(prompt_bufnr)
        local selection = action_state.get_selected_entry()
        if not picker or not selection then
          return
        end
        if run_git(picker, { "git", "add", "--", selection.value }, "add") then
          refresh_git_status(prompt_bufnr)
        end
      end

      -- Checkout (discard unstaged changes) without closing the picker;
      -- Telescope's actions.git_checkout closes it.
      local function git_checkout_selected(prompt_bufnr)
        local picker = action_state.get_current_picker(prompt_bufnr)
        local selection = action_state.get_selected_entry()
        if not picker or not selection then
          return
        end
        if run_git(picker, { "git", "checkout", "--", selection.value }, "checkout") then
          vim.cmd("checktime")
          refresh_git_status(prompt_bufnr)
        end
      end

      local function git_unstage_selected(prompt_bufnr)
        local picker = action_state.get_current_picker(prompt_bufnr)
        local selection = action_state.get_selected_entry()
        if not picker or not selection then
          return
        end
        local cmd = { "git", "restore", "--staged", "--", selection.value }
        -- Unborn branch (fresh repo, no commits) has no HEAD to restore from;
        -- drop the staged entry from the index instead.
        local head = vim.system(
          { "git", "-C", picker.cwd or vim.fn.getcwd(), "rev-parse", "--verify", "-q", "HEAD" },
          { text = true }
        ):wait()
        if head.code ~= 0 then
          cmd = { "git", "rm", "--cached", "-r", "--", selection.value }
        end
        if run_git(picker, cmd, "restore") then
          refresh_git_status(prompt_bufnr)
        end
      end

      -- Candidate list with Ctrl-j/k; preview half-page with Ctrl-d/u.
      -- Tab toggles multi-select (git status go / <leader>go); Ctrl-t/s/v/x open all selected.
      local two_pane_keys = {
        ["<C-j>"] = actions.move_selection_next,
        ["<C-k>"] = actions.move_selection_previous,
        ["<C-d>"] = actions.preview_scrolling_down,
        ["<C-u>"] = actions.preview_scrolling_up,
        ["<Tab>"] = actions.toggle_selection + actions.move_selection_next,
        ["<S-Tab>"] = actions.toggle_selection + actions.move_selection_previous,
        ["<C-s>"] = actions.select_horizontal,
      }

      telescope.setup({
        defaults = {
          -- Replaces last char of caret/prefix when multi-selected (Telescope convention).
          multi_icon = "•",
          preview = {
            treesitter = {
              enable = false, -- nvim-treesitter main 移除了 configs API，禁用避免 preview 报错
            },
          },
          mappings = {
            i = two_pane_keys,
            n = two_pane_keys,
          },
        },
        pickers = {
          git_status = {
            layout_strategy = "horizontal",
            layout_config = {
              width = 0.95,
              height = 0.95,
              preview_width = 0.55,
            },
            -- Runs after Telescope's git_status attach (which binds <Tab> to staging).
            attach_mappings = function(prompt_bufnr, _map)
              local tab_mark_next = actions.toggle_selection + actions.move_selection_next
              local tab_mark_prev = actions.toggle_selection + actions.move_selection_previous
              vim.keymap.set({ "i", "n" }, "<Tab>", function()
                tab_mark_next(prompt_bufnr)
              end, {
                buffer = prompt_bufnr,
                nowait = true,
                desc = "telescope|toggle_selection + move_selection_next",
              })
              vim.keymap.set({ "i", "n" }, "<S-Tab>", function()
                tab_mark_prev(prompt_bufnr)
              end, {
                buffer = prompt_bufnr,
                nowait = true,
                desc = "telescope|toggle_selection + move_selection_previous",
              })
              -- Stage/unstage moved off Tab (was git_staging_toggle).
              -- <C-g>s always stages, <C-g>u always unstages.
              vim.keymap.set({ "i", "n" }, "<C-g>s", function()
                git_add_selected(prompt_bufnr)
              end, {
                buffer = prompt_bufnr,
                desc = "telescope|git_add",
              })
              vim.keymap.set({ "i", "n" }, "<C-g>u", function()
                git_unstage_selected(prompt_bufnr)
              end, {
                buffer = prompt_bufnr,
                desc = "telescope|git_restore_staged",
              })
              -- Checkout the file under the cursor (discards unstaged changes),
              -- staying in the picker.
              vim.keymap.set({ "i", "n" }, "<C-g>x", function()
                git_checkout_selected(prompt_bufnr)
              end, {
                buffer = prompt_bufnr,
                desc = "telescope|git_checkout",
              })
              -- <C-y> realpath, <C-S-y> repo-relative path, <C-o> open with the
              -- system app (same as the fzf pickers); copies <Tab>-selected
              -- files, opens the one under the cursor.
              require("utils.clipboard").telescope_path_maps(prompt_bufnr)
              -- Re-bind open keys after Telescope defaults (multi-open via action_set.edit hook).
              vim.schedule(function()
                telescope_multi.bind_open_keys(prompt_bufnr)
              end)
              return true
            end,
          },
          git_branches = {
            previewer = previewers.new_termopen_previewer({
              get_command = function(entry)
                return {
                  "git",
                  "-c", "core.pager=cat",
                  "log",
                  "-n", "1000", -- limit to 1000 lines
                  "--decorate",
                  "--graph",
                  "--oneline",
                  entry.value,
                }
              end,
            }),
          },
        },
      })

      -- telescope.load_extension("fzf")

      local opts = { noremap = true, silent = true }

      -- Function Outline with Treesitter
      -- vim.keymap.set("n", "<leader>cf", ":ShowFunctionsTelescope<CR>", opts)

    end,
  },
}
