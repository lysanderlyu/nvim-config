local builtin = require("telescope.builtin")
local opts = { noremap = true, silent = true }

-- While the wildmenu completion popup is open, Neovim's <Up>/<Down> keys move
-- to the parent/child directory in filename completion (each <Up> appends
-- ../), which feels like the completion list is stuck. Make <Up>/<Down>
-- select the previous/next completion item while the popup is open; outside
-- it they keep the normal command-line history behavior.
vim.keymap.set("c", "<Up>", function()
  return vim.fn.wildmenumode() == 1 and "<C-p>" or "<Up>"
end, { expr = true, replace_keycodes = true, desc = "Cmdline: previous completion item / older history" })
vim.keymap.set("c", "<Down>", function()
  return vim.fn.wildmenumode() == 1 and "<C-n>" or "<Down>"
end, { expr = true, replace_keycodes = true, desc = "Cmdline: next completion item / newer history" })

-- Custom command key
-- Quick select all the text with a delay
vim.keymap.set("n", "<leader>;a", function()
    vim.defer_fn(function()
        vim.cmd("normal! gg0vG$")
    end, 50)
end, { desc = "Select All" })

-- Toggle fold. Do not map <Tab>: in the terminal <Tab> and <C-i> are the
-- same key, so mapping <Tab> breaks jumplist forward (<C-i> after <C-o>).
vim.keymap.set("n", "<leader><Tab>", "za", { noremap = true, silent = true, desc = "Toggle fold" })

-- Toggle all folds
vim.keymap.set('n', '<S-Tab>', function()
    local current_line = vim.fn.line('.')

    -- Check if the current line is in a closed fold
    if vim.fn.foldlevel(current_line) > 0 and vim.fn.foldclosed(current_line) ~= -1 then
        -- Open the fold at current line
        vim.cmd('normal! zR')
    else
        -- Close folds
        vim.cmd('normal! zM')
    end
end, { desc = "Toggle all folds" })
-- Quick copy current file to clipboard
vim.keymap.set(
  "n",
  "<leader>C",
  function()
    require("utils.clipboard").copy_current_file()
  end,
  { noremap = true, silent = true, desc = "Copy current file" }
)

-- tab keymaps
-- :tabclose moves to the tab on the right of the closed one. Step left first
-- so closing a tab lands on the previous tab instead.
vim.keymap.set("n", "<leader>tq", function()
  local cur = vim.fn.tabpagenr()
  if vim.fn.tabpagenr("$") == 1 then
    vim.notify("Cannot close last tab", vim.log.levels.WARN)
    return
  end
  if cur > 1 then
    vim.cmd("tabprevious")
  end
  local ok, err = pcall(vim.cmd, "tabclose " .. cur)
  if not ok then
    -- The tab still exists, so put focus back where it was before reporting.
    vim.cmd("tabnext " .. cur)
    vim.notify(err, vim.log.levels.ERROR)
  end
end, { desc = "Close tab (keep previous tab)" })
vim.keymap.set("n", "<leader>;0", ":tablast<cr>", { desc = "Last Tab" })
for i = 1, 9 do
  vim.keymap.set("n", ";" .. i, ":tabn " .. i .. "<CR>", { desc = "Go to tab " .. i })
end
vim.keymap.set("n", "<leader>tt", ":tabnew<cr>", { desc = "New Tab" })
vim.keymap.set("n", "<leader>th", ":tabm -1<cr>", { desc = "Move tab left" })
vim.keymap.set("n", "<leader>tl", ":tabm +1<cr>", { desc = "Move tab right" })
-- gF opens a new tab; gf stays the original same-window jump
vim.keymap.set({ "n", "x" }, "gF", "<C-w>gf", { desc = "Go to file in new tab" })

