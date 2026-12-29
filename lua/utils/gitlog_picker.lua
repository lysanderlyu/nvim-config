-- Git log picker with branch/tag decorations shown next to each commit, the
-- current branch in the title, and a marker on commits not yet pushed to any
-- remote-tracking branch.
--
-- Snacks' git_log finder hardcodes `--pretty=format:%h %s (%ch) <%an>` and
-- --decorate, but that format has no %d, so refs never appear. Prepend our own
-- --pretty (git lets the last --pretty win) and render the refs ourselves; the
-- finder's transform still parses the line because %x1f keeps the refs inside
-- the message field.
local M = {}

local PRETTY = "--pretty=format:%h %s%x1f%d (%ch) <%an>"
local SEP = "\31"
local UNPUSHED_MARK = "↑ "

local function git_lines(dir, args)
  local cmd = { "git", "-C", dir }
  vim.list_extend(cmd, args)
  local out = vim.fn.systemlist(cmd)
  if vim.v.shell_error ~= 0 then
    return {}
  end
  return out
end

---@param cwd? string
local function repo_info(cwd)
  local start = (cwd and cwd ~= "") and cwd or vim.fn.getcwd()
  local root = git_lines(start, { "rev-parse", "--show-toplevel" })[1]
  if not root or root == "" then
    return nil
  end
  local branch = git_lines(root, { "rev-parse", "--abbrev-ref", "HEAD" })[1]
  local unpushed = {}
  local count = 0
  if #git_lines(root, { "remote" }) > 0 then
    for _, hash in ipairs(git_lines(root, { "rev-list", "--abbrev-commit", "HEAD", "--not", "--remotes" })) do
      unpushed[hash] = true
      count = count + 1
    end
  end
  return { root = root, branch = branch, unpushed = unpushed, unpushed_count = count }
end

local function format(item, picker, unpushed)
  local raw = item.msg or ""
  local subject, refs = raw, ""
  local pos = raw:find(SEP, 1, true)
  if pos then
    subject = raw:sub(1, pos - 1)
    refs = raw:sub(pos + 1)
  end

  local it = vim.tbl_extend("force", item, { msg = subject })
  local ret = require("snacks.picker.format").git_log(it, picker)

  if refs ~= "" then
    -- ret = { icon, hash, " ", date, " ", message..., author? }
    table.insert(ret, 3, { " " .. refs, "SnacksPickerGitBranch" })
  end
  if unpushed[item.commit or ""] then
    table.insert(ret, 2, { UNPUSHED_MARK, "SnacksPickerGitDetached" })
  end
  return ret
end

---Open Snacks' git log picker with branch/tag decorations and unpushed markers.
---@param opts? table Snacks git_log picker options (cwd, cmd_args, pathspec, ...)
function M.open(opts)
  opts = vim.deepcopy(opts or {})
  opts.cmd_args = vim.list_extend({ PRETTY }, opts.cmd_args or {})

  local info = repo_info(opts.cwd)
  local unpushed = info and info.unpushed or {}
  opts.format = function(item, picker)
    return format(item, picker, unpushed)
  end

  if info and info.branch and info.branch ~= "" then
    local title = opts.title or "Git Log"
    local suffix = " [" .. info.branch
    if info.unpushed_count > 0 then
      suffix = suffix .. " " .. UNPUSHED_MARK .. info.unpushed_count
    end
    opts.title = title .. suffix .. "]"
  end

  Snacks.picker.git_log(opts)
end

return M
