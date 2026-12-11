local M = {}

-----------------------------------------------------------
-- The real file windows in the current tab, ordered
-- left-to-right / top-to-bottom. Matches <leader>;d.
-----------------------------------------------------------
function M.two_file_windows()
  local wins = {}
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    local cfg = vim.api.nvim_win_get_config(win)
    local buf = vim.api.nvim_win_get_buf(win)
    local name = vim.api.nvim_buf_get_name(buf)
    if cfg.relative == ""
        and vim.bo[buf].buftype == ""
        and name ~= ""
        and vim.fn.isdirectory(name) == 0 then
      wins[#wins + 1] = { win = win, pos = vim.api.nvim_win_get_position(win) }
    end
  end
  table.sort(wins, function(a, b)
    if a.pos[1] ~= b.pos[1] then
      return a.pos[1] < b.pos[1]
    end
    return a.pos[2] < b.pos[2]
  end)
  local result = {}
  for _, entry in ipairs(wins) do
    result[#result + 1] = entry.win
  end
  return result
end

-----------------------------------------------------------
-- Enable Neovim's built-in diff (:diffthis) for exactly two
-- file windows. :diffthis also sets scrollbind/cursorbind.
-----------------------------------------------------------
function M.DiffTwoWindows()
  local wins = M.two_file_windows()
  if #wins ~= 2 then
    vim.notify("Exactly two file windows must be open in this tab", vim.log.levels.WARN)
    return
  end

  for _, win in ipairs(wins) do
    vim.api.nvim_win_call(win, function()
      vim.cmd("diffthis")
    end)
  end

  vim.notify("Diff mode enabled for this tab ✔", vim.log.levels.INFO)
end

-----------------------------------------------------------
-- Cancel diff mode for all windows
-----------------------------------------------------------
function M.CancelDiff()
  vim.cmd("diffoff!")
end

-----------------------------------------------------------
-- Keymaps. <leader>;D is bound to DiffBandit in configs/keymaps.lua.
-----------------------------------------------------------
vim.keymap.set("n", "<leader>;d", M.DiffTwoWindows, { desc = "Neovim diff: diff the two file windows" })
vim.keymap.set("n", "<leader>;C", M.CancelDiff, { desc = "Neovim diff: cancel diff mode" })

return M