-- :w and :q 
vim.keymap.set("n", "<leader>;w", ":w<CR>", { noremap = true, silent = true, desc = "Write" })
vim.keymap.set("n", "<leader>;q", ":q<CR>", { noremap = true, silent = true, desc = "Quit" })
vim.keymap.set("n", "<leader>;W", ":wq<CR>", { noremap = true, silent = true, desc = "Write and quit" })
vim.keymap.set("n", "<leader>;Q", ":q!<CR>", { noremap = true, silent = true, desc = "Quit without saving" })
-- for :!./build.sh
vim.keymap.set("n", "<leader>;l", ":!./build.sh<CR>", { noremap = true, silent = true, desc = "Run ./build.sh" })
-- vim.keymap.set("n", "<leader>;l", ":terminal ./build.sh<CR>", { noremap = true, silent = true })
-- for remove the \r character
vim.keymap.set("n", "<leader>;r", ":%s/\\r//g<CR>", { noremap = true, silent = true, desc = "Remove CR characters" })

-- Diff the two file windows in the current tab with DiffBandit. Left/top is
-- the base side, right/bottom the working side. (<leader>;d is Neovim's
-- built-in :diffthis view; see utils.functions.)
vim.keymap.set("n", "<leader>;D", function()
  local wins = {}
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    local buf = vim.api.nvim_win_get_buf(win)
    local name = vim.api.nvim_buf_get_name(buf)
    if vim.bo[buf].buftype == "" and name ~= "" and vim.fn.isdirectory(name) == 0 then
      wins[#wins + 1] = { win = win, pos = vim.api.nvim_win_get_position(win) }
    end
  end
  if #wins ~= 2 then
    vim.notify("DiffBandit: need exactly two file windows", vim.log.levels.WARN)
    return
  end
  table.sort(wins, function(a, b)
    if a.pos[1] ~= b.pos[1] then
      return a.pos[1] < b.pos[1]
    end
    return a.pos[2] < b.pos[2]
  end)
  local left = vim.api.nvim_win_get_buf(wins[1].win)
  local right = vim.api.nvim_win_get_buf(wins[2].win)
  -- Both sides stay real editable buffers: DiffBandit's buffers() with
  -- editable_left (v0.5.0+) keeps the left pane on the real buffer and maps
  -- `u` to normal buffer undo.
  local opened, session, err = pcall(
    require("diffbandit").buffers,
    left,
    right,
    { editable_left = true }
  )
  if not opened then
    vim.notify("DiffBandit: " .. tostring(session), vim.log.levels.WARN)
  elseif not session then
    vim.notify("DiffBandit: " .. tostring(err or "no diff"), vim.log.levels.WARN)
  end
end, vim.tbl_extend("force", opts, { desc = "DiffBandit: diff the two file windows" }))

-- for register + shortcut
-- Function: Yank N lines into system clipboard
local function yank_n_lines()
  local count = vim.v.count  -- number typed before ;
  if count == 0 then count = 1 end -- default to 1 if none
  vim.cmd('normal! ' .. count .. '"+yy')
  print(" Copied " .. count .. " line(s) to clipboard")
end
vim.keymap.set('n', ';y', yank_n_lines, { desc = "Yank N lines to clipboard", silent = true })
local function delete_n_lines()
  local count = vim.v.count  -- number typed before ;
  if count == 0 then count = 1 end -- default to 1 if none
  vim.cmd('normal! ' .. count .. '"+dd')
  print(" Deleted " .. count .. " line(s) to clipboard")
end
vim.keymap.set('n', ';d', delete_n_lines, { desc = "Delete N lines to clipboard", silent = true })

-- Delete every buffer line matching any of the given literal patterns.
-- `d _` deletes into the black-hole register, so yanked text is not clobbered;
-- `keeppatterns` keeps the last search pattern for n/N.
local function delete_lines_matching(patterns, ignore_case)
  -- \V makes the patterns literal, \| separates alternatives and \c ignores
  -- case. With \V only backslash and the # delimiter need escaping.
  local escaped = {}
  for _, p in ipairs(patterns) do
    escaped[#escaped + 1] = p:gsub("\\", "\\\\"):gsub("#", "\\#")
  end
  local pattern = "\\V" .. table.concat(escaped, "\\|")
  if ignore_case then
    pattern = pattern .. "\\c"
  end
  local before = vim.api.nvim_buf_line_count(0)
  vim.cmd('silent keeppatterns g#' .. pattern .. '#d _')
  return before - vim.api.nvim_buf_line_count(0)
end

-- Report what was deleted, including every pattern used, so the notification
-- makes it obvious which lines were matched.
local function notify_deleted(deleted, patterns)
  vim.notify(
    ("Deleted %d line(s) matching: %s"):format(deleted, table.concat(patterns, " | ")),
    vim.log.levels.INFO
  )
end

-- Remember the last real yank via TextYankPost. `dd`/`x`/`;d` also fill the
-- unnamed register, so reading `"` directly could mistake a delete for a yank.
local last_yank = ""
vim.api.nvim_create_autocmd("TextYankPost", {
  callback = function()
    -- Neovim also fires this event for deletes (v:event.operator == "d");
    -- only remember actual yanks.
    local reg = vim.v.event.regname
    if vim.v.event.operator ~= "y" or reg == "_" then
      return
    end
    last_yank = vim.fn.getreg(reg == "" and '"' or reg)
  end,
})

-- <leader>;g / <leader>;G: delete every line containing the last yanked text
-- (:g/yank/d), case-sensitive / case-insensitive. A multi-line yank matches
-- any of its non-blank lines. With nothing yanked yet it does not delete and
-- says so.
local function delete_lines_matching_yank(ignore_case)
  local patterns = {}
  for raw in (last_yank .. "\n"):gmatch("(.-)\n") do
    local line = vim.trim(raw)
    if line ~= "" then
      patterns[#patterns + 1] = line
    end
  end
  if #patterns == 0 then
    vim.notify("No yanked text", vim.log.levels.INFO)
    return
  end
  local deleted = delete_lines_matching(patterns, ignore_case)
  notify_deleted(deleted, patterns)
end
vim.keymap.set('n', '<leader>;g', function()
  delete_lines_matching_yank(false)
end, { desc = "Delete lines matching the last yanked text (like :g/yank/d)" })
vim.keymap.set('n', '<leader>;G', function()
  delete_lines_matching_yank(true)
end, { desc = "Delete lines matching the last yanked text, ignoring case" })
vim.keymap.set("n", "<leader>dg", ":diffget<CR>", { desc = "Diff: get hunk from other window" })
vim.keymap.set("n", "<leader>dp", ":diffput<CR>", { desc = "Diff: put hunk to other window" })
vim.keymap.set("v", "';", '"+y', { desc = "Yank to system clipboard" })
vim.keymap.set({"n", "v"}, ";'", '"+p', { desc = "Paste from system clipboard" })

-- shortcut for select the whole line (without the space on the head and tail)
vim.keymap.set("n", "vl", '^vg_', { desc = "Select whole line" })

-- Telescope file finder
vim.keymap.set("n", "<leader>sh", builtin.help_tags, vim.tbl_extend("force", opts, { desc = "Search help tags" }))

-- telescope Git
-- Every telescope git builtin is wrapped in apply_checks(), which calls
-- set_opts_cwd() first: with no `cwd` it shells out to `git rev-parse` in
-- vim.loop.cwd() and hard-errors ("<cwd> is not a git directory") when that
-- directory is not a repo — e.g. an editor opened at /data/sansan while the
-- buffer lives in a nested repo underneath it. Resolve the repo the way the
-- rest of the config does instead (realpath, then walk up through parents), and
-- hand it to telescope as `cwd`.
local function repo_cwd()
  local file = vim.fn.expand("%:p")
  local info = require("utils.git").nearest({ start = file ~= "" and file or nil })
  return info and info.root or nil
end

vim.keymap.set("n", "<leader>go", function()
  local cwd = repo_cwd()
  if not cwd then
    return
  end
  builtin.git_status({ cwd = cwd })
end, vim.tbl_extend("force", opts, { desc = "Git status (nearest repo)" }))

vim.keymap.set("n", "<leader>gb", function()
  local cwd = repo_cwd()
  if not cwd then
    return
  end
  builtin.git_branches({ cwd = cwd })
end, vim.tbl_extend("force", opts, { desc = "Git branches (nearest repo)" }))

-- DiffBandit Git diff for the current file (HEAD vs the editable working
-- tree). Replaces fugitive's Gvdiffsplit mapping.
vim.keymap.set("n", "<leader>gd", function()
  local name = vim.api.nvim_buf_get_name(0)
  if vim.bo.buftype ~= "" or name == "" or vim.fn.filereadable(name) ~= 1 then
    vim.notify("DiffBandit: current buffer is not a file", vim.log.levels.WARN)
    return
  end
  vim.cmd("DiffBanditGitCurrent")
end, vim.tbl_extend("force", opts, { desc = "DiffBandit: Git diff for current file" }))

-- Toggle the repo's Git changes as a DiffBanditFolder overview: HEAD snapshot
-- on the left, working tree on the right. File rows open DiffBandit's git file
-- view (HEAD vs the editable working tree), where <leader>dg / <leader>dp
-- apply the current hunk across sides (and >>/<< are DiffBandit's own). The
-- nearest repo of the current file is used, like <leader>go/gs/gd.
vim.keymap.set("n", "<leader>gS", function()
  local ok, err = require("utils.diffbandit_folder").toggle_git()
  if not ok and err then
    vim.notify(err, vim.log.levels.WARN)
  end
end, vim.tbl_extend("force", opts, { desc = "DiffBandit: toggle Git folder overview (nearest repo)" }))

-- DiffBanditGitLog for the whole repository (this key used to be the
-- line-history picker). The tree's plain gL is the node-scoped variant: it
-- limits the log to the file/dir under the cursor.
vim.keymap.set("n", "<leader>gL", function()
  local gitlog = require("utils.gitlog")
  -- Resolve the repo from the node under the cursor in nvim-tree, otherwise
  -- from the file being edited (or the main window's file when a sidebar or
  -- outline has focus); fall back to the cwd.
  local start
  if vim.bo.filetype == "NvimTree" then
    local ok, api = pcall(require, "nvim-tree.api")
    local node = ok and api.tree.get_node_under_cursor()
    start = node and node.absolute_path
  else
    start = gitlog.current_file_path()
  end
  gitlog.open_diffbandit(gitlog.repo_scope(start))
end, vim.tbl_extend("force", opts, { desc = "DiffBandit: Git log for the whole repo" }))

-- Others
vim.keymap.set("n", "<leader>km", builtin.keymaps, vim.tbl_extend("force", opts, { desc = "Keymaps" }))
vim.keymap.set("n", "<leader>cm", builtin.commands, vim.tbl_extend("force", opts, { desc = "Commands" }))
vim.keymap.set("n", "<leader>/", function()
  require("snacks").picker.lines()
end, vim.tbl_extend("force", opts, { desc = "Buffer lines" }))

-- map cn and cm to copy the file name
-- vim.keymap.set("n", "<leader>cn", ":let @+ = expand('%:p')<CR>")
vim.keymap.set("n", "<leader>cn", function()
  vim.fn.setreg('+', vim.fn.expand('%:p'))
end, { desc = "Copy file path" })

-- statuscol
require("statuscol").setup({
  segments = {
    { text = { "%s" }, click = "v:lua.ScSa" }, -- signs
    { text = { "%l" }, click = "v:lua.ScLa" }, -- line numbers
  },
})

-- Set shortkeys for plantuml compiling using plantuml and open it
vim.keymap.set("n", "<leader>cp", function()
  local file_path = vim.fn.expand("%:p")
  local extension = vim.fn.expand("%:e"):lower()
  local output_path = vim.fn.expand("%:p:r") .. ".png"

  -- 1. Validate File Format Extension
  local valid_extensions = { puml = true, plantuml = true, uml = true, iat = true }
  if not valid_extensions[extension] then
    vim.notify("Not a PlantUML file (." .. extension .. ")", vim.log.levels.WARN)
    return
  end

  -- 2. Validate File Existence
  if file_path == "" or vim.fn.filereadable(file_path) == 0 then
    vim.notify("File not found or unreadable", vim.log.levels.ERROR)
    return
  end

  -- Ensure file is saved before compiling
  vim.cmd("silent write")
  vim.notify("Compiling " .. vim.fn.expand("%:t") .. "...", vim.log.levels.INFO)

  -- 3. Execute PlantUML synchronously
  local obj = vim.system({ "plantuml", file_path, "--format=svg" }):wait()

  if obj.code ~= 0 then
    -- Clean up error message from stderr
    local err = obj.stderr ~= "" and obj.stderr or "Check PlantUML syntax"
    vim.notify("PlantUML Error: " .. err, vim.log.levels.ERROR)
    return
  end

  -- 4. Open the image using the system open program 
  vim.system({ "open", output_path })

  vim.notify("Render complete: " .. vim.fn.expand("%:t:r") .. ".png", vim.log.levels.INFO)
end, { desc = "Compile PlantUML and open image" })

-- Set shortkeys for plantuml compiling using plantuml and open it
vim.keymap.set("n", "<leader>cP", function()
  local file_path = vim.fn.expand("%:p")
  local extension = vim.fn.expand("%:e"):lower()
  local output_path = vim.fn.expand("%:p:r") .. ".png"

  -- 1. Validate File Format Extension
  local valid_extensions = { puml = true, plantuml = true, uml = true, iat = true }
  if not valid_extensions[extension] then
    vim.notify("Not a PlantUML file (." .. extension .. ")", vim.log.levels.WARN)
    return
  end

  -- 2. Validate File Existence
  if file_path == "" or vim.fn.filereadable(file_path) == 0 then
    vim.notify("File not found or unreadable", vim.log.levels.ERROR)
    return
  end

  -- Ensure file is saved before compiling
  vim.cmd("silent write")
  vim.notify("Compiling " .. vim.fn.expand("%:t") .. "...", vim.log.levels.INFO)

  -- 3. Execute PlantUML synchronously
  local obj = vim.system({ "plantuml", file_path, "--format=svg" }):wait()

  if obj.code ~= 0 then
    -- Clean up error message from stderr
    local err = obj.stderr ~= "" and obj.stderr or "Check PlantUML syntax"
    vim.notify("PlantUML Error: " .. err, vim.log.levels.ERROR)
    return
  end

  vim.notify("Render complete: " .. vim.fn.expand("%:t:r") .. ".png", vim.log.levels.INFO)
end, { desc = "Compile PlantUML image" })

-- For color picker
-- vim.api.nvim_set_keymap("n", "<leader>cp", "<cmd>CccPick<CR>", { noremap = true, silent = true })
-- vim.api.nvim_set_keymap("n", "<leader>cc", "<cmd>CccConvert<CR>", { noremap = true, silent = true })

-- For colorizer
-- vim.api.nvim_set_keymap("n", "<leader>cc", ":ColorizerToggle<CR>", { noremap = true, silent = true })
-- vim.api.nvim_set_keymap("n", "<leader>ca", ":ColorizerAttachToBuffer<CR>", { noremap = true, silent = true })

-- Set shortcut to switch last file
vim.keymap.set("n", "<C-f>", "<cmd>b#<CR>", { desc = "Switch to last buffer" })

-- For diff with a specific commit
vim.keymap.set("n", "<leader>gD", function()
  -------------------------------------------------------
  -- 1. Validate buffer
  -------------------------------------------------------
  local file = vim.fn.expand("%:p")
  -- fs_stat follows symlinks; getftype() would reject a soft link as "link"
  local stat = file ~= "" and vim.uv.fs_stat(file)
  if not stat or stat.type ~= "file" then
    vim.notify("Not a valid file", vim.log.levels.ERROR)
    return
  end

  -------------------------------------------------------
  -- 2. Nearest enclosing git repo (realpath, then walk up through parents)
  -------------------------------------------------------
  local git = require("utils.git")
  local info = git.nearest({ start = file })
  if not info then
    return
  end
  git.detect(info)

  -------------------------------------------------------
  -- 3. Get repo-relative path (via realpath so links match)
  -------------------------------------------------------
  local rel_file = git.relpath(info, file)

  if rel_file == nil or rel_file == "" then
    vim.notify("File is not tracked by Git", vim.log.levels.ERROR)
    return
  end

  -------------------------------------------------------
  -- 4. Pathspec covering this file and the names it was renamed from
  -------------------------------------------------------
  -- Not `--follow`: follow re-runs rename detection over whole trees and
  -- disables path-limiting, so changed-path Bloom filters go unused — minutes
  -- instead of seconds on a kernel-sized repo. utils.git walks renames instead.
  local pathspec = git.history_pathspec(info, rel_file)

  -------------------------------------------------------
  -- 5. Show Git Log for this file
  -------------------------------------------------------
  -- git_log + pathspec, not git_log_file: the latter passes the buffer
  -- name (the symlink) to `git log --`, which misses the real file.
  require("utils.gitlog_picker").open({
    cwd = info.root,
    cmd_args = vim.list_extend({ "--" }, pathspec),
    pathspec = pathspec,
    title = "Git Log: " .. rel_file .. " (" .. vim.fn.fnamemodify(info.root, ":t") .. ")",
    confirm = function(picker, item)
      picker:close()
      local hash = item.oid or item.commit
      if not hash then
        vim.notify("No valid commit", vim.log.levels.ERROR)
        return
      end

      ---------------------------------------------------
      -- 6. Diff worktree file vs selected commit
      ---------------------------------------------------
      vim.schedule(function()
        git.detect(info)
        local target = hash .. ":" .. rel_file
        vim.cmd("Gvdiffsplit " .. vim.fn.fnameescape(target))
      end)
    end,
  })
end, { desc = "Git log → Diff commit for current file" })


-- View a flattened DTS from a DTB file
local function view_dtb()
  local file = vim.fn.expand("%:p")
  if file == "" then
    print("No file under cursor")
    return
  end

  if not file:match("%.dtb$") and not file:match("%.dtbo$") then
    print("Not a DTB or DTBO file")
    return
  end

  -- Temporary output file
  local tmp = vim.fn.tempname() .. ".dts"

  -- Decompile dtb
  local cmd = string.format("dtc -I dtb -O dts -s '%s' -o '%s'", file, tmp)
  local result = os.execute(cmd)
  if result ~= 0 then
    print("Failed to decompile DTB")
    return
  end

  -- Replace current buffer with tmp file
  vim.cmd("edit " .. tmp)

  -- When the buffer is unloaded (closed), remove the tmp file
  vim.api.nvim_create_autocmd("BufWipeout", {
    buffer = 0,
    once = true,
    callback = function()
      os.remove(tmp)
    end,
  })
end
vim.keymap.set("n", "<leader>dt", view_dtb, { desc = "Decompile DTB to DTS" })

local function readelf_for_arch()
    local candidates = {
        "readelf",
        "aarch64-linux-gnu-readelf",
        "arm-none-eabi-readelf",
        "x86_64-linux-gnu-readelf",
    }

    for _, cmd in ipairs(candidates) do
        if vim.fn.executable(cmd) == 1 then
            return cmd
        end
    end

    return nil
end

local function detect_elf_arch(path)
    local readelf = readelf_for_arch()
    if not readelf then
        return nil, "no readelf found"
    end

    local out = vim.fn.system({ readelf, "-h", path })
    if vim.v.shell_error ~= 0 then
        return nil, "readelf failed"
    end

    local class = out:match("Class:%s+(ELF%d+)")
    local machine = out:match("Machine:%s+([^\n]+)")

    if not class or not machine then
        return nil, "not an ELF file"
    end

    -- Normalize
    machine = machine:lower()

    if class == "ELF32" and machine:match("arm") then
        return "arm32"
    elseif class == "ELF64" and machine:match("aarch64") then
        return "aarch64"
    elseif class == "ELF64" and machine:match("x86%-64") then
        return "x86_64"
    elseif class == "ELF32" and machine:match("intel 80386") then
        return "x86"
    end

    return "unknown"
end

local function objdump_for_arch(arch)
    local map = {
        arm32   = { "arm-none-eabi-objdump", "arm-linux-gnueabi-objdump", "rust-objdump"},
        aarch64 = { "aarch64-linux-gnu-objdump", "aarch64-none-elf-objdump" },
        x86_64  = { "objdump" },
        x86     = { "objdump" },
    }

    local candidates = map[arch]
    if not candidates then return nil end

    for _, cmd in ipairs(candidates) do
        if vim.fn.executable(cmd) == 1 then
            return cmd
        end
    end

    return nil
end

local function view_symbol()
  local file = vim.fn.expand("%:p")
  if file == "" then
    vim.notify("No file", vim.log.levels.WARN)
    return
  end

  local arch, err = detect_elf_arch(file)
  if not arch then
    vim.notify(err, vim.log.levels.ERROR)
    return
  end

  local objdump = objdump_for_arch(arch)
  if not objdump then
    vim.notify("No objdump for arch: " .. arch, vim.log.levels.ERROR)
    return
  end

  local output = vim.fn.system({ objdump, "-S", file })
  if vim.v.shell_error ~= 0 then
    vim.notify("objdump failed", vim.log.levels.ERROR)
    return
  end

  vim.cmd("vnew")
  local buf = vim.api.nvim_get_current_buf()
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, vim.split(output, "\n"))

  vim.bo.buftype = "nofile"
  vim.bo.bufhidden = "wipe"
  vim.bo.swapfile = false
  vim.bo.readonly = true
  vim.bo.filetype = "asm"

end

vim.keymap.set("n", "<leader>ds", view_symbol, { desc = "Disassemble ELF" })

local function view_assemble()
  local file = vim.fn.expand("%:p")
  if file == "" then
    vim.notify("No file", vim.log.levels.WARN)
    return
  end

  local arch, err = detect_elf_arch(file)
  if not arch then
    vim.notify(err, vim.log.levels.ERROR)
    return
  end

  local objdump = objdump_for_arch(arch)
  if not objdump then
    vim.notify("No objdump for arch: " .. arch, vim.log.levels.ERROR)
    return
  end

  local output = vim.fn.system({ objdump, "-D", file })
  if vim.v.shell_error ~= 0 then
    vim.notify("objdump failed", vim.log.levels.ERROR)
    return
  end

  vim.cmd("vnew")
  local buf = vim.api.nvim_get_current_buf()
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, vim.split(output, "\n"))

  vim.bo.buftype = "nofile"
  vim.bo.bufhidden = "wipe"
  vim.bo.swapfile = false
  vim.bo.readonly = true
  vim.bo.filetype = ""

end

vim.keymap.set("n", "<leader>da", view_assemble, { desc = "Disassemble ELF" })

-- For D2 compilation
vim.api.nvim_create_user_command("D2", function()
  local file = vim.fn.expand("%:p")
  local out  = vim.fn.expand("%:p:r") .. ".png"
  vim.fn.system({ "d2", file, out })

  -- preview according to different system
  if sys == "Darwin" then
    vim.fn.system({ "open", out })
  else
    vim.fn.system({ "xdg-open", png })
  end
end, {})
vim.keymap.set("n", "<leader>di", ":D2<CR>", { noremap = true, silent = true, desc = "Run D2 compile" })

-- For render to png with playwright
vim.api.nvim_create_user_command("Mc", function()
  local base = vim.fn.expand("%:p:r")
  local md   = base .. ".md"
  local html = base .. ".html"
  local png  = base .. ".png"

  -- md -> html
  vim.fn.system({
    "pandoc", md,
    "-o", html,
    "--standalone",
    "--number-sections",
    "--wrap=none",
  })

  -- html -> high-dpi png
  vim.fn.system({
    "npx", "playwright", "screenshot",
    "--full-page",
    "--device=Desktop Chrome HiDPI",
    "--viewport-size=800,1400",
    html,
    png,
  })

  vim.fn.system({ "rm", html })
  -- open image cross-platform
  local sys = vim.loop.os_uname().sysname
  if sys == "Darwin" then
    vim.fn.system({ "open", png })
  else
    vim.fn.system({ "xdg-open", png })
  end
end, {})
vim.keymap.set("n", "<leader>mc", ":Mc<CR>", { noremap = true, silent = true, desc = "View Markdown on image" })

-- reload current buffer
vim.keymap.set("n", "<leader>br", ":e!<CR>", { desc = "reload current buffer" })
vim.keymap.set("n", "<leader>bR", ":bufdo e!<CR>", { desc = "reload all buffers" })
-- Neovim: keep current buffer only
vim.keymap.set("n", "<leader>bo", function()
  -- Close all other tabs first (cleaner for the UI)
  vim.cmd("tabonly")
  
  -- Delete all other buffers
  local cur = vim.api.nvim_get_current_buf()
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    if buf ~= cur and vim.bo[buf].buflisted then
      vim.api.nvim_buf_delete(buf, { force = true })
    end
  end
end, { desc = "Keep current buffer only" })



local function open_current_file()
  local path

  -- If in nvim-tree
  if vim.bo.filetype == "NvimTree" then
    local api = require("nvim-tree.api")
    local node = api.tree.get_node_under_cursor()
    if not node or not node.absolute_path then
      vim.notify("No file under cursor", vim.log.levels.WARN)
      return
    end
    path = node.absolute_path
  else
    path = vim.fn.expand("%:p")
  end

  require("utils.clipboard").open_path(path)
end

vim.keymap.set("n", "<leader>op", open_current_file, {
  desc = "Open file with system app",
  silent = true,
})

-- Dashboard shortkey
vim.keymap.set("n", "<leader>db", function()
  if vim.bo.filetype == "dashboard" then
    -- 1. Get a list of all valid buffers
    local bufs = vim.fn.getbufinfo({ buflisted = 1 })
    
    -- 2. If only the dashboard is open, create a new file
    if #bufs <= 1 then
      vim.cmd("enew")
    else
      -- 3. Otherwise, switch to the last used buffer (the "alternate" buffer)
      -- This is the equivalent of pressing Ctrl + ^
      local success = pcall(vim.cmd, "buffer #")
      if not success then
        vim.cmd("bnext") -- Fallback if alternate buffer is invalid
      end
    end
  else
    -- If not on dashboard, open it
    vim.cmd("Dashboard")
  end
end, { desc = "Toggle Dashboard / Smart Back" })

-- Run the current Python file in toggleterm (terminal 3, bottom). The
-- interpreter follows the same order pyright uses (see utils/python_env.lua):
-- project's own pyright config > nearest .venv/venv > ~/.venvs/pyright-fallback.
vim.keymap.set("n", "<leader>rp", function()
  local file = vim.api.nvim_buf_get_name(0)
  if vim.bo.filetype ~= "python" or file == "" then
    vim.notify("Not a Python file", vim.log.levels.WARN)
    return
  end
  local py = require("utils.python_env").resolve_for_file(file)
  if not py then
    vim.notify("No Python interpreter found", vim.log.levels.ERROR)
    return
  end
  local dir = vim.fs.dirname(file)
  local cmd = string.format("%s %s", vim.fn.shellescape(py), vim.fn.shellescape(file))
  local term = require("toggleterm.terminal").get_or_create_term(3, dir, "horizontal", "python")
  if not term:is_open() then
    term:open(20, "horizontal")
  end
  term:change_dir(dir)
  term:send(cmd, true)
end, { desc = "Run Python file" })


