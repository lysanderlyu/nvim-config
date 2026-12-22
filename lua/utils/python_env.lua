-- Python interpreter discovery shared by pyright and <leader>rp.
-- pyright does not look for virtual environments on its own (with no
-- pythonPath it just calls `python3` from PATH), so resolve explicitly:
--   1. what the project declares (pyrightconfig.json / [tool.pyright])
--   2. nearest .venv / venv walking up the tree
--   3. catch-all venv for scripts and one-off files
local M = {}

M.fallback = vim.fn.expand("~/.venvs/pyright-fallback/bin/python")

local function executable(path)
  return type(path) == "string" and path ~= "" and vim.uv.fs_access(path, "X") == true
end

local function read_file(path)
  local f = io.open(path, "r")
  if not f then
    return nil
  end
  local text = f:read("*a")
  f:close()
  return text
end

local function absolute(root, p)
  if p:sub(1, 1) ~= "/" then
    p = root .. "/" .. p
  end
  return vim.fs.normalize(p)
end

-- pythonPath / venv named by the project's own pyright config, or nil.
function M.declared_python(root)
  if not root or root == "" then
    return nil
  end
  local cfg = read_file(root .. "/pyrightconfig.json")
  if cfg then
    local ok, data = pcall(vim.json.decode, cfg)
    if ok and type(data) == "table" then
      if type(data.pythonPath) == "string" then
        local p = absolute(root, data.pythonPath)
        if executable(p) then
          return p
        end
      end
      if type(data.venvPath) == "string" and type(data.venv) == "string" then
        local p = vim.fs.normalize(root .. "/" .. data.venvPath .. "/" .. data.venv .. "/bin/python")
        if executable(p) then
          return p
        end
      end
    end
  end
  local toml = read_file(root .. "/pyproject.toml")
  if toml then
    local section = toml:match("%[tool%.pyright%]([^%[]*)")
    if section then
      local p = section:match('pythonPath%s*=%s*"(.-)"') or section:match("pythonPath%s*=%s*'(.-)'")
      if p then
        p = absolute(root, p)
        if executable(p) then
          return p
        end
      end
      local venv_path = section:match('venvPath%s*=%s*"(.-)"') or section:match("venvPath%s*=%s*'(.-)'")
      local venv = section:match('venv%s*=%s*"(.-)"') or section:match("venv%s*=%s*'(.-)'")
      if venv_path and venv then
        local p = vim.fs.normalize(root .. "/" .. venv_path .. "/" .. venv .. "/bin/python")
        if executable(p) then
          return p
        end
      end
    end
  end
  return nil
end

-- True when the project pins its own python environment for pyright.
function M.declares_config(root)
  if not root or root == "" then
    return false
  end
  if vim.fn.filereadable(root .. "/pyrightconfig.json") == 1 then
    return true
  end
  local toml = read_file(root .. "/pyproject.toml")
  return toml ~= nil and toml:find("%[tool%.pyright") ~= nil
end

function M.nearest_venv(dir)
  if not dir or dir == "" then
    return nil
  end
  while dir and dir ~= "/" do
    for _, name in ipairs({ ".venv", "venv" }) do
      local py = dir .. "/" .. name .. "/bin/python"
      if executable(py) then
        return py
      end
    end
    local parent = vim.fs.dirname(dir)
    if not parent or parent == dir then
      break
    end
    dir = parent
  end
  return nil
end

function M.fallback_python()
  if executable(M.fallback) then
    return M.fallback
  end
  return nil
end

-- What pyright should be told: python.pythonPath. nil = leave alone so
-- pyright reads the project's own pyrightconfig.json / pyproject.toml.
function M.for_pyright(root)
  if M.declares_config(root) then
    return nil
  end
  return M.nearest_venv(root) or M.fallback_python()
end

-- Interpreter to actually run a file with (same order as pyright).
function M.resolve_for_file(file)
  local dir = vim.fs.dirname(file)
  local root = vim.fs.root(file, {
    "pyrightconfig.json",
    "pyproject.toml",
    "setup.py",
    "setup.cfg",
    "requirements.txt",
    "Pipfile",
    ".git",
  })
  for _, cand in ipairs({ root, dir }) do
    local py = M.declared_python(cand)
    if py then
      return py
    end
  end
  return M.nearest_venv(dir) or M.fallback_python()
end

return M
