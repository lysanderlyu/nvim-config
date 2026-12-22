-- Editable file details and hunk get/put keys for DiffBandit file sessions.
--
-- DiffBandit's own file session renders both panes and makes the sides
-- editable (the right always, the left with { editable_left = true }), and
-- since v0.5.0 its hunk actions work outside a Git queue too. For non-Git
-- sessions (folder diffs and A/B marked file pairs) these helpers just add
-- <leader>dg / <leader>dp as aliases for the direction-aware hunk actions;
-- `>>` / `<<` are DiffBandit's own defaults. Git sessions bind the same two
-- keys to the same actions.
local M = {}

---The hunk keys are buffer-local on the real file buffers, so they outlive
---the DiffBandit session (and apply in any tab showing the same file). Only
---act while the cursor is in this session's own pane; otherwise let the
---global :diffget / :diffput behaviour run so native diff (`<leader>;d`)
---keeps working on the same buffer.
---@param session table
---@return boolean
local function in_session_window(session)
  if type(session) ~= "table" or session.disposed then
    return false
  end
  local win = vim.api.nvim_get_current_win()
  return win == session.left_win or win == session.right_win
end

---Set a buffer-local hunk key on `buf` through DiffBandit's keymap tracker
---when available, so the session's dispose restores/removes it on close.
---@param session table
---@param buf integer
---@param lhs string
---@param rhs string|fun()
---@param opts table
local function set_session_key(session, buf, lhs, rhs, opts)
  if type(session.set_buffer_keymap) == "function" then
    session:set_buffer_keymap("n", buf, lhs, rhs, opts)
  else
    vim.keymap.set("n", lhs, rhs, vim.tbl_extend("force", opts, { buffer = buf }))
  end
end

---@param session table
function M.attach_git_keys(session)
  if not (session and session.left_buf and session.right_buf) or session._git_hunk_keys then
    return
  end
  if type(session.apply_left_hunk) ~= "function"
      or type(session.apply_right_hunk) ~= "function" then
    return
  end
  session._git_hunk_keys = true

  local function focused_side()
    local buf = vim.api.nvim_get_current_buf()
    if buf == session.right_buf then
      return "right"
    elseif buf == session.left_buf then
      return "left"
    end
  end
  local function notify_edit()
    if session._hunk_on_edit then
      pcall(session._hunk_on_edit)
    end
  end
  local function get_hunk()
    if not in_session_window(session) then
      vim.cmd("diffget")
      return
    end
    local side = focused_side()
    if side == "right" then
      session:apply_left_hunk()
    elseif side == "left" then
      session:apply_right_hunk()
    end
    notify_edit()
  end
  local function put_hunk()
    if not in_session_window(session) then
      vim.cmd("diffput")
      return
    end
    local side = focused_side()
    if side == "right" then
      session:apply_right_hunk()
    elseif side == "left" then
      session:apply_left_hunk()
    end
    notify_edit()
  end
  local function bind()
    for _, buf in ipairs({ session.left_buf, session.right_buf }) do
      if buf and vim.api.nvim_buf_is_valid(buf) then
        set_session_key(session, buf, "<leader>dg", get_hunk, {
          silent = true,
          desc = "DiffBandit: get other side's hunk",
        })
        set_session_key(session, buf, "<leader>dp", put_hunk, {
          silent = true,
          desc = "DiffBandit: put hunk to other side",
        })
      end
    end
  end
  bind()

  -- An action refreshes the session and may swap in fresh pane buffers;
  -- rebind whenever that happens.
  local replace_sources = session.replace_sources
  if type(replace_sources) == "function" then
    session.replace_sources = function(self, ...)
      local result = replace_sources(self, ...)
      bind()
      return result
    end
  end
end

---Bind the diffget/diffput-style keys on a non-Git DiffBandit file session.
---Safe to call more than once: a later call only updates the edit callback.
---@param session table
---@param opts? { on_edit?: fun() }
function M.attach_keys(session, opts)
  if not (session and session.left_buf and session.right_buf) then
    return
  end
  opts = opts or {}
  session._hunk_on_edit = opts.on_edit or session._hunk_on_edit
  M.attach_git_keys(session)
