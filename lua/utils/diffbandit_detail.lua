-- Editable file details and hunk get/put keys for DiffBandit file sessions.
--
-- DiffBandit's own file session renders both panes and makes the right file
-- editable, but its hunk actions need a Git queue. For non-Git sessions
-- (folder diffs and A/B marked file pairs) these helpers add
-- <leader>dg / <leader>dp (and >> / <<) by copying the current hunk between
-- the two real files, writing the target side to disk and rebuilding the
-- view. Git sessions bind <leader>dg / <leader>dp to DiffBandit's own
-- direction-aware hunk actions instead.
local M = {}

local text = require("diffbandit.util.text")
local document = require("diffbandit.util.document")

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

---The hunk under the cursor (same window/meta lookup DiffBandit itself uses).
---@param session table
---@return table|nil hunk
---@return integer|nil chunk_index
local function active_hunk(session)
  if not (session and session.view) then
    return nil
  end
  local win = vim.api.nvim_get_current_win()
  local ok, cursor = pcall(vim.api.nvim_win_get_cursor, win)
  if ok then
    local row = cursor[1]
    for idx, meta in ipairs(session.view.line_meta or {}) do
      local matches = false
      if win == session.left_win or win == session.left_num_win then
        matches = meta.left_index == row
      elseif win == session.right_win or win == session.right_num_win then
        matches = meta.right_index == row
      elseif win == session.connector_win then
        matches = idx == row
      end
      if matches and meta.chunk then
        local chunk = session.view.chunks[meta.chunk]
        local hunk = chunk and session.hunks and session.hunks[chunk.index or meta.chunk]
        if hunk then
          return hunk, chunk.index or meta.chunk
        end
      end
    end
  end
  local index = session.current_chunk
  if index and index > 0 then
    local hunk = session.hunks and session.hunks[index]
    if hunk then
      return hunk, index
    end
  end
end

---@param hunk table
---@param side "left"|"right"
---@return integer start
---@return integer count
local function side_range(hunk, side)
  local range = hunk[side]
  return range.start, range.count
end

---Copy the active hunk from `source_side` into `target_side`, write the
---target file, and rebuild the session.
---@param session table
---@param source_side "left"|"right"
---@param target_side "left"|"right"
---@return boolean ok
local function apply_hunk(session, source_side, target_side)
  if not (session and session.left and session.right) then
    return false
  end
  if session.right.editable then
    -- Pick up unsaved edits before computing the hunk.
    document.refresh_source_from_editable(session.right)
  end
  if session.left.editable then
    -- <leader>;D keeps the left pane editable too.
    document.refresh_source_from_editable(session.left)
  end
  local hunk, chunk_index = active_hunk(session)
  if not hunk then
    vim.notify("DiffBandit: no current hunk", vim.log.levels.WARN)
    return false
  end

  local source = session[source_side]
  local target = session[target_side]
  for _, side in ipairs({ source, target }) do
    if side.binary_hidden or side.binary_hex or side.git_binary_hidden or side.git_binary_hex then
      vim.notify("DiffBandit: binary files cannot be applied", vim.log.levels.WARN)
      return false
    end
  end
  local s_start, s_count = side_range(hunk, source_side)
  local t_start, t_count = side_range(hunk, target_side)
  local replacement = text.copy_range(source.lines or {}, s_start, s_count)
  local next_text = text.to_text(
    text.replace_range(text.split_lines(target.text or ""), t_start, t_count, replacement)
  )
  local lines = text.split_lines(next_text)

  local target_editable_buf = target.editable and target.editable.bufnr
  if target_editable_buf and vim.api.nvim_buf_is_valid(target_editable_buf) then
    vim.api.nvim_buf_set_lines(target_editable_buf, 0, -1, false, lines)
  end

  -- Buffer-to-buffer sessions (<leader>;D) keep the edit in the buffer; only
  -- file sessions write the target to disk.
  local buffer_target = target.editable and target.editable.target == "buffer"
  if not buffer_target then
    local path = (target.editable and target.editable.path) or target.path
    if path and path ~= "" then
      vim.fn.mkdir(vim.fn.fnamemodify(path, ":h"), "p")
      local ok, err = pcall(vim.fn.writefile, lines, path)
      if not ok then
        vim.notify("DiffBandit: " .. tostring(err), vim.log.levels.WARN)
        return false
      end
    end
    if target_editable_buf and vim.api.nvim_buf_is_valid(target_editable_buf) then
      vim.bo[target_editable_buf].modified = false
    end
  end

  -- New source objects make replace_sources rebuild the diff model.
  local new_left = vim.tbl_extend("force", {}, session.left)
  new_left.lines = vim.deepcopy(session.left.lines)
  if target_side == "left" then
    new_left.lines = lines
    new_left.text = next_text
  end
  local new_right = vim.tbl_extend("force", {}, session.right)
  new_right.lines = vim.deepcopy(session.right.lines)
  if target_side == "right" then
    new_right.lines = lines
    new_right.text = next_text
  end
  session:replace_sources({ left = new_left, right = new_right }, {
    preserve_view = true,
    chunk_position = "preserve",
    preferred_chunk = chunk_index,
  })
  return true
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
  if session._file_hunk_keys then
    return
  end
  session._file_hunk_keys = true
  local function focused_side()
    local buf = vim.api.nvim_get_current_buf()
    if buf == session.right_buf then
      return "right"
    elseif buf == session.left_buf then
      return "left"
    end
  end
  local function apply(source_side, target_side)
    if apply_hunk(session, source_side, target_side) and session._hunk_on_edit then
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
      apply("left", "right")
    elseif side == "left" then
      apply("right", "left")
    end
  end
  local function put_hunk()
    if not in_session_window(session) then
      vim.cmd("diffput")
      return
    end
    local side = focused_side()
    if side == "right" then
      apply("right", "left")
    elseif side == "left" then
      apply("left", "right")
    end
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
        set_session_key(session, buf, ">>", function()
          apply("left", "right")
        end, { silent = true, desc = "DiffBandit: apply left hunk to right" })
        set_session_key(session, buf, "<<", function()
          apply("right", "left")
        end, { silent = true, desc = "DiffBandit: apply right hunk to left" })
      end
    end
  end
  bind()

  -- replace_sources re-runs setup_keymaps, which rebinds the Git actions;
  -- re-apply ours after every rebuild.
  local replace_sources = session.replace_sources
  if type(replace_sources) == "function" then
    session.replace_sources = function(self, ...)
      local result = replace_sources(self, ...)
      bind()
      return result
    end
  end
end

---Bind get/put keys on a Git DiffBandit file session. DiffBandit renders its
---panes itself, so `:diffget` / `:diffput` cannot run; map the same keys to
---the direction-aware hunk action instead: get = other side -> focused side,
---put = focused side -> other side. `>>` / `<<` already do this natively.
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
  local opened, session, err = pcall(require("diffbandit").files, left_path, right_path)
  state._config = previous_config
  if not opened then
    vim.notify("DiffBandit: " .. tostring(session), vim.log.levels.WARN)
    return nil
  end
  if not session then
    vim.notify("DiffBandit: " .. tostring(err), vim.log.levels.WARN)
    return nil
  end
  M.attach_keys(session, {
    on_edit = function()
      local folder = opts.folder_session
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
    end
    return child
  end
end

return M
