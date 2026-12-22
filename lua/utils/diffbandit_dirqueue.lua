-- Plain-directory diff in DiffBandit's commit-panel layout: a left file list
-- of changed files where j/k previews the selected file's diff on the right.
-- Backed by diffbandit.open_queue (a custom read-only review queue), so the
-- list, hunk navigation and <CR> focus keys are the plugin's own.
--
-- Replaces the two-tree DiffBanditFolderDiff view for plain folders; the tree
-- view stays available as require("diffbandit").folder_diff(left, right) and
-- is still used by the HEAD-vs-worktree overview (utils.diffbandit_folder).
local M = {}

local uv = vim.uv or vim.loop

---@param path string
---@return string|nil abs
---@return string|nil err
local function normalize_root(path)
  if not path or path == "" then
    return nil, "no folder given"
  end
  local abs = vim.fn.fnamemodify(vim.fn.expand(path), ":p"):gsub("/+$", "")
  local stat = uv.fs_stat(abs)
  if not stat or stat.type ~= "directory" then
    return nil, "not a directory: " .. path
  end
  return abs
end

---Recursively list files (and symlinks) under `root`, keyed by relative path.
---`.git` directories are skipped; directories themselves are not entries.
---@param root string
---@return table<string, { path: string, size: number, link: string|nil }>
local function scan(root)
  local entries = {}
  local function walk(rel)
    local dir = rel == "" and root or (root .. "/" .. rel)
    local handle = uv.fs_scandir(dir)
    if not handle then
      return
    end
    while true do
      local name = uv.fs_scandir_next(handle)
      if not name then
        break
      end
      local child = rel == "" and name or (rel .. "/" .. name)
      local full = root .. "/" .. child
      local stat = uv.fs_lstat(full)
      if stat then
        if stat.type == "directory" then
          if name ~= ".git" then
            walk(child)
          end
        elseif stat.type == "file" then
          entries[child] = { path = full, size = stat.size or 0 }
        elseif stat.type == "link" then
          local target = uv.fs_readlink(full)
          entries[child] = { path = full, size = target and #target or 0, link = target or "" }
        end
      end
    end
  end
  walk("")
  return entries
end

---sha256 of each path, batched through one shasum call per 128 files.
---@param paths string[]
---@return table<string, string>
local function digest_paths(paths)
  local digests = {}
  local i = 1
  while i <= #paths do
    local batch = vim.list_slice(paths, i, math.min(i + 127, #paths))
    local cmd = vim.list_extend({ "shasum", "-a", "256", "--" }, batch)
    local out = vim.system(cmd, { text = true }):wait()
    if out.code == 0 then
      for line in (out.stdout or ""):gmatch("[^\r\n]+") do
        local hash, p = line:match("^(%x+)%s+%*?(.+)$")
        if hash and p then
          digests[p] = hash
        end
      end
    end
    i = i + 128
  end
  return digests
end

---Changed files from left to right, as open_queue entries. "D" is only in
---left, "A" only in right, "M" differs: size, symlink target or content digest.
---@param left string
---@param right string
---@return { path: string, status: string }[]
local function changed_entries(left, right)
  local l, r = scan(left), scan(right)
  local names = {}
  for p in pairs(l) do
    names[p] = true
  end
  for p in pairs(r) do
    names[p] = true
  end

  local status, same_size = {}, {}
  for p in pairs(names) do
    local le, re = l[p], r[p]
    if le and not re then
      status[p] = "D"
    elseif re and not le then
      status[p] = "A"
    elseif le.link or re.link then
      if le.link ~= re.link then
        status[p] = "M"
      end
    elseif le.size ~= re.size then
      status[p] = "M"
    else
      same_size[#same_size + 1] = p
    end
  end

  if #same_size > 0 then
    local lp, rp = {}, {}
    for _, p in ipairs(same_size) do
      lp[#lp + 1] = l[p].path
      rp[#rp + 1] = r[p].path
    end
    local ld, rd = digest_paths(lp), digest_paths(rp)
    for _, p in ipairs(same_size) do
      local lh, rh = ld[l[p].path], rd[r[p].path]
      -- A failed digest is treated as different rather than hiding the file.
      if not lh or not rh or lh ~= rh then
        status[p] = "M"
      end
    end
  end

  local list = {}
  for p, s in pairs(status) do
    list[#list + 1] = { path = p, status = s }
  end
  table.sort(list, function(a, b)
    return a.path < b.path
  end)
  return list
end

---Open the left/right folders as a DiffBandit review queue: left file list,
---selected file diffed on the right (disk files, right side editable).
---@param left_path string
---@param right_path string
---@return boolean ok
---@return string? err
function M.open(left_path, right_path)
  local left, lerr = normalize_root(left_path)
  if not left then
    return false, "DiffBandit: " .. lerr
  end
  local right, rerr = normalize_root(right_path)
  if not right then
    return false, "DiffBandit: " .. rerr
  end

  local diffbandit = require("diffbandit")
  local entries = changed_entries(left, right)
  if #entries == 0 then
    return false, "No differences found"
  end

  local function side(root, rel, editable)
    local abs = root .. "/" .. rel
    if not uv.fs_lstat(abs) then
      return nil
    end
    return { path = abs, editable = editable }
  end

  local session, err = diffbandit.open_queue({
    title = string.format(
      "Dir diff: %s ↔ %s",
      vim.fn.fnamemodify(left, ":~"),
      vim.fn.fnamemodify(right, ":~")
    ),
    root = right,
    files = entries,
    load = function(entry)
      -- Both existing sides stay editable, like the old folder detail pairs.
      local both = uv.fs_lstat(left .. "/" .. entry.path) ~= nil
        and uv.fs_lstat(right .. "/" .. entry.path) ~= nil
      return {
        left = side(left, entry.path, both),
        right = side(right, entry.path, true),
      }
    end,
    on_refresh = function()
      local refreshed = changed_entries(left, right)
      if #refreshed == 0 then
        return false, "No differences found"
      end
      return refreshed
    end,
  })
  if not session then
    return false, err or "DiffBandit: could not open the directory diff"
  end

  if session.tabpage and vim.api.nvim_tabpage_is_valid(session.tabpage) then
    pcall(vim.api.nvim_tabpage_set_var, session.tabpage, "diffbandit_no_outline", true)
  end
  -- <leader>dg / <leader>dp aliases for the direction-aware hunk actions.
  local ok, detail = pcall(require, "utils.diffbandit_detail")
  if ok and type(detail) == "table" then
    detail.attach_keys(session)
  end
  -- A read-only review has no staging; drop the stage key from the panes.
  local ok_log, gitlog = pcall(require, "utils.gitlog")
  if ok_log and type(gitlog) == "table" then
    pcall(gitlog.free_review_stage_key, session)
  end
  return true
end

return M
