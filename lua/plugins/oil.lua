-- oil.nvim: edit a directory like a buffer, :w commits the changes
return {
  {
    "stevearc/oil.nvim",
    -- README: lazy-loading oil is not recommended
    lazy = false,
    dependencies = { "nvim-tree/nvim-web-devicons" },
    opts = {
      columns = { "icon", "permissions" },
      -- :e <dir> / nvim . open oil (netrw is already disabled by nvim-tree)
      default_file_explorer = true,
    },
  },
}
