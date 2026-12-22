-- Folder view for a Git diff: materialize HEAD's version of a folder in a temp
-- dir, then let DiffBandit's folder comparison render that snapshot (left)
-- against the working folder (right). Opened from nvim-tree's `gd` on a
-- directory; the changed-files commit panel (`<leader>gS`) uses DiffBandit's
-- own git_panel instead.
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
  -- Default folder view to changed rows only (plugin default is "all").
  if session.filter == "all" and type(session.set_filter) == "function" then
    session:set_filter("differences")
  end
  for _, win in ipairs({ session.left_win, session.right_win }) do
    if win and vim.api.nvim_win_is_valid(win) then
      vim.wo[win].scrollbind = true
      vim.wo[win].cursorbind = true
    end
  end
  if session.gutter_win and vim.api.nvim_win_is_valid(session.gutter_win) then
    vim.wo[session.gutter_win].scrollbind = true
  end

  -- File rows open an editable detail when the file exists on both sides.
  -- Must run before the scrollbind wrapper below captures the opener.
  require("utils.diffbandit_detail").attach_folder(session)

  -- <C-CR> opens the row under the cursor with Neovim's built-in diff;
  -- <CR> keeps opening the DiffBandit detail. A missing side (added/deleted
  -- file) is shown as an empty buffer by utils.diffbandit_native.
  local function open_row_native()
    local row = session:row_under_cursor()
    if not row then
      return
    end
    if row.kind == "directory" then
      session:toggle_expand(row)
      return
    end
    local left_path = row.left and row.left.path or nil
    local right_path = row.right and row.right.path or nil
    -- Git overview rows live in two temp trees; open the real worktree file
    -- on the right so :w edits the file, not the snapshot copy.
    if session._git_root and row.rel then
      right_path = vim.fs.normalize(session._git_root .. "/" .. row.rel)
    end
    if not (left_path or right_path) then
      vim.notify("DiffBandit: this row has no file to diff", vim.log.levels.INFO)
      return
    end
    require("utils.diffbandit_native").open_paths(left_path, right_path)
  end
  for _, buf in ipairs({ session.left_buf, session.right_buf }) do
    if buf and vim.api.nvim_buf_is_valid(buf) then
      vim.keymap.set("n", "<C-CR>", open_row_native, {
        buffer = buf,
        silent = true,
        nowait = true,
        desc = "DiffBandit folder: open row in Neovim diff",
      })
    end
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

---The DiffBandit session in the current tab, if DiffBandit is loaded.
---@return table|nil
function M.current_session()
  local state = package.loaded["diffbandit.state"]
  local session = state and state.sessions[vim.api.nvim_get_current_tabpage()]
  if session and not session.disposed then
    return session
  end
end

