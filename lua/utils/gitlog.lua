-- Shared DiffBandit log helpers: resolve a file/dir to a git scope and open
-- the log browser with the same Aerial handling for nvim-tree and global
-- mappings.
local M = {}

---@class GitLogScope
---@field root string
---@field gitdir string
---@field is_dir boolean
---@field rel string
---@field pathspec string[]

---Resolve a file or directory to its nearest git repo scope. Files use their
---historical names so the log follows renames without `--follow`; untracked
---files (and paths outside a repo) yield nil.
---@param path string
---@param opts? { is_dir?: boolean }
---@return GitLogScope|nil
function M.scope_for_path(path, opts)
  opts = opts or {}
  if not path or path == "" then
    return nil
  end

  local git_util = require("utils.git")
  -- Follow soft links so a linked file/dir uses the target's git repo.
  local real = git_util.realpath(path) or path
  local is_dir = opts.is_dir or vim.fn.isdirectory(real) == 1
  local base = is_dir and real or vim.fn.fnamemodify(real, ":h")

  -- Walk upward from this path and choose the nearest enclosing repo.
  local repo = git_util.nearest({ start = real })
  if not repo then
    return nil
  end
  -- fugitive_dir, not repo.gitdir: an external git dir (--separate-git-dir)
  -- has no core.worktree, so a URL built from it makes fugitive bail.
  local gitdir = git_util.fugitive_dir(repo)

  -- Let git report the repo-relative location: --show-toplevel is
  -- symlink-resolved, so comparing it against the path fails whenever any
  -- component is a symlink.
  local prefix_out = vim.fn.systemlist({
    "git", "-C", base, "rev-parse", "--show-prefix",
  })
  local prefix = (vim.v.shell_error == 0 and prefix_out[1]) or ""

  local rel
  if is_dir then
    rel = prefix ~= "" and (prefix:gsub("/$", "")) or "."
  else
    rel = git_util.relpath(repo, real)
    if not rel or rel == "" then
      vim.notify("File is not tracked by Git", vim.log.levels.ERROR)
      return nil
    end
  end

  return {
    root = repo.root,
    gitdir = gitdir,
    is_dir = is_dir,
    rel = rel,
    -- Historical names so the log lists — and the preview diffs — this file
    -- across renames, without `--follow` (see utils.git.history_pathspec).
    -- Dirs have no single name to follow.
    pathspec = is_dir and { rel } or git_util.history_pathspec(repo, rel),
  }
end

---Largest non-sidebar window in the current tab. DiffBanditGitLog splits the
---current window, so avoid splitting the tree or the outline.
---@return integer
function M.main_win()
  local current = vim.api.nvim_get_current_win()
  local best, best_area
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    local cfg = vim.api.nvim_win_get_config(win)
    local ft = vim.bo[vim.api.nvim_win_get_buf(win)].filetype
    if cfg.relative == "" and ft ~= "NvimTree" and ft ~= "aerial" then
      local area = vim.api.nvim_win_get_width(win) * vim.api.nvim_win_get_height(win)
      if not best_area or area > best_area then
        best, best_area = win, area
      end
    end
  end
  return best or current
end

---Path of the file being edited, even when the current window is a sidebar or
---the Aerial outline (whose buffers are unnamed/nofile): in that case use the
---main window's buffer instead.
---@return string|nil
function M.current_file_path()
  local buf = vim.api.nvim_get_current_buf()
  local name = vim.api.nvim_buf_get_name(buf)
  if name ~= "" and vim.bo[buf].buftype == "" then
    return name
  end
  local win = M.main_win()
  if win ~= vim.api.nvim_get_current_win() and vim.api.nvim_win_is_valid(win) then
    local main_buf = vim.api.nvim_win_get_buf(win)
    local main_name = vim.api.nvim_buf_get_name(main_buf)
    if main_name ~= "" and vim.bo[main_buf].buftype == "" then
      return main_name
    end
  end
  return name ~= "" and name or nil
end

---Open DiffBandit's log browser for `scope` (pathspec-filtered). Hides Aerial
---while the log — or a review opened from it — is shown, and restores it when
---the log window closes.
---@param scope GitLogScope|nil
---@return table|nil browser
function M.open_diffbandit(scope)
  if not scope then
    return nil
  end
  local aerial = package.loaded["aerial"]
  local aerial_was_open = aerial ~= nil and aerial.is_open()
  if aerial_was_open then
    pcall(aerial.close)
  end
  local log_tab = vim.api.nvim_get_current_tabpage()
  local function open()
    return require("diffbandit").git_log({
      root = scope.root,
      pathspecs = scope.pathspec,
    })
  end
  local ok, browser, err = pcall(vim.api.nvim_win_call, M.main_win(), open)
  if not ok or not browser then
    if aerial_was_open then
      pcall(aerial.open)
    end
    local msg = ok and (err or "could not open the log") or browser
    vim.notify("DiffBandit: " .. tostring(msg), vim.log.levels.ERROR)
    return nil
  end
  if browser.win and vim.api.nvim_win_is_valid(browser.win) then
    -- nvim_win_call restores the previous window on return; focus the log.
    vim.api.nvim_set_current_win(browser.win)
  end
  if aerial_was_open and browser.win then
    vim.api.nvim_create_autocmd("WinClosed", {
      pattern = tostring(browser.win),
      once = true,
      desc = "Restore Aerial after the DiffBandit log closes",
      callback = function()
        vim.schedule(function()
          if not vim.api.nvim_tabpage_is_valid(log_tab) then
            return
          end
          if vim.api.nvim_get_current_tabpage() ~= log_tab then
            return
          end
          if not aerial.is_open() then
            pcall(aerial.open)
          end
        end)
      end,
    })
  end
  return browser
end

return M
