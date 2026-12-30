-- Inline PlantUML preview for standalone *.puml files (snacks.image).
--
-- Snacks only knows how to find images inside documents through treesitter
-- queries, and there is no plantuml treesitter parser. We reuse the same
-- doc/inline/placement pipeline by feeding it synthetic matches: each
-- @startuml ... @enduml block is cached as its own .puml file (content hash)
-- and rendered as a chart right below the block's @startuml line. Splitting
-- the blocks also means a multi-diagram .puml renders every diagram, not
-- just the first PNG produced by plantuml.
--
-- Cached sources only change on write, so typing does not spawn plantuml on
-- every keystroke; :w renders the new version.
local M = {}

local function cache_dir()
  return require("snacks.image").config.cache .. "/puml"
end

--- Split buffer lines into @startuml..@enduml blocks. Files without any
--- @startuml marker are treated as a single block spanning the buffer.
local function split_blocks(lines)
  local blocks = {}
  local current ---@type { start_line: number, lines: string[] }?
  for i, line in ipairs(lines) do
    if line:match("^%s*@startuml") then
      current = { start_line = i, lines = { line } }
    elseif current then
      current.lines[#current.lines + 1] = line
      if line:match("^%s*@enduml") then
        blocks[#blocks + 1] = { start_line = current.start_line, content = table.concat(current.lines, "\n") }
        current = nil
      end
    end
  end
  if current then
    blocks[#blocks + 1] = { start_line = current.start_line, content = table.concat(current.lines, "\n") }
  end
  if #blocks == 0 then
    local content = table.concat(lines, "\n")
    if content:match("%S") then
      blocks[1] = { start_line = 1, content = content }
    end
  end
  return blocks
end

local function block_start_lines(lines)
  local starts = {}
  for i, line in ipairs(lines) do
    if line:match("^%s*@startuml") then
      starts[#starts + 1] = i
    end
  end
  if #starts == 0 and #lines > 0 then
    starts[1] = 1
  end
  return starts
end

--- Cache the current buffer's diagram blocks and remember their paths.
---@param buf integer
function M.sync(buf)
  local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
  local blocks = split_blocks(lines)
  if #blocks == 0 then
    vim.b[buf].snacks_puml_srcs = nil
    vim.b[buf].snacks_puml_src = nil
    vim.b[buf].snacks_puml_signature = nil
    return
  end
  local dir = cache_dir()
  vim.fn.mkdir(dir, "p")
  local srcs = {}
  for i, block in ipairs(blocks) do
    local hash = vim.fn.sha256(block.content):sub(1, 16)
    local src = dir .. "/" .. hash .. ".puml"
    if vim.fn.filereadable(src) == 0 then
      local fd = assert(io.open(src, "w"))
      fd:write(block.content .. "\n")
      fd:close()
    end
    srcs[i] = src
  end
  local signature = table.concat(srcs, ",")
  if vim.b[buf].snacks_puml_signature ~= signature then
    -- Content changed on write: drop old placements so inline.update() does
    -- not leave stale extmarks behind when the anchors are off-screen.
    if vim.b[buf].snacks_puml_signature then
      pcall(function()
        require("snacks.image.placement").clean(buf)
      end)
    end
    vim.b[buf].snacks_puml_srcs = srcs
    vim.b[buf].snacks_puml_src = srcs[1]
    vim.b[buf].snacks_puml_signature = signature
  end
end

--- Attach the inline image handler to a plantuml buffer.
---@param buf integer
function M.attach(buf)
  if not vim.api.nvim_buf_is_valid(buf) or vim.bo[buf].filetype ~= "plantuml" then
    return
  end
  M.sync(buf)
  require("snacks.image").doc.attach(buf)
end

function M.setup()
  if M._did then
    return
  end
  M._did = true
  local doc = require("snacks.image").doc
  local orig_find = doc.find
  doc.find = function(buf, cb, opts)
    if vim.api.nvim_buf_is_valid(buf) and vim.bo[buf].filetype == "plantuml" then
      local srcs = vim.b[buf].snacks_puml_srcs
      if not srcs then
        M.sync(buf)
        srcs = vim.b[buf].snacks_puml_srcs
      end
      if not srcs or #srcs == 0 then
        return cb({})
      end
      local lines = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
      local starts = block_start_lines(lines)
      local matches = {}
      for i, src in ipairs(srcs) do
        if vim.fn.filereadable(src) == 1 then
          local line_no = starts[i] or starts[#starts] or 1
          local text = lines[line_no] or ""
          matches[#matches + 1] = {
            id = "puml:" .. src,
            lang = "plantuml",
            src = src,
            ext = "chart.puml",
            type = "chart",
            pos = { line_no, 1 },
            range = { line_no, 1, line_no, #text },
          }
        end
      end
      return cb(matches)
    end
    return orig_find(buf, cb, opts)
  end

  local group = vim.api.nvim_create_augroup("puml_preview", { clear = true })
  vim.api.nvim_create_autocmd("FileType", {
    group = group,
    pattern = "plantuml",
    callback = function(ev)
      vim.schedule(function()
        M.attach(ev.buf)
      end)
    end,
  })
  vim.api.nvim_create_autocmd("BufWritePost", {
    group = group,
    pattern = "*.puml,*.plantuml,*.pu,*.uml,*.iuml",
    callback = function(ev)
      if vim.bo[ev.buf].filetype == "plantuml" then
        M.sync(ev.buf)
      end
    end,
  })
  -- Standalone file passed on the command line may get its FileType before
  -- this config runs.
  vim.api.nvim_create_autocmd("VimEnter", {
    group = group,
    once = true,
    callback = function()
      for _, buf in ipairs(vim.api.nvim_list_bufs()) do
        if vim.api.nvim_buf_is_valid(buf) and vim.bo[buf].filetype == "plantuml" then
          M.attach(buf)
        end
      end
    end,
  })
end

return M
