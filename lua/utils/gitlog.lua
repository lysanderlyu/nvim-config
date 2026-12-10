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

---Scope for the whole repository containing `path` (or the cwd): no
---pathspec, so the log lists every commit in the repo.
---@param path string|nil
---@return GitLogScope|nil
function M.repo_scope(path)
  local git_util = require("utils.git")
  local start = (path and path ~= "") and path or (vim.uv and vim.uv.cwd() or vim.fn.getcwd())
  local repo = git_util.nearest({ start = start })
  if not repo then
    return nil
  end
  return {
    root = repo.root,
    gitdir = git_util.fugitive_dir(repo),
    is_dir = true,
    rel = ".",
    pathspec = {},
  }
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

local REVIEW_HELP_OLD = "<CR> focus diff  ]f/[f files  ]c/[c hunks  q close"
local REVIEW_HELP_NEW = "<CR> focus diff  C file list  ]f/[f files  ]c/[c hunks  q close"

---@param details table|nil
local function patch_review_help(details)
  if type(details) ~= "table" then
    return
  end
  local help = details.help
  if type(help) ~= "string" or help == "" then
    return
  end
  if help == REVIEW_HELP_OLD then
    details.help = REVIEW_HELP_NEW
  elseif not help:find("C file list", 1, true) then
    details.help = help .. "  C file list"
  end
end

---DiffBandit's review hint omits its own focus_panel key (C), which leaves
---you in the diff after <CR> with no visible way back to the file list. Add
---the key to the hint and re-render the panel.
---@param session table
function M.add_review_hint(session)
  if not (session and session.panel_details) then
    return
  end
  patch_review_help(session.panel_details)
  if session.panel and session.panel.details and session.panel.details ~= session.panel_details then
    patch_review_help(session.panel.details)
  end
  if session.panel and session.panel.commit_buf and vim.api.nvim_buf_is_valid(session.panel.commit_buf) then
    local ok, panel_mod = pcall(require, "diffbandit.panel")
    if ok and type(panel_mod.render_commit) == "function" then
      pcall(panel_mod.render_commit, session)
    end
  end
end

---DiffBandit binds toggle-stage to <Space> with nowait even in read-only
---review sessions. There the action is useless and it swallows the leader
---(<Space> here), so give the session a private config without that key and
---rebuild the mappings.
---@param session table
function M.free_review_stage_key(session)
  if not (session and session.config) then
    return
  end
  local old = session.config
  local old_panel = ((old.git or {}).panel or {}).keys or {}
  local old_panel_stage = old_panel.toggle_stage

  -- Session.start keeps the shared state._config; copy before changing.
  local config = vim.deepcopy(old)
  config.actions = config.actions or {}
  config.actions.keys = config.actions.keys or {}
  config.actions.keys.toggle_stage = false
  config.git = config.git or {}
  config.git.panel = config.git.panel or {}
  config.git.panel.keys = config.git.panel.keys or {}
  config.git.panel.keys.toggle_stage = false
  session.config = config

  -- Diff-buffer maps are tracked by the session, so clearing and re-running
  -- setup drops the stage key (and keeps everything else).
  if type(session.clear_keymaps) == "function" then
    session:clear_keymaps()
  end
  if type(session.setup_keymaps) == "function" then
    session:setup_keymaps()
  end

  -- The file list's maps live outside the session's tracked keymaps.
  local nav_buf = session.panel and session.panel.nav_buf
  if nav_buf and vim.api.nvim_buf_is_valid(nav_buf) then
    if old_panel_stage and old_panel_stage ~= "" then
      pcall(vim.keymap.del, "n", old_panel_stage, { buffer = nav_buf })
    end
    local ok, panel_mod = pcall(require, "diffbandit.panel")
    if ok and type(panel_mod.setup_keymaps) == "function" then
      pcall(panel_mod.setup_keymaps, session)
    end
  end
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
