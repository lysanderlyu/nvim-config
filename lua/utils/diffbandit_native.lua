-- Open a DiffBandit folder row in Neovim's built-in diff (:diffthis).
--
-- DiffBandit folder views (DiffBanditFolderDiff / DiffBanditGit overview) open
-- <CR> rows as a DiffBandit file detail; <C-CR> shows the same pair with the
-- native diff instead. A side that does not exist (added/deleted file) becomes
-- an empty scratch buffer, so vimdiff still shows the whole-file change.
local M = {}

local uv = vim.uv or vim.loop

local function path_exists(path)
  return path ~= nil and path ~= "" and uv.fs_stat(path) ~= nil
end

local function filetype_for(path)
  if not path or path == "" then
    return nil
  end
  local ok, ft = pcall(vim.filetype.match, { filename = path })
  return ok and ft or nil
end

---@param path string|nil
---@param hint string|nil filetype hint for the empty side
local function edit_side(path, hint)
  if path_exists(path) then
    vim.cmd("edit " .. vim.fn.fnameescape(path))
    return
  end
  vim.cmd("enew")
  if hint and hint ~= "" then
    pcall(vim.api.nvim_set_option_value, "filetype", hint, { buf = 0 })
  end
end

---Show `left_path` vs `right_path` in a new tab using :diffthis.
---@param left_path string|nil
---@param right_path string|nil
---@return boolean
function M.open_paths(left_path, right_path)
  if not (path_exists(left_path) or path_exists(right_path)) then
    return false
  end
  local hint = filetype_for(left_path) or filetype_for(right_path)

  vim.cmd("tabnew")
  if path_exists(left_path) then
    vim.cmd("edit " .. vim.fn.fnameescape(left_path))
  end
  vim.cmd("vsplit")
  edit_side(right_path, hint)

  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    vim.api.nvim_win_call(win, function()
      vim.cmd("diffthis")
    end)
  end
  return true
end

return M
