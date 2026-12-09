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

  -- File rows open an editable detail when the file exists on both sides.
  -- Must run before the scrollbind wrapper below captures the opener.
  require("utils.diffbandit_detail").attach_folder(session)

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

---Run git in `root` and return stdout; nil + stderr on failure.
---@param root string
---@param args string[]
---@return string|nil
---@return string|nil
local function git_text(root, args)
  local cmd = { "git", "-c", "core.quotepath=false", "-C", root }
  vim.list_extend(cmd, args)
  local out = vim.system(cmd, { text = true }):wait()
  if out.code ~= 0 then
    local msg = (out.stderr or ""):gsub("%s+$", "")
    return nil, msg ~= "" and msg or ("git exited with code " .. tostring(out.code))
  end
  return out.stdout
end

---HEAD's copy of `rel` as raw bytes (no smudge/eol conversion).
---@param root string
---@param rel string
---@return string|nil data
---@return string|nil err
local function head_blob(root, rel)
  local out = vim.system({
    "git",
    "-c",
    "core.quotepath=false",
    "-C",
    root,
    "cat-file",
    "blob",
    "HEAD:" .. rel,
  }):wait()
  if out.code ~= 0 then
    return nil, (out.stderr or ""):gsub("%s+$", "")
  end
  return out.stdout
end

