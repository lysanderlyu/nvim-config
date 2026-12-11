-- Editable two-buffer diff for <leader>;d.
--
-- DiffBandit's own buffers() session renders the left side as a read-only
-- snapshot: the pane holds a scratch `nofile` buffer, so edits are impossible
-- and `u` is bound to DiffBanditUndo (hunk-action undo) instead of buffer
-- undo. For a plain "diff these two windows" review we want both sides to be
-- ordinary editable buffers, with a normal undo timeline.
--
-- This starts the same session but swaps the left pane onto the real buffer,
-- keeps the diff model in sync with it, and maps `u` to real undo. The right
-- side already works that way in buffers sessions.
local M = {}

-- Require the plugin first: lazy.nvim runs its setup() (and our config
-- wrappers) when the module is loaded.
require("diffbandit")

local state = require("diffbandit.state")
local Session = require("diffbandit.session")
local document = require("diffbandit.util.document")
local layout = require("diffbandit.util.layout")
local source_mod = require("diffbandit.util.source")
local ui = require("diffbandit.util.ui")

local function editable_source(bufnr)
  local source = source_mod.from_buffer(bufnr)
  source.editable = {
    target = "buffer",
    bufnr = bufnr,
    path = source.path,
  }
  return source
end

local function undo_key(session)
  local keys = ((session.config or {}).actions or {}).keys or {}
  if keys.undo == nil then
    return "u"
  end
  return keys.undo
end

-- Immediate re-diff after the editable left buffer changed (mirrors
-- Session:refresh_editable_right, which only knows about the right pane).
local function refresh_left(session)
  if session.disposed or not (session.left and session.left.editable) then
    return
  end
  ui.cancel_schedule_once(session, "editable_left_refresh_scheduled")
  document.refresh_source_from_editable(session.left)
  session:replace_sources({
    left = session.left,
    right = session.right,
  }, {
    preserve_view = true,
    chunk_position = "preserve",
    preferred_chunk = session.current_chunk,
  })
end

local function request_left_refresh(session)
  if session.disposed or not (session.left and session.left.editable) then
    return
  end
  local ui_cfg = (session.config or {}).ui or {}
  local delay = tonumber(ui_cfg.edit_refresh_debounce_ms)
  if delay == nil then
    delay = 150
  end
  ui.reschedule_once(session, "editable_left_refresh_scheduled", function()
    refresh_left(session)
  end, delay)
end

-- `u` in the left pane: undo the real buffer edit, not a DiffBandit action.
local function undo_left(session)
  local buf = session.left_buf
  if not (buf and vim.api.nvim_buf_is_valid(buf)) then
    return
  end
  local before = vim.api.nvim_buf_get_changedtick(buf)
  local ok = pcall(vim.cmd, "silent undo")
  if not ok then
    return
  end
  local after = vim.api.nvim_buf_get_changedtick(buf)
  if after == before then
    return
  end
  -- TextChanged may fire after this returns; suppress that tick so the undo
  -- is not immediately re-diffed twice (same trick as the right pane).
  session.suppress_left_textchanged_tick = after
  refresh_left(session)
end

local function bind_left_autocmds(session)
  local group = session.autocmd_group
  local buf = session.left_buf
  if not (group and buf and vim.api.nvim_buf_is_valid(buf)) then
    return
  end
  if not (session.left and session.left.editable) then
    return
  end

  vim.api.nvim_create_autocmd("TextChangedI", {
    group = group,
    buffer = buf,
    callback = function()
      if not session.disposed then
        document.refresh_source_from_editable(session.left)
      end
    end,
  })

  vim.api.nvim_create_autocmd("TextChanged", {
    group = group,
    buffer = buf,
    callback = function()
      if session.disposed then
        return
      end
      local tick = vim.api.nvim_buf_get_changedtick(buf)
      if session.suppress_left_textchanged_tick == tick then
        session.suppress_left_textchanged_tick = nil
        return
      end
      request_left_refresh(session)
    end,
  })

  vim.api.nvim_create_autocmd("InsertLeave", {
    group = group,
    buffer = buf,
    callback = function()
      if not session.disposed then
        request_left_refresh(session)
      end
    end,
  })

  vim.api.nvim_create_autocmd("BufWritePost", {
    group = group,
    buffer = buf,
    callback = function()
      if not session.disposed then
        refresh_left(session)
      end
    end,
  })

  vim.api.nvim_create_autocmd("BufEnter", {
    group = group,
    buffer = buf,
    callback = function()
      if not session.disposed then
        document.ensure_language_features(buf, session.left.filetype)
      end
    end,
  })
end

-- DiffBandit disables diagnostics for snapshot panes (ensure_syntax_features).
-- Our left pane is the user's real buffer, also shown in the original tab, so
-- put its diagnostics back unless they were disabled beforehand.
local function restore_left_diagnostics(session)
  if session._left_diagnostics_enabled == false then
    return
  end
  if type(vim.diagnostic.enable) ~= "function" then
    return
  end
  if session.left_buf and vim.api.nvim_buf_is_valid(session.left_buf) then
    pcall(vim.diagnostic.enable, true, { bufnr = session.left_buf })
  end
