return{
    {
        "rust-lang/rust.vim",
        ft = "rust",  -- load only for Rust files
        config = function()
            -- Optional key mappings
            vim.keymap.set("n", "<leader>rb", ":!cargo build<CR>", { silent = true, desc = "Cargo: build" })
            vim.keymap.set("n", "<leader>rr", ":!cargo run<CR>", { silent = true, desc = "Cargo: run" })
            vim.keymap.set("n", "<leader>rt", ":!cargo test<CR>", { silent = true, desc = "Cargo: test" })
            vim.keymap.set("n", "<leader>rc", ":!cargo clean<CR>", { silent = true, desc = "Cargo: clean" })
            vim.keymap.set("n", "<leader>rf", ":RustFmt<CR>", { silent = true, desc = "Rust: format with RustFmt" })
        end
    }
}
