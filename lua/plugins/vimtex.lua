return {
  {
    "lervag/vimtex",
    ft = "tex",
    init = function()
      -- mapleader is already set to <Space> in options.lua; use it explicitly
      -- so the vimtex maps are stable even before VeryLazy/which-key loads.
      vim.g.vimtex_mappings_prefix = "<leader>l"
      -- macOS: Skim supports SyncTeX forward/backward search.
      vim.g.vimtex_view_method = "skim"
      -- TeX Live Basic does not ship latexmk; ~/bin/latexmk is a copy of
      -- CTAN's support/latexmk/latexmk.pl (in PATH).
      vim.g.vimtex_compiler_method = "latexmk"
    end,
  },
}
