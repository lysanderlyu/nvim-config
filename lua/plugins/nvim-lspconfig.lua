local function on_attach_common(client, bufnr)
    local opts = { noremap=true, silent=true, buffer=bufnr }

    -- Go to definition
    -- vim.keymap.set('n', '<leader>ls', vim.lsp.buf.definition, opts)
    vim.keymap.set("n", "<leader>ls", function()
        local params = vim.lsp.util.make_position_params()
        vim.lsp.buf_request(0, "textDocument/definition", params, function(err, result, ctx, _)
            if err or not result or vim.tbl_isempty(result) then
                print("Definition not found")
                return
            end
    
            local def = result[1]
            -- Open in horizontal split
            vim.cmd("vsplit")  -- horizontal split
            vim.lsp.util.jump_to_location(def, "utf-8")
        end)
    end, vim.tbl_extend("force", opts, { desc = "LSP: Go to definition" }))

    -- Go to implementation
    vim.keymap.set("n", "<leader>li", function()
        local params = vim.lsp.util.make_position_params()
        vim.lsp.buf_request(0, "textDocument/implementation", params, function(err, result, ctx, _)
            if err or not result or vim.tbl_isempty(result) then
                print("Implementation not found")
                return
            end
    
            local impl = result[1]  -- pick the first implementation
            -- Open in horizontal split (top/bottom)
            vim.cmd("vsplit")
            vim.lsp.util.jump_to_location(impl, "utf-8")
        end)
    end, vim.tbl_extend("force", opts, { desc = "LSP: Go to implementation" }))

    -- Show references
    vim.keymap.set('n', '<leader>lr', vim.lsp.buf.references,
        vim.tbl_extend("force", opts, { desc = "LSP: References" }))

    -- Code action
    vim.keymap.set("n", "<leader>la", function() vim.lsp.buf.code_action() end,
        vim.tbl_extend("force", opts, { desc = "LSP: Code action" }))

    -- Diagnostics
    vim.keymap.set('n', '<leader>ld', vim.diagnostic.open_float,
        vim.tbl_extend("force", opts, { desc = "LSP: Diagnostics float" }))
    vim.keymap.set('n', '[d', vim.diagnostic.goto_prev,
        vim.tbl_extend("force", opts, { desc = "Diagnostic: Previous" }))
    vim.keymap.set('n', ']d', vim.diagnostic.goto_next,
        vim.tbl_extend("force", opts, { desc = "Diagnostic: Next" }))
    vim.keymap.set('n', '<leader>ll', function()
        vim.diagnostic.setloclist({ open = true, severity = { vim.diagnostic.severity.WARN, vim.diagnostic.severity.ERROR } })
    end, vim.tbl_extend("force", opts, { desc = "LSP: Diagnostics to location list" }))

    -- Hover documentation
    vim.keymap.set('n', 'K', vim.lsp.buf.hover,
        vim.tbl_extend("force", opts, { desc = "LSP: Hover documentation" }))

    -- Rename symbol
    vim.keymap.set('n', '<leader>ln', vim.lsp.buf.rename,
        vim.tbl_extend("force", opts, { desc = "LSP: Rename symbol" }))

    -- Signature help in insert mode
    vim.keymap.set('i', '<C-k>', vim.lsp.buf.signature_help,
        vim.tbl_extend("force", opts, { desc = "LSP: Signature help" }))
end

return {
  {
    "neovim/nvim-lspconfig",
    lazy = false,
    config = function()
        local servers = { 
        "clangd",                   -- clang
        "cmake",                    -- cmake
        "vimls",                    -- vimls
        "pyright",                  -- Python
        "bashls",                   -- Bash
        -- "jdtls",                    -- Java (disabled)
        "lua_ls",                   -- Lua
        "jsonls",                   -- JSON
        "yamlls",                   -- yaml
        "html",                     -- HTML
        "rust_analyzer",            -- Rust
        "kotlin_language_server",   -- Kotlin
        "arduino_language_server",  -- Arduino
        "bitbake_language_server",  -- Bitbake
        "dockerls",                 -- Docker
        "sqlls",                    -- Sql
        "systemd_lsp",              -- Systemd
        }
        -- Register BitBake LSP
        vim.lsp.config("bitbake_language_server", {
            cmd = { 
                    "node", 
                    vim.env.HOME .. "/.local/share/nvim/mason/bin/language-server-bitbake", 
                    "--stdio" 
                },
        })

        -- Skip fugitive:// (and other non-file URIs): clangd only accepts file://
        local function root_dir_skip_special_uri(markers)
          return function(bufnr, on_dir)
            local name = vim.api.nvim_buf_get_name(bufnr)
            if name:match("^%a+://") then
              return
            end
            on_dir(vim.fs.root(bufnr, markers or { ".git" }))
          end
        end

        for _, server in ipairs(servers) do
            local markers = vim.lsp.config[server].root_markers
            vim.lsp.config(server, {
                on_attach = on_attach_common,
                root_dir = root_dir_skip_special_uri(markers),
            })
            vim.lsp.enable(server)
        end
    end,
  }
}
