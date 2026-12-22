local function on_attach_common(client, bufnr)
    local opts = { noremap=true, silent=true, buffer=bufnr }

    -- Go to definition
    -- vim.keymap.set('n', '<leader>ls', vim.lsp.buf.definition, opts)
    vim.keymap.set("n", "<leader>ls", function()
        local params = vim.lsp.util.make_position_params(0, client.offset_encoding)
        vim.lsp.buf_request(0, "textDocument/definition", params, function(err, result, ctx, _)
            if err or not result or vim.tbl_isempty(result) then
                print("Definition not found")
                return
            end
    
            local def = result[1]
            -- Open in horizontal split
            vim.cmd("vsplit")  -- horizontal split
            vim.lsp.util.show_document(def, client.offset_encoding, { focus = true })
        end)
    end, vim.tbl_extend("force", opts, { desc = "LSP: Go to definition" }))

    -- Go to implementation
    vim.keymap.set("n", "<leader>li", function()
        local params = vim.lsp.util.make_position_params(0, client.offset_encoding)
        vim.lsp.buf_request(0, "textDocument/implementation", params, function(err, result, ctx, _)
            if err or not result or vim.tbl_isempty(result) then
                print("Implementation not found")
                return
            end
    
            local impl = result[1]  -- pick the first implementation
            -- Open in horizontal split (top/bottom)
            vim.cmd("vsplit")
            vim.lsp.util.show_document(impl, client.offset_encoding, { focus = true })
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
        -- Not enabled automatically (e.g. jdtls comes from Homebrew on PATH).
        -- Turn one on for the current Neovim instance with Neovim's built-in
        -- `:lsp enable <server>` (e.g. `:lsp enable jdtls`).
        local opt_in_servers = { "jdtls" }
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

        -- Extra root markers on top of the nvim-lspconfig defaults.
        local extra_root_markers = {
            -- Android projects built without Gradle/Maven and not in git
            -- (e.g. a hand-written build.sh) only have AndroidManifest.xml.
            jdtls = { "AndroidManifest.xml" },
        }

        local function configure(server)
            local markers = vim.deepcopy(vim.lsp.config[server].root_markers or {})
            for _, marker in ipairs(extra_root_markers[server] or {}) do
                markers[#markers + 1] = marker
            end
            vim.lsp.config(server, {
                on_attach = on_attach_common,
                root_dir = root_dir_skip_special_uri(markers),
            })
        end

        -- Android projects built with a custom script (AndroidManifest.xml +
        -- build.sh, no Gradle/Maven) are imported by jdtls as invisible
        -- projects. Tell it where the sources and generated R.java live, and
        -- put the SDK's android.jar (and stubs sources) on the classpath.
        local function android_jdtls_settings(root)
            if not root then
                return nil
            end
            if vim.fn.filereadable(root .. "/AndroidManifest.xml") ~= 1 then
                return nil
            end
            local build_sh = root .. "/build.sh"
            local build_lines = {}
            local build_text = ""
            if vim.fn.filereadable(build_sh) == 1 then
                build_lines = vim.fn.readfile(build_sh)
                build_text = table.concat(build_lines, "\n")
            end

            local sdk
            for _, line in ipairs(build_lines) do
                sdk = line:match('^%s*SDK="([^"]+)"') or line:match("^%s*SDK=([^%s]+)")
                if sdk then
                    break
                end
            end
            sdk = sdk or vim.env.ANDROID_HOME or vim.env.ANDROID_SDK_ROOT
            if not sdk then
                return nil
            end

            local platform = build_text:match("platforms/android%-(%d+)")
            local platforms_dir = sdk .. "/platforms"
            local chosen = platforms_dir .. "/android-" .. (platform or "")
            if not platform or vim.fn.isdirectory(chosen) ~= 1 then
                local candidates = vim.fn.glob(platforms_dir .. "/android-*", false, true)
                table.sort(candidates)
                chosen = candidates[#candidates]
            end
            if not chosen then
                return nil
            end
            local jar = chosen .. "/android.jar"
            if vim.fn.filereadable(jar) ~= 1 then
                return nil
            end

            local referenced = { include = { jar } }
            -- Prefer real AOSP sources when available; fall back to the SDK stubs.
            -- Override with $ANDROID_AOSP_SRC if the tree lives elsewhere.
            local function usable_src(path)
                return path and path ~= ""
                    and (vim.fn.isdirectory(path) == 1 or vim.fn.filereadable(path) == 1)
            end
            local aosp_src = vim.env.ANDROID_AOSP_SRC
            if not usable_src(aosp_src) then
                local merged = "/Volumes/Apps/Android/aosp-src/aosp11-frameworks-base-java-src.zip"
                local core = "/Users/lysander/mnt/Android109/Work/rk3568-android11-kernel-4.19.193/frameworks/base/core/java"
                if usable_src(merged) then
                    aosp_src = merged
                elseif usable_src(core) then
                    aosp_src = core
                end
            end
            local stubs = chosen .. "/android-stubs-src.jar"
            if usable_src(aosp_src) then
                referenced.sources = { [jar] = aosp_src }
            elseif vim.fn.filereadable(stubs) == 1 then
                referenced.sources = { [jar] = stubs }
            end

            return {
                java = {
                    project = {
                        sourcePaths = { "src", "gen" },
                        outputPath = "build/classes",
                        referencedLibraries = referenced,
                    },
                    symbols = {
                        -- JDT LS omits method declarations from workspace/symbol
                        -- unless this preference is enabled.
                        includeSourceMethodDeclarations = true,
                    },
                },
            }
        end

        -- Python interpreter for pyright (project config > nearest .venv >
        -- ~/.venvs/pyright-fallback); see lua/utils/python_env.lua.
        vim.lsp.config("pyright", {
            before_init = function(_, config)
                local py = require("utils.python_env").for_pyright(config.root_dir)
                if not py then
                    return
                end
                config.settings.python = config.settings.python or {}
                config.settings.python.pythonPath = py
            end,
        })

        vim.lsp.config("jdtls", {
            -- Keep a settings table so before_init can fill it in place: the
            -- client copies config.settings into client.settings before
            -- running before_init, then sends it via
            -- workspace/didChangeConfiguration right after initialize.
            settings = {},
            before_init = function(_, config)
                local settings = android_jdtls_settings(config.root_dir)
                if not settings then
                    return
                end
                for key, value in pairs(settings) do
                    config.settings[key] = vim.tbl_deep_extend("force", config.settings[key] or {}, value)
                end
            end,
        })

        for _, server in ipairs(servers) do
            configure(server)
            vim.lsp.enable(server)
        end
        for _, server in ipairs(opt_in_servers) do
            configure(server)
        end

    end,
  }
}