---Paths git treats as text, so the index/worktree comparison normalizes CRLF
---to LF. Mirrors what `git diff` does to the working-tree side.
---@param root string
---@param rels string[]
---@return table<string, boolean>
local function text_attrs(root, rels)
  local is_text = {}
  for i = 1, #rels, 256 do
    local batch = vim.list_slice(rels, i, math.min(i + 255, #rels))
    local out = git_text(root, vim.list_extend({ "check-attr", "-z", "text", "eol", "--" }, batch))
    if not out then
      break
    end
    local attrs, fields = {}, vim.split(out, "\0", { trimempty = true })
    local j = 1
    while j + 2 <= #fields do
      local path, attr, value = fields[j], fields[j + 1], fields[j + 2]
      j = j + 3
      attrs[path] = attrs[path] or {}
      attrs[path][attr] = value
      if attrs[path].text ~= nil and attrs[path].eol ~= nil then
        local text, eol = attrs[path].text, attrs[path].eol
        if text == "set" or text == "auto" then
          is_text[path] = true
        elseif text == "unset" then
          is_text[path] = false
        else
          is_text[path] = eol ~= "unspecified"
        end
      end
    end
  end
  return is_text
end

---Apply git's working-tree "clean" conversion (CRLF -> LF) for text paths, so
---a raw HEAD blob and the cleaned worktree match git's own diff view.
---@param data string
---@param is_text boolean
---@return string
local function clean_worktree(data, is_text)
  if not is_text or data:find("\0", 1, true) then
    return data
  end
  return (data:gsub("\r\n", "\n"))
end

---@param path string
---@return string|nil data
local function read_bytes(path)
  local fd = uv.fs_open(path, "r", 420)
  if not fd then
    return nil
  end
  local stat = uv.fs_fstat(fd)
  local data = stat and uv.fs_read(fd, stat.size, 0) or nil
  uv.fs_close(fd)
  return data
end

---@param path string
---@param data string
---@return boolean ok
---@return string|nil err
local function write_bytes(path, data)
  vim.fn.mkdir(vim.fn.fnamemodify(path, ":h"), "p")
  local fd, err = uv.fs_open(path, "w", 420)
  if not fd then
    return false, tostring(err)
  end
  local written, write_err = uv.fs_write(fd, data, 0)
  uv.fs_close(fd)
  if not written then
    return false, tostring(write_err)
  end
  return true
end

---HEAD-vs-worktree changes as folder rows: regular files and symlinks only.
---Submodule gitlinks are skipped — there is no file content to compare.
---@param root string
---@return { rel: string, from: string?, left: boolean, right: boolean }[]|nil
---@return string|nil
local function changed_paths(root)
  local raw, err = git_text(root, { "diff", "--raw", "-z", "-M", "--no-ext-diff", "HEAD" })
  if not raw then
    return nil, err
  end

  local entries, seen = {}, {}
  local function add(entry)
    if not seen[entry.rel] then
      seen[entry.rel] = true
      entries[#entries + 1] = entry
    end
  end

  local fields = vim.split(raw, "\0", { trimempty = true })
  local i = 1
  while i <= #fields do
    local header = fields[i]
    local old_mode, new_mode = header:match("^:(%d+) (%d+)")
    local status = header:match("(%u)%d*$")
    if not old_mode or not status then
      break
    end

    local gitlink = old_mode == "160000" or new_mode == "160000"
    if status == "R" or status == "C" then
      local from, rel = fields[i + 1], fields[i + 2]
      i = i + 3
      if from and rel and not gitlink then
        add({ rel = rel, from = from, left = true, right = new_mode ~= "000000" })
      end
    else
      local rel = fields[i + 1]
      i = i + 2
      if rel and not gitlink then
        add({ rel = rel, from = rel, left = status ~= "A", right = status ~= "D" })
      end
    end
  end

  local untracked, untracked_err = git_text(root, { "ls-files", "--others", "--exclude-standard", "-z" })
  if not untracked then
    return nil, untracked_err
  end
  for _, rel in ipairs(vim.split(untracked, "\0", { trimempty = true })) do
    add({ rel = rel, left = false, right = true })
  end

  return entries
end

---Materialize only the changed paths into two temp trees: HEAD's versions on
---the left, working-tree versions on the right. Comparing the two trees gives
---a folder overview of just the changes — no whole-repo HEAD snapshot and no
---digest scan of unchanged files.
---@param root string
---@return string|nil left
---@return string|nil right
---@return (fun())|nil cleanup
---@return string|nil err
function M.git_overview_trees(root)
  local changes, err = changed_paths(root)
  if not changes then
    return nil, nil, nil, err
  end
  if #changes == 0 then
    return nil, nil, nil, "No changes found"
  end

  local left = uv.fs_mkdtemp(uv.os_tmpdir() .. "/diffbandit-head-XXXXXX")
  local right = uv.fs_mkdtemp(uv.os_tmpdir() .. "/diffbandit-work-XXXXXX")
  local function cleanup()
    if left then
      pcall(vim.fn.delete, left, "rf")
    end
    if right then
      pcall(vim.fn.delete, right, "rf")
    end
  end
  if not left or not right then
    cleanup()
    return nil, nil, nil, "DiffBandit: could not create a temp folder"
  end

  local rels = {}
  for _, change in ipairs(changes) do
    rels[#rels + 1] = change.rel
  end
  local text = text_attrs(root, rels)

  for _, change in ipairs(changes) do
    if change.left then
      local data, read_err = head_blob(root, change.from or change.rel)
      if not data then
        cleanup()
        return nil, nil, nil, string.format(
          "DiffBandit: cannot read HEAD:%s (%s)",
          change.from or change.rel,
          read_err or "error"
        )
      end
      local ok_write, write_err = write_bytes(left .. "/" .. change.rel, data)
      if not ok_write then
        cleanup()
        return nil, nil, nil, write_err
      end
    end

    if change.right then
      local abs = root .. "/" .. change.rel
      local stat = uv.fs_lstat(abs)
      local data
      if stat and stat.type == "link" then
        -- Store the link target as text, matching the HEAD blob's shape.
        data = uv.fs_readlink(abs)
      elseif stat and stat.type == "file" then
        -- Prefer a loaded, modified buffer so unsaved edits show up.
        local bufnr = vim.fn.bufnr(abs)
        if bufnr ~= -1 and vim.api.nvim_buf_is_loaded(bufnr) and vim.bo[bufnr].modified then
          data = table.concat(vim.api.nvim_buf_get_lines(bufnr, 0, -1, false), "\n")
          if vim.bo[bufnr].endofline then
            data = data .. "\n"
          end
        else
          data = read_bytes(abs)
        end
      end
      if not data then
        cleanup()
        return nil, nil, nil, string.format("DiffBandit: cannot read working file %s", change.rel)
      end
      data = clean_worktree(data, text[change.rel])
      local ok_write, write_err = write_bytes(right .. "/" .. change.rel, data)
      if not ok_write then
        cleanup()
        return nil, nil, nil, write_err
      end
    end
  end

  return left, right, cleanup
end

---Open one overview row in DiffBandit's own git file view: HEAD on the left,
---the editable working-tree file on the right. Hunk actions write the real
---worktree, and `<<` / `<Tab>` write the index, so the file can be resolved
---without leaving the view.
---@param root string repo root
---@param folder_session table owning DiffBandit folder session
---@param row table DiffBandit folder row
---@return table|nil session
local function open_diffbandit_file_diff(root, folder_session, row)
  local rel = row.rel
  local abs_path = vim.fs.normalize(root .. "/" .. rel)

  -- <Space> is the leader. DiffBandit binds toggle-stage to <Space> with
  -- nowait, which would swallow <leader>dg / <leader>dp, so move that action
  -- to <Tab> for this view (the folder view already moves its <Space> key).
  -- The session keeps this config object, so refreshes keep the new key.
  local state = require("diffbandit.state")
  local previous_config = state._config
  local config = vim.deepcopy(previous_config)
  config.actions = config.actions or {}
  config.actions.keys = config.actions.keys or {}
  config.actions.keys.toggle_stage = "<Tab>"
  state._config = config
  local opened, session, err = pcall(require("diffbandit").git_file, abs_path, {
    root = root,
    mode = "all", -- HEAD vs working tree (same sides as the overview)
    base = "HEAD",
  })
  state._config = previous_config
  if not opened then
    vim.notify("DiffBandit: " .. tostring(session), vim.log.levels.WARN)
    return nil
  end
  if not session then
    vim.notify("DiffBandit: " .. tostring(err), vim.log.levels.WARN)
    return nil
  end
  -- The right pane is a real file buffer, which would make Aerial auto-open
  -- its outline and split DiffBandit's curated layout. Mark the tab so the
  -- outline stays out of this view (a manual <leader>ao still works).
  pcall(vim.api.nvim_tabpage_set_var, session.tabpage, "diffbandit_file_detail", true)

  -- Hunk actions write the worktree file directly, so mirror the result into
  -- the overview's snapshot and re-render it; otherwise the folder keeps the
  -- markers from when it was opened.
  local function sync_overview()
    if not (folder_session and not folder_session.disposed and folder_session.right_root) then
      return
    end
    local dest = folder_session.right_root .. "/" .. rel
    local stat = uv.fs_lstat(abs_path)
    if not stat then
      pcall(vim.fn.delete, dest)
    elseif stat.type == "link" then
      write_bytes(dest, uv.fs_readlink(abs_path) or "")
    else
      local data = read_bytes(abs_path)
      if data then
        -- Same normalization the initial snapshot used (CRLF -> LF for paths
        -- git treats as text), so the overview keeps marking rows correctly.
        data = clean_worktree(data, text_attrs(root, { rel })[rel])
        write_bytes(dest, data)
      end
    end
    pcall(function()
      folder_session:refresh()
    end)
  end

  for _, method in ipairs({
    "apply_left_hunk",
    "apply_right_hunk",
    "toggle_stage_hunk",
    "stage_hunk",
    "unstage_hunk",
    "discard_hunk",
    "undo_action",
  }) do
    local original = session[method]
    if type(original) == "function" then
      session[method] = function(self, ...)
        local result = original(self, ...)
        sync_overview()
        return result
      end
    end
  end

  -- DiffBandit renders its panes itself, so `:diffget` / `:diffput` cannot run
  -- here. Map the same keys to the direction-aware hunk action instead:
  -- get = other side -> focused side, put = focused side -> other side.
  local function focused_side()
    local buf = vim.api.nvim_get_current_buf()
    if buf == session.right_buf then
      return "right"
    elseif buf == session.left_buf then
      return "left"
    end
  end
  local function get_hunk()
    local side = focused_side()
    if side == "right" then
      session:apply_left_hunk() -- HEAD -> working tree
    elseif side == "left" then
      session:apply_right_hunk() -- working tree -> index
    end
  end
  local function put_hunk()
    local side = focused_side()
    if side == "right" then
      session:apply_right_hunk() -- working tree -> index
    elseif side == "left" then
      session:apply_left_hunk() -- HEAD -> working tree
    end
  end
  local function bind_aliases()
    for _, buf in ipairs({ session.left_buf, session.right_buf }) do
      if buf and vim.api.nvim_buf_is_valid(buf) then
        vim.keymap.set("n", "<leader>dg", get_hunk, {
          buffer = buf,
          silent = true,
          desc = "DiffBandit: get other side's hunk",
        })
        vim.keymap.set("n", "<leader>dp", put_hunk, {
          buffer = buf,
          silent = true,
          desc = "DiffBandit: put hunk to other side",
        })
      end
    end
  end
  bind_aliases()

  -- An action refreshes the session and may swap in a fresh right buffer;
  -- rebind the aliases whenever that happens.
  local replace_sources = session.replace_sources
  if type(replace_sources) == "function" then
    session.replace_sources = function(self, ...)
      local result = replace_sources(self, ...)
      bind_aliases()
      return result
    end
  end

  return session
end

---Open the Git overview for the nearest repo of the current buffer: HEAD on
---the left, the working tree on the right, changed files only.
---@return boolean ok
---@return string? err
function M.open_git()
  local info = require("utils.git").nearest()
  if not info then
    return false
  end
  local root = vim.fs.normalize(info.root)

  local left, right, cleanup, tree_err = M.git_overview_trees(root)
  if not left then
    return false, tree_err
  end

  local diffbandit = require("diffbandit")
  local ok, session, err = pcall(diffbandit.folder_diff, left, right, {
    -- The default child view compares the two temp copies and is read-only.
    -- Open the selected file as a real DiffBandit git file session instead,
    -- whose right side is the editable worktree file.
    open_file_diff = function(folder_session, row)
      local opened, child = pcall(open_diffbandit_file_diff, root, folder_session, row)
      if not opened then
        vim.notify("DiffBandit: " .. tostring(child), vim.log.levels.WARN)
        return nil
      end
      return child
    end,
  })
  if not ok then
    pcall(cleanup)
    return false, tostring(session)
  end
  if not session then
    pcall(cleanup)
    return false, err or "DiffBandit: no folder diff"
  end

  -- Git overview rows use the Git file view (staging-aware); keep
  -- bind_panes from swapping in the generic two-file opener.
  session._custom_detail = true
  M.bind_panes(session)

  local title = string.format("DiffBandit Git: %s (HEAD ↔ working tree)", vim.fn.fnamemodify(root, ":~"))
  session.title = title
  pcall(vim.api.nvim_tabpage_set_var, session.tabpage, "diffbandit_title", title)

  local cleaned = false
  local dispose = session.dispose
  session.dispose = function(self, ...)
    local was_disposed = self.disposed
    dispose(self, ...)
    if not was_disposed and not cleaned then
      cleaned = true
      vim.schedule(cleanup)
    end
  end

  return true
end

---Toggle the Git overview: close the DiffBandit view in the current tab, or
---open the nearest repo's overview.
---@return boolean ok
---@return string? err
function M.toggle_git()
  local session = M.current_session()
  if session then
    session:close()
    return true
  end
  return M.open_git()
end

return M
