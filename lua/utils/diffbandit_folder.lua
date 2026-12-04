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