---`x` in the git panel's file list: `git checkout -- <file>` for the selected
---file (same as nvim-tree's `<C-g>x`: discards its unstaged changes, restores a
---deleted file). Unlike `a`'s "Discard unstaged changes" action this also
---works when the file has staged changes; the plugin's action skips those.
---@param session table git_panel session
local function bind_checkout_key(session)
  local panel = session.panel
  if not (panel and panel.nav_buf and vim.api.nvim_buf_is_valid(panel.nav_buf)) then
    return
  end
  local function checkout()
    if not (panel.nav_win and vim.api.nvim_win_is_valid(panel.nav_win)) then
      return
    end
    local row_index = vim.api.nvim_win_get_cursor(panel.nav_win)[1]
    local row = (panel.rows or {})[row_index]
    if not (row and row.type == "file" and row.entry) then
      vim.notify("DiffBandit: no file selected", vim.log.levels.INFO)
      return
    end
    local entry = row.entry
    local queue = session.file_queue or {}
    if not queue.root then
      return
    end
    if entry.untracked then
      vim.notify(
        "DiffBandit: " .. tostring(entry.path) .. " is untracked; press a to delete or ignore it",
        vim.log.levels.INFO
      )
      return
    end
    local rel = entry.path
    -- A staged-only change has nothing in the worktree to restore.
    local diff = vim.system({ "git", "-C", queue.root, "diff", "--quiet", "--", rel }, { text = true }):wait()
    if diff.code == 0 then
      vim.notify(
        "DiffBandit: no unstaged changes in " .. tostring(rel) .. " (press <Tab> to unstage it)",
        vim.log.levels.INFO
      )
      return
    end
    local answer = vim.fn.confirm(
      "DiffBandit: checkout " .. tostring(rel) .. "? Discards its unstaged changes.",
      "&Yes\n&No",
      2
    )
    if answer ~= 1 then
      return
    end
    local out = vim.system({ "git", "-C", queue.root, "checkout", "--", rel }, { text = true }):wait()
    if out.code ~= 0 then
      local msg = vim.trim((out.stderr or ""):gsub("%s+", " "))
      vim.notify("DiffBandit: git checkout failed: " .. msg, vim.log.levels.ERROR)
      return
    end
    vim.notify("DiffBandit: checked out " .. tostring(rel), vim.log.levels.INFO)
    pcall(vim.cmd, "silent! checktime")
    if type(session.refresh_git_queue) == "function" then
      pcall(session.refresh_git_queue, session, rel, {
        fallback_index = row_index,
        preserve_panel_selection = row_index,
      })
    end
  end
  -- Not session:set_buffer_keymap: a preview switch / refresh goes through
  -- Session:replace_sources, whose clear_keymaps() would drop the mapping.
  -- The nav buffer is deleted with the session (panel.delete_buffers), so a
  -- plain buffer-local map goes away with it.
  vim.keymap.set("n", "x", checkout, {
    buffer = panel.nav_buf,
    silent = true,
    nowait = true,
    desc = "DiffBandit: checkout (discard unstaged changes) selected file",
  })
end

---Open the Git changes for the nearest repo of the current buffer in DiffBandit's
---commit panel: a left file list (staged/unstaged markers) and the selected
---file's diff on the right, moved with j/k. HEAD is the left side and the
---editable working-tree file is the right side; staging, hunk actions (>> / <<
---and <leader>dg / <leader>dp) and :w all work in the panel and diff.
---@param opts? { start?: string, rel?: string } `start` resolves the repo
---  (e.g. an nvim-tree node) instead of the current buffer; `rel` limits the
---  panel to one repo-relative folder.
---@return boolean ok
---@return string? err
function M.open_git(opts)
  opts = opts or {}
  local info = require("utils.git").nearest({
    start = opts.start,
    silent = opts.start ~= nil,
  })
  if not info then
    return false, opts.start and "Not inside a git repo" or nil
  end
  local root = vim.fs.normalize(info.root)
  local rel = opts.rel or "."
  local pathspecs = (rel ~= "." and rel ~= "") and { rel } or nil

  local ok, session, err = pcall(require("diffbandit").git_panel, {
    root = root,
    mode = "all", -- HEAD vs the working tree, like the old folder overview
    base = "HEAD",
    pathspecs = pathspecs,
  })
  if not ok then
    return false, tostring(session)
  end
  if not session then
    return false, err or "No changes found"
  end

  if session.tabpage and vim.api.nvim_tabpage_is_valid(session.tabpage) then
    pcall(vim.api.nvim_tabpage_set_var, session.tabpage, "diffbandit_no_outline", true)
  end
  -- git_panel is not wrapped by lua/plugins/diffbandit.lua, so bind the
  -- <leader>dg / <leader>dp hunk aliases here.
  local ok_detail, detail = pcall(require, "utils.diffbandit_detail")
  if ok_detail and type(detail) == "table" then
    detail.attach_git_keys(session)
  end
  bind_checkout_key(session)
  return true
end

---Toggle the Git overview: close the DiffBandit view in the current tab, or
---open the nearest repo's overview.
---@param opts? { start?: string, rel?: string } forwarded to open_git
---@return boolean ok
---@return string? err
function M.toggle_git(opts)
  local session = M.current_session()
  if session then
    session:close()
    return true
  end
  return M.open_git(opts)
end

return M
