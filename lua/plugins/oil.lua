-- oil.nvim: edit a directory like a buffer, :w commits the changes
return {
  {
    "stevearc/oil.nvim",
    -- README: lazy-loading oil is not recommended
    lazy = false,
    dependencies = { "nvim-tree/nvim-web-devicons" },
    opts = {
      columns = { "icon", "permissions", "size", "mtime" },
      -- Let nvim-tree take over :edit <dir> / nvim . (its hijack_directories
      -- is on); oil is still reachable with O / :Oil / :e oil://<dir>
      default_file_explorer = false,
    },
  },
}
