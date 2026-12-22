-- Two-slot "Diff A/B" marks driven from nvim-tree.
--
-- Press `b` in the tree to put the node under the cursor into slot A, then
-- `b` on a second node to put it into slot B. The slots are rendered as A/B
-- signs by utils.diffbandit_marks_decorator, and `D` in the tree (or
-- :DiffBanditMarked) diffs the two marked paths with DiffBandit (folders ->
-- folder diff, files -> file diff). Marking a third path keeps A and replaces
-- B; pressing `b` on a marked node clears its slot.
local M = {}

M.a = nil
M.b = nil

local function short(path)
  return path and vim.fn.fnamemodify(path, ":~") or "—"
end

---@param path string
---@return "a"|"b"|nil
function M.slot_for(path)
  if path == M.a then
    return "a"
  end
  if path == M.b then
    return "b"
  end
end

function M.redraw()
  pcall(function()
    local explorer = require("nvim-tree.core").get_explorer()
    if explorer then
      explorer.renderer:draw()
    end
  end)
end

---@param path string
function M.toggle(path)
  local slot = M.slot_for(path)
  if slot == "a" then
    M.a = nil
    vim.notify("Diff A cleared")
  elseif slot == "b" then
    M.b = nil
    vim.notify("Diff B cleared")
  elseif not M.a then
    M.a = path
    vim.notify("Diff A: " .. short(path))
  else
    M.b = path
    vim.notify("Diff B: " .. short(path))
  end
  M.redraw()
end

function M.toggle_under_cursor()
  local node = require("nvim-tree.api").tree.get_node_under_cursor()
  if node and node.absolute_path then
    M.toggle(node.absolute_path)
  end
end

function M.clear()
  M.a, M.b = nil, nil
  M.redraw()
  vim.notify("Diff A/B marks cleared")
end

---Diff the two marked paths; folders use the recursive folder diff, files a
---single file diff.
function M.diff()
  if not (M.a and M.b) then
    vim.notify("Mark two paths with b first (A: " .. short(M.a) .. ", B: " .. short(M.b) .. ")", vim.log.levels.WARN)
    return
  end

  local a_stat, b_stat = vim.uv.fs_stat(M.a), vim.uv.fs_stat(M.b)
  if not a_stat or not b_stat then
    vim.notify("A marked path no longer exists", vim.log.levels.ERROR)
    return
  end

  local a_dir, b_dir = a_stat.type == "directory", b_stat.type == "directory"
  if a_dir ~= b_dir then
    vim.notify("Mark two folders or two files, not one of each", vim.log.levels.WARN)
    return
  end

  if a_dir then
    -- File list + live preview (DiffBandit's review panel / open_queue).
    local ok, err = require("utils.diffbandit_dirqueue").open(M.a, M.b)
    if not ok and err then
      vim.notify("DiffBandit: " .. tostring(err), vim.log.levels.WARN)
    end
    return
  end
  -- Editable detail session: edit the B file and apply hunks with
  -- <leader>dg / <leader>dp (utils.diffbandit_detail).
  local ok, err = pcall(require("utils.diffbandit_detail").open_pair, M.a, M.b)
  if not ok then
    vim.notify("DiffBandit: " .. tostring(err), vim.log.levels.ERROR)
  end
end

return M
