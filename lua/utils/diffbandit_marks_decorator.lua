-- nvim-tree decorator that shows the DiffBandit A/B slot of a node as a sign
-- in the tree's sign column (far left), driven by utils.diffbandit_marks.
vim.api.nvim_set_hl(0, "DiffBanditMarkA", { link = "DiagnosticInfo", default = true })
vim.api.nvim_set_hl(0, "DiffBanditMarkB", { link = "DiagnosticWarn", default = true })

local Decorator = require("nvim-tree.api").Decorator

---@class (exact) DiffBanditMarkDecorator: nvim_tree.api.Decorator
---@field private icon_a nvim_tree.api.highlighted_string
---@field private icon_b nvim_tree.api.highlighted_string
local DiffBanditMarkDecorator = Decorator:extend()

function DiffBanditMarkDecorator:new()
  self.enabled = true
  self.highlight_range = "none"
  self.icon_placement = "signcolumn"

  self.icon_a = { str = "A", hl = { "DiffBanditMarkA" } }
  self.icon_b = { str = "B", hl = { "DiffBanditMarkB" } }
  self:define_sign(self.icon_a)
  self:define_sign(self.icon_b)
end

---@param node nvim_tree.api.Node
---@return nvim_tree.api.highlighted_string[]?
function DiffBanditMarkDecorator:icons(node)
  local slot = require("utils.diffbandit_marks").slot_for(node.absolute_path)
  if slot == "a" then
    return { self.icon_a }
  elseif slot == "b" then
    return { self.icon_b }
  end
end

return DiffBanditMarkDecorator
