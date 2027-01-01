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

-- Preset ignore groups for the directory scan. Pick the active groups in
-- `M.ignore_enabled`; `M.ignore_dirs` / `M.ignore_suffix` are extra one-offs.
-- Each group matches directory names (`dirs`), full base names (`names`, case
-- insensitive) and file suffixes (`suffixes`, case insensitive).
M.ignore_groups = {
  git = {
    dirs = { ".git" },
    names = { ".gitignore", ".gitattributes", ".gitmodules", ".gitkeep", ".mailmap" },
  },
  binary = {
    suffixes = {
      ".o", ".a", ".so", ".ko", ".bin", ".img", ".elf", ".lib",
      ".dll", ".exe", ".pyc", ".pyo", ".class", ".jar",
    },
  },
  build = {
    dirs = { "node_modules", "__pycache__", ".venv", ".pytest_cache" },
    suffixes = { ".mod", ".mod.c", ".cmd", ".d", ".map", ".log" },
  },
  docs = {
    suffixes = {
      ".pdf", ".doc", ".docx", ".xls", ".xlsx", ".ppt", ".pptx",
    },
  },
  media = {
    suffixes = {
      ".png", ".jpg", ".jpeg", ".gif", ".bmp", ".webp", ".ico",
      ".mp3", ".wav", ".mp4", ".mov",
    },
  },
  temp = {
    names = { ".DS_Store", "Thumbs.db" },
    suffixes = { ".swp", ".swo", ".tmp", ".bak", ".orig", ".rej" },
  },
}
M.ignore_enabled = { "binary", "build", "docs", "media", "temp" }
-- Runtime toggles from M.ignore() go here; nil = follow the defaults above.
M.ignore_overrides = {}
M.ignore_dirs = {}
M.ignore_suffix = {}
-- Roots of the last folder comparison, used to detect git repositories.
M.ignore_roots = nil

---@param root string|nil
---@return boolean
local function is_git_repo(root)
  if type(root) ~= "string" or root == "" then
    return false
  end
  local dir = root
  while dir and dir ~= "" do
    if uv.fs_stat(dir .. "/.git") then
      return true
    end
    local parent = dir:match("^(.*)/[^/]+$")
    if not parent or parent == "" or parent == dir then
      return false
    end
    dir = parent
  end
  return false
end

---Groups in effect right now. The `git` group is on by default when either
---side of the comparison lives in a git repository (a `.git` entry at or above
---the root), unless it was toggled explicitly.
---@return table<string, boolean>
local function active_groups()
  local on = {}
  for _, g in ipairs(M.ignore_enabled) do
    on[g] = true
  end
  for g, v in pairs(M.ignore_overrides) do
    if M.ignore_groups[g] then
      on[g] = v or nil
    end
  end
  local roots = M.ignore_roots
  if M.ignore_overrides.git == nil and roots and (is_git_repo(roots[1]) or is_git_repo(roots[2])) then
    on.git = true
  end
  return on
end

local function build_ignore()
  local dirs, suffixes, names = { [".git"] = true }, {}, {}
  for _, d in ipairs(M.ignore_dirs or {}) do
    dirs[d] = true
  end
  for _, s in ipairs(M.ignore_suffix or {}) do
    suffixes[s:lower()] = true
  end
  for key in pairs(active_groups()) do
    local group = M.ignore_groups[key]
    if group then
      for _, d in ipairs(group.dirs or {}) do
        dirs[d] = true
      end
      for _, s in ipairs(group.suffixes or {}) do
        suffixes[s:lower()] = true
      end
      for _, n in ipairs(group.names or {}) do
        names[n:lower()] = true
      end
    end
  end
  return dirs, suffixes, names
end

---Toggle one ignore group at runtime. With no `group`, returns the enabled
---list; with `group` only, toggles it; pass `on` to force a state.
---Call `R` in the panel (or `:DiffBanditIgnore <group>`) to rescan.
---@param group string|nil
---@param on boolean|nil
---@return string|nil state
---@return string|nil err
function M.ignore(group, on)
  if not group then
    local on_map = active_groups()
    local names = vim.tbl_keys(on_map)
    table.sort(names)
    return table.concat(names, " ")
  end
  if not M.ignore_groups[group] then
    return nil, "unknown group: " .. group
      .. " (have: " .. table.concat(vim.tbl_keys(M.ignore_groups), ", ") .. ")"
  end
  local current = active_groups()[group] or false
  if on == nil then
    on = not current
  end
  M.ignore_overrides[group] = on and true or false
  return group .. (on and " on" or " off")
end

---@param group string
---@return boolean
function M.ignore_state(group)
  return active_groups()[group] or false