end

-- Hook the session methods before the pane swap so the swap's
-- replace_sources() (which re-runs render/setup_autocmds/setup_keymaps) picks
-- up the editable left side.
local function install(session)
  local render = session.render
  session.render = function(self, ...)
    local result = render(self, ...)
    -- apply_buffer_lines() makes the left pane read-only on structural
    -- repaints; the real buffer must stay editable.
    if self.left and self.left.editable and vim.api.nvim_buf_is_valid(self.left_buf) then
      pcall(vim.api.nvim_set_option_value, "modifiable", true, { buf = self.left_buf })
    end
    return result
  end

  local setup_autocmds = session.setup_autocmds
  session.setup_autocmds = function(self)
    setup_autocmds(self)
    bind_left_autocmds(self)
    -- ensure_syntax_features() runs just before this and disabled them.
    restore_left_diagnostics(self)
  end

  local setup_keymaps = session.setup_keymaps
  session.setup_keymaps = function(self)
    setup_keymaps(self)
    local lhs = undo_key(self)
    if lhs and self.left and self.left.editable
        and self.left_buf and vim.api.nvim_buf_is_valid(self.left_buf) then
      self:set_buffer_keymap("n", self.left_buf, lhs, function()
        undo_left(self)
      end, { nowait = true, noremap = true, silent = true })
    end
  end

  local dispose = session.dispose
  session.dispose = function(self)
    if not self.disposed and self.left and self.left.editable
        and self.left_buf and vim.api.nvim_buf_is_valid(self.left_buf) then
      self:clear_buffer_paint_namespaces(self.left_buf)
      restore_left_diagnostics(self)
    end
    return dispose(self)
  end
end

local function make_left_editable(session, bufnr)
  local old_left = session.left_buf
  local left_win = session.left_win

  -- Record the pre-session diagnostic state; the rebuild below disables them.
  if type(vim.diagnostic.is_enabled) == "function" then
    local ok, enabled = pcall(vim.diagnostic.is_enabled, { bufnr = bufnr })
    if ok then
      session._left_diagnostics_enabled = enabled
    end
  end

  -- The old pane's BufWipeout hook calls dispose(); keep the scratch buffer
  -- alive until setup_autocmds() below has dropped that hook.
  if old_left and vim.api.nvim_buf_is_valid(old_left) and old_left ~= bufnr then
    pcall(vim.api.nvim_set_option_value, "bufhidden", "hide", { buf = old_left })
  end

  session.left_buf = bufnr
  session.preserve_left_buffer_lines = true

  pcall(vim.api.nvim_set_option_value, "modifiable", true, { buf = bufnr })
  pcall(vim.api.nvim_set_option_value, "bufhidden", "hide", { buf = bufnr })
  if session.left.filetype and session.left.filetype ~= "" then
    pcall(vim.api.nvim_set_option_value, "filetype", session.left.filetype, { buf = bufnr })
  end

  document.refresh_source_from_editable(session.left)

  if left_win and vim.api.nvim_win_is_valid(left_win) then
    vim.api.nvim_win_set_buf(left_win, bufnr)
    -- Window-local options can revert when the displayed buffer changes.
    for name, value in pairs(layout.win_opts.source()) do
      pcall(vim.api.nvim_set_option_value, name, value, { win = left_win })
    end
  end

  -- Repaint the diff onto the real buffer; this also re-creates the session
  -- autocmds/keymaps against the swapped-in buffer.
  session:replace_sources({
    left = session.left,
    right = session.right,
  }, {
    preserve_view = true,
    chunk_position = "preserve",
    preferred_chunk = session.current_chunk,
  })

  if old_left and old_left ~= bufnr and vim.api.nvim_buf_is_valid(old_left) then
    pcall(vim.api.nvim_buf_delete, old_left, { force = true })
  end
end

---Diff two real buffers with both panes editable.
---@param left_bufnr integer
---@param right_bufnr integer
---@param opts? table
---@return table|nil session
function M.open(left_bufnr, right_bufnr, opts)
  opts = opts or {}
  local session, err = Session.start({
    left = editable_source(left_bufnr),
    right = editable_source(right_bufnr),
  }, state.get_config(), opts)
  if not session then
    return nil, err
  end
  state.register(session)

  -- Aerial's auto outline would split the curated layout (see plugins/aerial).
  if session.tabpage and vim.api.nvim_tabpage_is_valid(session.tabpage) then
    pcall(vim.api.nvim_tabpage_set_var, session.tabpage, "diffbandit_no_outline", true)
  end

  install(session)
  make_left_editable(session, left_bufnr)

  -- Hunk get/put keys bind to session.left_buf, so attach them after the swap.
  local ok, detail = pcall(require, "utils.diffbandit_detail")
  if ok and type(detail) == "table" then
    detail.attach_keys(session)
  end
  return session
end

return M