end

---Open two real files in DiffBandit's own file view with editing enabled.
---@param left_path string
---@param right_path string
---@param opts? { folder_session?: table }
---@return table|nil session
function M.open_pair(left_path, right_path, opts)
  opts = opts or {}

  -- <Space> is the leader. DiffBandit's nowait toggle-stage (Git-only action)
  -- would swallow <leader>dg / <leader>dp, and this session has no staging.
  local state = require("diffbandit.state")
  local previous_config = state._config
  local config = vim.deepcopy(previous_config)
  config.actions = config.actions or {}
  config.actions.keys = config.actions.keys or {}
  config.actions.keys.toggle_stage = false
  state._config = config
  local opened, session, err = pcall(
    require("diffbandit").files,
    left_path,
    right_path,
    { editable_left = true }
  )
  state._config = previous_config
  if not opened then
    vim.notify("DiffBandit: " .. tostring(session), vim.log.levels.WARN)
    return nil
  end
  if not session then
    vim.notify("DiffBandit: " .. tostring(err), vim.log.levels.WARN)
    return nil
  end
  local folder = opts.folder_session
  if folder and type(session.autocmd_group) == "number" and session.right_buf then
    -- Since v0.5.0 a hunk action is an ordinary buffer edit; refresh the
    -- folder tree once the working-tree file is written.
    vim.api.nvim_create_autocmd("BufWritePost", {
      group = session.autocmd_group,
      buffer = session.right_buf,
      callback = function()
        if not folder.disposed then
          pcall(function()
            folder:refresh()
          end)
        end
      end,
    })
  end
  M.attach_keys(session, {
    on_edit = function()
      if folder and not folder.disposed then
        pcall(function()
          folder:refresh()
        end)
      end
    end,
  })
  return session
end

---Explain why a one-sided row's detail is read-only instead of letting the
---global :diffget / :diffput mappings fail with "not in diff mode".
---@param session table
local function bind_readonly_notice(session)
  if not (session and session.left_buf and session.right_buf) then
    return
  end
  local function notice()
    vim.notify(
      "DiffBandit: this file exists on only one side; edit/dg/dp need both sides",
      vim.log.levels.INFO
    )
  end
  for _, buf in ipairs({ session.left_buf, session.right_buf }) do
    if buf and vim.api.nvim_buf_is_valid(buf) then
      set_session_key(session, buf, "<leader>dg", notice, { silent = true })
      set_session_key(session, buf, "<leader>dp", notice, { silent = true })
    end
  end
end

---Give a folder session's file rows an editable detail view. Rows that exist
---on only one side keep the default read-only child diff (DiffBandit's file
---session needs a real file on both sides).
---@param session table DiffBandit folder session
function M.attach_folder(session)
  if not session or session._editable_detail or session._custom_detail then
    return
  end
  local previous = session.open_file_diff
  if type(previous) ~= "function" then
    return
  end
  session._editable_detail = true
  session.open_file_diff = function(self, row, context, ...)
    local left_path = row.left and row.left.path
    local right_path = row.right and row.right.path
    local uv = vim.uv or vim.loop
    if left_path and right_path and uv.fs_stat(left_path) and uv.fs_stat(right_path) then
      local detail = M.open_pair(left_path, right_path, { folder_session = self })
      if detail then
        return detail
      end
    end
    local child = previous(self, row, context, ...)
    if child and child.tabpage then
      bind_readonly_notice(child)
      -- One-sided rows (added / deleted) come back through DiffBandit's own
      -- start_folder_file_diff, bypassing the public-API wrappers in
      -- lua/plugins/diffbandit.lua that set this flag, so set it here too.
      pcall(vim.api.nvim_tabpage_set_var, child.tabpage, "diffbandit_no_outline", true)
    end
    return child
  end
end

return M
