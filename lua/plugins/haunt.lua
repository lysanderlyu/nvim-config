-- File shortcuts for the haunt Telescope picker, mirroring the other pickers:
-- <C-y>/<C-S-y> copy realpath/relative path, <C-c> copy the file object,
-- <C-o> open with the system app, <C-v>/<C-s>/<C-t> open in a split/tab at the
-- bookmark's line.
---@param prompt_bufnr integer
---@param map fun(modes: string|string[], key: string, fn: function)
---@return boolean
local function telescope_path_maps(prompt_bufnr, map)
  local clipboard = require("utils.clipboard")
  local action_state = require("telescope.actions.state")
  local action_set = require("telescope.actions.set")

  ---@return string|nil
  local function selected_file()
    local entry = action_state.get_selected_entry()
    local file = entry and entry.value and entry.value.file
    if not file or file == "" then
      vim.notify("No bookmark under the cursor", vim.log.levels.WARN)
      return nil
    end
    return file
  end

  ---@param mode "realpath"|"relpath"
  local function copy_path(mode)
    return function()
      local file = selected_file()
      if not file then
        return
      end
      local text = clipboard.copy_paths({ mode == "realpath" and clipboard.realpath(file) or clipboard.relpath(file) })
      vim.notify((mode == "realpath" and "Realpath" or "Relative path") .. " copied: " .. text)
    end
  end

  local binds = {
    ["<C-y>"] = copy_path("realpath"),
    ["<C-S-y>"] = copy_path("relpath"),
    ["<C-c>"] = function()
      local file = selected_file()
      if file then
        clipboard.copy_fs_object(file)
      end
    end,
    ["<C-o>"] = function()
      local file = selected_file()
      if file then
        clipboard.open_path(clipboard.realpath(file))
      end
    end,
    ["<C-v>"] = function()
      action_set.select(prompt_bufnr, "vertical")
    end,
    ["<C-s>"] = function()
      action_set.select(prompt_bufnr, "horizontal")
    end,
    ["<C-t>"] = function()
      action_set.select(prompt_bufnr, "tab")
    end,
  }
  for key, fn in pairs(binds) do
    map({ "i", "n" }, key, fn)
  end

  return true
end

-- The picker resolves to Snacks here (snacks -> telescope -> fzf-lua in
-- `picker = "auto"`), so bind the same shortcuts as picker actions for its
-- input and list windows. Open actions are custom because haunt replaces
-- Snacks' `confirm`; the built-in `edit_*` actions resolve through it and
-- would ignore their split/tab command.
---@return table
local function snacks_picker_opts()
  local clipboard = require("utils.clipboard")

  ---@param item table|nil
  ---@return string|nil
  local function item_file(item)
    local file = item and item.file
    if not file or file == "" then
      vim.notify("No bookmark under the cursor", vim.log.levels.WARN)
      return nil
    end
    return file
  end

  ---@param mode "realpath"|"relpath"
  local function copy_path(mode)
    return function(_, item)
      local file = item_file(item)
      if not file then
        return
      end
      local text = clipboard.copy_paths({ mode == "realpath" and clipboard.realpath(file) or clipboard.relpath(file) })
      vim.notify((mode == "realpath" and "Realpath" or "Relative path") .. " copied: " .. text)
    end
  end

  ---Open the bookmark file at its line with a vim edit command. Haunt replaces
  ---Snacks' `confirm`, so the built-in `edit_*` actions would ignore their cmd.
  ---@param picker table
  ---@param item table|nil
  ---@param cmd string
  local function open_in(picker, item, cmd)
    local file = item_file(item)
    if not file then
      return
    end
    local line = item.pos and item.pos[1] or item.line or 1
    local function open()
      picker:close()
      vim.cmd(cmd .. " " .. vim.fn.fnameescape(file))
      pcall(vim.api.nvim_win_set_cursor, 0, { line, 0 })
      vim.cmd("normal! zz")
    end
    -- Leave insert mode first, like Snacks' own jump action.
    if vim.fn.mode():sub(1, 1) == "i" then
      vim.cmd.stopinsert()
      vim.schedule(open)
    else
      open()
    end
  end

  local keys = {
    ["<C-y>"] = { "haunt_copy_realpath", mode = { "i", "n" }, desc = "Copy realpath" },
    ["<C-S-y>"] = { "haunt_copy_relpath", mode = { "i", "n" }, desc = "Copy relative path" },
    ["<C-c>"] = { "haunt_copy_fs_object", mode = { "i", "n" }, desc = "Copy file to clipboard" },
    ["<C-o>"] = { "haunt_open_with_system", mode = { "i", "n" }, desc = "Open with system app" },
    ["<C-v>"] = { "haunt_open_vsplit", mode = { "i", "n" }, desc = "Open in vertical split" },
    ["<C-s>"] = { "haunt_open_split", mode = { "i", "n" }, desc = "Open in horizontal split" },
    ["<C-t>"] = { "haunt_open_tab", mode = { "i", "n" }, desc = "Open in new tab" },
  }

  return {
    actions = {
      haunt_copy_realpath = copy_path("realpath"),
      haunt_copy_relpath = copy_path("relpath"),
      haunt_copy_fs_object = function(_, item)
        local file = item_file(item)
        if file then
          clipboard.copy_fs_object(file)
        end
      end,
      haunt_open_with_system = function(_, item)
        local file = item_file(item)
        if file then
          clipboard.open_path(clipboard.realpath(file))
        end
      end,
      haunt_open_vsplit = function(picker, item)
        open_in(picker, item, "vsplit")
      end,
      haunt_open_split = function(picker, item)
        open_in(picker, item, "split")
      end,
      haunt_open_tab = function(picker, item)
        open_in(picker, item, "tabedit")
      end,
    },
    win = {
      input = { keys = keys },
      list = { keys = keys },
    },
  }
end

return {
  -- Ghost-text annotations anchored to code lines; notes live outside the file.
  -- <leader>h group: gitsigns owns hs/hr/hS/hu/hp/hb, so this keeps ha/ht/hd/hn/hN/hl/hq.
  {
    "https://git.thenoetrevino.com/noe.trevino/haunt.nvim",
    opts = {
      virt_text_pos = "eol", -- "above" puts a bordered box above the line instead
      per_branch_bookmarks = true, -- annotations are per git branch
      picker = "auto", -- snacks -> telescope -> fzf-lua -> vim.ui.select
    },
    keys = {
      { "<leader>ha", function() require("haunt.api").annotate() end, mode = { "n", "x" }, desc = "Haunt: annotate" },
      { "<leader>ht", function() require("haunt.api").toggle_annotation() end, desc = "Haunt: toggle annotation" },
      { "<leader>hd", function() require("haunt.api").delete() end, desc = "Haunt: delete annotation" },
      { "<leader>hn", function() require("haunt.api").next() end, desc = "Haunt: next annotation" },
      { "<leader>hN", function() require("haunt.api").prev() end, desc = "Haunt: previous annotation" },
      {
        "<leader>hl",
        function()
          -- Snacks and Telescope ignore each other's options here.
          local opts = snacks_picker_opts()
          opts.attach_mappings = telescope_path_maps
          require("haunt.picker").show(opts)
        end,
        desc = "Haunt: list annotations",
      },
      { "<leader>hq", function() require("haunt.api").to_quickfix() end, desc = "Haunt: send to quickfix" },
    },
  },
}