end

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
  local ignored_dirs, ignored_suffixes, ignored_names = build_ignore()
  local function skip_file(name)
    local lower = name:lower()
    if ignored_names[lower] then
      return true
    end
    for s in pairs(ignored_suffixes) do
      if lower:sub(-#s) == s then
        return true
      end
    end
    return false
  end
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
          if not ignored_dirs[name] then
            walk(child)
          end
        elseif stat.type == "file" then
          entries[child] = { path = full, size = stat.size or 0, ignored = skip_file(name) or nil }
        elseif stat.type == "link" then
          local target = uv.fs_readlink(full)
          entries[child] = {
            path = full,
            size = target and #target or 0,
            link = target or "",
            ignored = skip_file(name) or nil,
          }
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

local RENAME_THRESHOLD = 0.5
local RENAME_MAX_FILE_SIZE = 5 * 1024 * 1024

local function read_line_histogram(path)
  local stat = uv.fs_stat(path)
  if not stat or stat.type ~= "file" or (stat.size or 0) > RENAME_MAX_FILE_SIZE then
    return nil
  end
  local file = io.open(path, "rb")
  if not file then
    return nil
  end
  local data = file:read("*a")
  file:close()
  if not data or data == "" or data:find("%z", 1, true) then
    return nil
  end
  local hist = {}
  local total = 0
  local start = 1
  while start <= #data do
    local stop = data:find("\n", start, true)
    local line
    if stop then
      line = data:sub(start, stop - 1)
      start = stop + 1
    else
      line = data:sub(start)
      start = #data + 1
    end
    local weight = #line + 1
    hist[line] = (hist[line] or 0) + weight
    total = total + weight
  end
  return hist, total
end

local function cached_histogram(path, cache)
  local cached = cache[path]
  if cached ~= nil then
    return cached or nil
  end
  local hist, total = read_line_histogram(path)
  if not hist then
    cache[path] = false
    return nil
  end
  local entry = { hist = hist, total = total }
  cache[path] = entry
  return entry
end

-- Line-weight similarity (common line bytes / larger file's total bytes),
-- close to git's diffcore-delta rename similarity.
local function rename_similarity(left_path, left_size, right_path, right_size, cache)
  local max_size = math.max(left_size or 0, right_size or 0)
  local min_size = math.min(left_size or 0, right_size or 0)
  if max_size == 0 or (min_size / max_size) < RENAME_THRESHOLD then
    return 0
  end
  local left = cached_histogram(left_path, cache)
  local right = cached_histogram(right_path, cache)
  if not left or not right then
    return 0
  end
  local common = 0
  for line, weight in pairs(left.hist) do
    local other = right.hist[line]
    if other then
      common = common + math.min(weight, other)
    end
  end
  return common / math.max(left.total, right.total)
end

-- Pair deleted files with added files whose contents are similar enough.
-- Returns { old = rel, new = rel } pairs, one-to-one, best score first.
local function detect_renames(status, l, r)
  local deleted, added = {}, {}
  for p, s in pairs(status) do
    if s == "D" and l[p] and not l[p].link then
      deleted[#deleted + 1] = p
    elseif s == "A" and r[p] and not r[p].link then
      added[#added + 1] = p
    end
  end
  if #deleted == 0 or #added == 0 then
    return {}
  end
  local cache = {}
  local candidates = {}
  for _, old_rel in ipairs(deleted) do
    local le = l[old_rel]
    for _, new_rel in ipairs(added) do
      local re = r[new_rel]
      local score = rename_similarity(le.path, le.size, re.path, re.size, cache)
      if score >= RENAME_THRESHOLD then
        candidates[#candidates + 1] = { old = old_rel, new = new_rel, score = score }
      end
    end
  end
  table.sort(candidates, function(a, b)
    if a.score == b.score then
      if a.old == b.old then
        return a.new < b.new
      end
      return a.old < b.old
    end
    return a.score > b.score
  end)
  local used_old, used_new = {}, {}
  local out = {}
  for _, cand in ipairs(candidates) do
    if not used_old[cand.old] and not used_new[cand.new] then
      used_old[cand.old] = true
      used_new[cand.new] = true
      out[#out + 1] = cand
    end
  end
  return out
end

---Changed files from left to right, as open_queue entries. "D" is only in
---left, "A" only in right, "M" differs: size, symlink target or content digest.
---@param left string
---@param right string
---@return { path: string, status: string }[]
local function changed_entries(left, right)
  M.ignore_roots = { left, right }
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

  local renamed_from = {}
  for _, pair in ipairs(detect_renames(status, l, r)) do
    status[pair.old] = nil
    status[pair.new] = "R"
    renamed_from[pair.new] = pair.old
  end

  local list = {}
  for p, s in pairs(status) do
    local ignored = (l[p] and l[p].ignored) or (r[p] and r[p].ignored)
      or (renamed_from[p] and l[renamed_from[p]] and l[renamed_from[p]].ignored) or nil
    list[#list + 1] = { path = p, status = s, old_path = renamed_from[p], ignored = ignored }
  end
  -- Ignored files are listed after the normal ones, greyed out in the panel.
  table.sort(list, function(a, b)
    if a.ignored ~= b.ignored then
      return not a.ignored
    end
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
    return { path = abs, label = rel, editable = editable }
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
      -- Renamed entries show the old path on the left, the new one on the right.
      local left_rel = entry.old_path or entry.path
      -- Both existing sides stay editable, like the old folder detail pairs.
      local both = uv.fs_lstat(left .. "/" .. left_rel) ~= nil
        and uv.fs_lstat(right .. "/" .. entry.path) ~= nil
      return {
        left = side(left, left_rel, both),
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

  if session then
    session._dirqueue = true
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
