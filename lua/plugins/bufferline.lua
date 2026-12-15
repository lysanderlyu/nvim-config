-- bufferline.lua
return {
  "akinsho/bufferline.nvim",
  version = "*",
  dependencies = { "nvim-tree/nvim-web-devicons" },

  config = function()
    -- Close a tab the way a browser does: when the closed buffer is the
    -- current one, focus the buffer to its left first (to its right for the
    -- first tab), so the close leaves us on the previous tab. Plain
    -- `:bdelete` jumps to the alternate buffer instead.
    local function close_buffer(bufnr)
      bufnr = bufnr or vim.api.nvim_get_current_buf()
      if bufnr == vim.api.nvim_get_current_buf() then
        local ok, info = pcall(function()
          return require("bufferline").get_elements()
        end)
        if ok then
          for i, element in ipairs(info.elements) do
            if element.id == bufnr then
              local target = info.elements[i - 1] or info.elements[i + 1]
              if target then
                if info.mode == "tabs" then
                  vim.api.nvim_set_current_tabpage(target.id)
                else
                  vim.api.nvim_set_current_buf(target.id)
                end
              end
              break
            end
          end
        end
      end
      vim.cmd("bdelete! " .. bufnr)
    end

    require("bufferline").setup({
      options = {
        mode = "buffers",
        numbers = "none",
        diagnostics = "nvim_lsp",

        -- Integrate with Nvim-tree
        offsets = {
          {
            filetype = "NvimTree",
            text = "File Explorer",
            highlight = "Directory",
            text_align = "left",
            separator = true,  -- Add a vertical line between tree and tabs
          },
        },

        show_buffer_close_icons = true,
        show_close_icon = false,
        always_show_bufferline = true,
        close_command = close_buffer,
        right_mouse_command = close_buffer,

        -- Optional styling
        separator_style = "slant",
      },
    })
  end,
}
