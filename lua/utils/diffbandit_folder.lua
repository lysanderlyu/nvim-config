-- "Folder view" for a Git diff: materialize HEAD's version of a folder in a
-- temp dir, then let DiffBanditFolderDiff compare that snapshot (left) with the
-- working folder (right). Left rows are the last commit's files, right rows are
-- the current versions, and changed rows are flagged in the gutter.
local M = {}

local uv = vim.uv or vim.loop

---Run git in `root`; nil on non-zero exit.
---@param root string
---@param args string[]
---@return string|nil
local function git_capture(root, args)
  local cmd = { "git", "-c", "core.quotepath=false", "-C", root }
  vim.list_extend(cmd, args)
  local out = vim.system(cmd, { text = true }):wait()
  if out.code ~= 0 then
    return nil
  end
  return out.stdout
end

---Anchored Lua patterns for paths the folder scan should skip: `.git` and
---everything Git ignores, so build artifacts and vendor dirs don't show up as
---right-side-only additions.
---@param root string repo root
---@param rel string repo-relative folder, or "." for the root
---@return string[]
local function ignore_patterns(root, rel)
  local patterns = { "^%.git$" }
  local args = {
    "ls-files",
    "--others",
    "--ignored",
    "--exclude-standard",
    "--directory",
    "--no-empty-directory",
    "-z",
  }
  if rel ~= "." then
    vim.list_extend(args, { "--", rel })
  end

  local prefix = rel == "." and "" or (rel .. "/")
  for _, path in ipairs(vim.split(git_capture(root, args) or "", "\0", { trimempty = true })) do
    if prefix ~= "" then
      if not vim.startswith(path, prefix) then
        goto continue
      end
      path = path:sub(#prefix + 1)
    end
    if path ~= "" then
      local is_dir = path:sub(-1) == "/"
      path = path:gsub("/+$", "")
      local escaped = vim.pesc(path)
      patterns[#patterns + 1] = "^" .. escaped .. "$"
      if is_dir then
        patterns[#patterns + 1] = "^" .. escaped .. "/"
      end
    end
    ::continue::
  end
  return patterns
end

---Extract HEAD's copy of `rel` into `dest`. Returns false when `rel` does not
---exist in HEAD (new folder), leaving `dest` empty.
---@param root string
---@param rel string
---@param dest string
---@return boolean
local function snapshot_head(root, rel, dest)
  local spec = rel == "." and "HEAD" or ("HEAD:" .. rel)
  local archive = dest .. ".tar"
  local packed = vim.system({
    "git",
    "-C",
    root,
    "archive",
    "--format=tar",
    "-o",
    archive,
    spec,
  }, { text = true }):wait()
  if packed.code ~= 0 then
    pcall(vim.fn.delete, archive)
    return false
  end
  local unpacked = vim.system({ "tar", "-xf", archive, "-C", dest }, { text = true }):wait()
  pcall(vim.fn.delete, archive)
  return unpacked.code == 0
end

---Keep the three folder panes on the same rows. Folder sessions render one row
---sequence into left/gutter/right buffers, so native `scrollbind` can sync the
---views (and `cursorbind` the two focusable panes) for wheel and j/k scrolling.
---The plugin's render only restores the source windows' cursor, so the gutter
---is realigned to the left pane after every render (refresh/filter/fold).
---@param session table Folder session returned by diffbandit.folder_diff
function M.bind_panes(session)
  if not session or session.disposed or session._panes_bound then
    return
  end
  session._panes_bound = true
  for _, win in ipairs({ session.left_win, session.right_win }) do
    if win and vim.api.nvim_win_is_valid(win) then
      vim.wo[win].scrollbind = true
      vim.wo[win].cursorbind = true
    end
  end
  if session.gutter_win and vim.api.nvim_win_is_valid(session.gutter_win) then
    vim.wo[session.gutter_win].scrollbind = true
  end

  -- A file diff opened from the folder starts its tab by splitting a bound
  -- pane, so its windows inherit scrollbind/cursorbind. File diffs keep
  -- DiffBandit's independent-pane scrolling: clear the inherited options.
  local open_file_diff = session.open_file_diff
  if type(open_file_diff) == "function" then
    session.open_file_diff = function(self, row, context, ...)
      local child, err = open_file_diff(self, row, context, ...)
      if child and child.tabpage and vim.api.nvim_tabpage_is_valid(child.tabpage) then
        for _, win in ipairs(vim.api.nvim_tabpage_list_wins(child.tabpage)) do
          vim.wo[win].scrollbind = false
          vim.wo[win].cursorbind = false
        end
      end
      return child, err
    end
  end

  local render = session.render
  session.render = function(self, ...)
    render(self, ...)
    if self.disposed
        or not (self.left_win and vim.api.nvim_win_is_valid(self.left_win))
        or not (self.gutter_win and vim.api.nvim_win_is_valid(self.gutter_win)) then
      return
    end
    local ok, view = pcall(vim.api.nvim_win_call, self.left_win, vim.fn.winsaveview)
    if not ok or not view then
      return
    end
    local max_line = vim.api.nvim_buf_line_count(self.gutter_buf)
    local topline = math.max(1, math.min(view.topline or 1, max_line))
    pcall(vim.api.nvim_win_call, self.gutter_win, function()
      vim.api.nvim_win_set_cursor(0, { topline, 0 })
      vim.cmd("normal! zt")
    end)
  end
end

---Open DiffBanditFolderDiff for one folder: HEAD snapshot on the left, working
---tree on the right.
---@param root string repo root (normalized)
---@param rel string repo-relative folder, or "." for the root
---@return boolean ok
---@return string? err
function M.open(root, rel)
  -- Trigger lazy.nvim's module loader before touching its internal modules.
  local diffbandit = require("diffbandit")

  -- A clean folder would only render identical trees.
  if (git_capture(root, { "status", "--porcelain", "-z", "--", rel }) or "") == "" then
    return false, "No changes found"
  end

  local dest = uv.fs_mkdtemp(uv.os_tmpdir() .. "/diffbandit-head-XXXXXX")
  if not dest then
    return false, "DiffBandit: could not create a temp folder"
  end
  snapshot_head(root, rel, dest)

  local right = rel == "." and root or (root .. "/" .. rel)

  -- DiffBanditFolder has no per-call ignore list in v0.3.0. Swap in a config
  -- carrying our exclusions just for this session; Folder.start keeps the
  -- object, so later refreshes (R) still skip ignored paths.
  local state = require("diffbandit.state")
  local previous = state._config
  local config = vim.deepcopy(previous)
  config.folder = config.folder or {}
  config.folder.filters = config.folder.filters or {}
  config.folder.filters.exclude = vim.list_extend(
    vim.deepcopy(config.folder.filters.exclude or {}),
    ignore_patterns(root, rel)
  )
  state._config = config
  local opened, session, err = pcall(diffbandit.folder_diff, dest, right)
  state._config = previous

  if not opened then
    pcall(vim.fn.delete, dest, "rf")
    return false, tostring(session)
  end
  if not session then
    pcall(vim.fn.delete, dest, "rf")
    return false, err or "DiffBandit: no folder diff"
  end

  M.bind_panes(session)

  local cleaned = false
  local dispose = session.dispose
  session.dispose = function(self, ...)
    local was_disposed = self.disposed
    dispose(self, ...)
    if not was_disposed and not cleaned then
      cleaned = true
      vim.schedule(function()
        pcall(vim.fn.delete, dest, "rf")
      end)
    end
  end

  return true
end

return M
