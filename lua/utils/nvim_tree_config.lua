-- Shared nvim-tree setup options. The normal tree and the git-only tree
-- (toggle_tree_git_only) used to carry duplicate setup() tables in
-- lua/plugins/nvim-tree.lua; keep the static pieces here so changes stay in
-- one place. on_attach stays in the plugin file because it closes over the
-- nvim-tree actions defined there.
local M = {}

-- Default decorators plus the DiffBandit A/B signs. Ours goes last so its
-- sign wins over other signcolumn decorators (e.g. Bookmark).
M.renderer_decorators = {
  "Git",
  "Open",
  "Hidden",
  "Modified",
  "Bookmark",
  "Diagnostics",
  "Copied",
  "Cut",
  require("utils.diffbandit_marks_decorator"),
}

local GIT_GLYPHS = {
  unstaged  = "✗",
  staged    = "✓",
  unmerged  = "",
  renamed   = "➜",
  untracked = "★",
  deleted   = "",
  ignored   = "◌",
}

local function normal_renderer()
  return {
    decorators = M.renderer_decorators,
    indent_markers = { enable = true },
    highlight_opened_files = "icon",
    icons = {
      show = { file = true, folder = true, git = true },
      glyphs = { git = GIT_GLYPHS },
    },
    highlight_git = true,
  }
end

---Options for the normal file tree (also used by <leader>e).
---@param on_attach function
function M.normal(on_attach)
  return {
    disable_netrw = true,
    hijack_netrw = true,
    -- Default: editing a directory (:e <dir> / nvim .) opens nvim-tree.
    hijack_directories = { enable = true },
    open_on_tab = false,
    on_attach = on_attach,

    view = {
      width = 50,
      side = "left",
      preserve_window_proportions = true,
      float = { enable = false },
      number = true,
      relativenumber = true,
    },

    update_focused_file = {
      enable = true,
      update_root = true,
    },

    hijack_cursor = true,
    renderer = normal_renderer(),

    git = {
      enable = true,      -- show git status icons
      ignore = false,     -- show ignored files
      timeout = 500,
    },
    -- Huge trees (Android/kernel) exhaust FS watchers and spam
    -- "Could not start the fs_event watcher". Refresh via R or BufWritePost.
    filesystem_watchers = {
      enable = false,
    },
    modified = {
      enable = true,
      show_on_dirs = true,
      show_on_open_dirs = true,
    },
    sync_root_with_cwd = true,
    respect_buf_cwd = true,
  }
end

---Options for the git-only tree (<leader>ge): flat-ish view of changed files.
function M.git_only()
  return {
    disable_netrw = true,
    hijack_netrw = true,
    hijack_directories = { enable = true },
    open_on_tab = false,
    filters = {
      git_ignored = true,
      git_clean   = true,
    },
    git = {
      enable  = true,      -- must be true for git filters to work
      timeout = 4000,      -- git timeout in milliseconds
    },
    filesystem_watchers = {
      enable = false,
    },
    renderer = {
      decorators = M.renderer_decorators,
      group_empty = true,
      root_folder_label = false,
      indent_width = 1,
      indent_markers = { enable = false },
      highlight_git = true,
    },
    update_focused_file = {
      enable = true,      -- highlight the current file in the tree
      update_root = true, -- optionally change the root to the file's directory
    },
    view = {
      width = 40,
      side = "left",
      preserve_window_proportions = true,
      float = { enable = false },
      number = true,
      relativenumber = true,
    },
    actions = {
      expand_all = { max_folder_discovery = 300 },
    },
  }
end

return M
