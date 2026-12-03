return {
  {
    "nvim-lualine/lualine.nvim",
    config = function()
      local theme = require("configs.lualine.lualine-theme").dim_tabs

      -- Winbar function/class breadcrumb. Global switch for this Neovim run,
      -- off by default; <leader>uo toggles it for every window/tab.
      local show_code_context = false

      -- Treesitter-based function/class context
      local function current_code_context()
        if not show_code_context then
          return ""
        end
        local ok, node = pcall(vim.treesitter.get_node)
        if not ok or not node then return "" end

        local bufnr = vim.api.nvim_get_current_buf()
        local context = {}

        -- Most grammars expose the name directly, but C-family declarations
        -- only have it at the bottom of the declarator chain, e.g.
        --   uint8_t                         <- return type on its own line
        --   foo(...) { ... }                <- function_declarator > identifier
        -- so the first line of the node text is just "uint8_t".
        local function node_name(n)
          local name = n:field("name")[1]
          if name then
            local text_ok, text = pcall(vim.treesitter.get_node_text, name, bufnr)
            if text_ok and text then return text:match("^[^\n]*") end
          end

          local decl = n:field("declarator")[1]
          while decl do
            local inner = decl:field("declarator")[1]
            if not inner then break end
            decl = inner
          end
          if decl then
            local text_ok, text = pcall(vim.treesitter.get_node_text, decl, bufnr)
            if text_ok and text then return text:match("^[^\n]*") end
          end

          local text_ok, text = pcall(vim.treesitter.get_node_text, n, bufnr)
          if text_ok and text then return text:match("^[^\n]*") end
        end

        while node do
          local type = node:type()
          if type:match("function") or type:match("method") or type:match("class") or type:match("module") then
            local name = node_name(node)
            if name and name ~= "" then
              table.insert(context, 1, name)  -- insert at front for top-down order
            end
          end
          node = node:parent()
        end

        if #context > 0 then
          return table.concat(context, " → ")
        end
        return ""
      end

      local function get_smart_path()
        local filepath = vim.api.nvim_buf_get_name(0)
          if filepath == "" then return "[No Name]" end
        
          local home = os.getenv("HOME")
          local display_path = ""
        
          -- Check if the file is under the home directory
          if filepath:find(home, 1, true) == 1 then
            -- Show path starting with ~/
            display_path = vim.fn.fnamemodify(filepath, ":~")
          else
            -- Show path relative to the Current Working Directory
            display_path = vim.fn.fnamemodify(filepath, ":.")
          end
        
          -- Append file status
          if vim.bo.modified then
            display_path = display_path .. " [+]"
          elseif vim.bo.readonly then
            display_path = display_path .. " [RO]"
          end
        
          return display_path
      end

      require("lualine").setup {
        options = {
          theme = theme,
        },
        refresh = {
          statusline = 1000,
          tabline = 1000,
          winbar = 1000,
          refresh_time = 16, -- ~60fps
          events = {
            'WinEnter',
            'BufEnter',
            'BufWritePost',
            'SessionLoadPost',
            'FileChangedShellPost',
            'VimResized',
            'Filetype',
            'CursorMoved',
            'CursorMovedI',
            'ModeChanged',
          },
        },
        tabline = {
          lualine_a = {
                {
                  'tabs',
                  show_filename_only = true,   -- Shows shortened names to fit more
                  hide_filename_extension = false,
                  show_modified_status = true,
                  mode = 2, -- 0: bufnr, 1: name, 2: name + bufnr, 3: name + index
                  max_length = vim.o.columns, -- Force it to use available width
                  filetypes_denylist = {'qf', 'packer'}, 
                  symbols = { modified = ' +', alternate_file = '#', directory = '' },
                }
              },
          lualine_b = {},
          lualine_c = {},
          lualine_x = {},
          lualine_y = {},
          lualine_z = {},
        },
        sections = {
          lualine_a = {'mode'},
          lualine_b = {'branch', 'diff', 'diagnostics'},
          lualine_c = {get_smart_path},
          lualine_x = {"os.date('%c')", 'data', 'encoding', 'fileformat', 'filetype'},
          lualine_y = {'progress'},
          lualine_z = {'location'}
        },
        winbar = {
          lualine_c = { current_code_context },  -- full code context in winbar
        },
        inactive_sections = {
          lualine_a = {},
          lualine_b = {},
          lualine_c = {'filename'},
          lualine_x = {'location'},
          lualine_y = {},
          lualine_z = {}
        },
      }

      -- Toggle the winbar breadcrumb globally for this Neovim session.
      vim.keymap.set("n", "<leader>uo", function()
        show_code_context = not show_code_context
        require("lualine").refresh({ place = { "winbar" }, scope = "all", force = true })
      end, { desc = "Toggle function/class context (global)" })

      -- Always show the tabline
      vim.o.showtabline = 2
    end,
  },
}

