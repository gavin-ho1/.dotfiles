return {
  "toppair/peek.nvim",
  ft = "markdown", -- only load for markdown buffers
  build = "deno task --quiet build:fast",
  config = function()
    require("peek").setup({
      app = "webview",
    })

    vim.api.nvim_create_user_command("PeekOpen", require("peek").open, {})
    vim.api.nvim_create_user_command("PeekClose", require("peek").close, {})

    vim.api.nvim_create_autocmd("FileType", {
      pattern = "markdown",
      callback = function(ev)
        vim.keymap.set("n", "<leader>mp", function()
          if require("peek").is_open() then
            require("peek").close()
          else
            require("peek").open()
          end
        end, { buffer = ev.buf, desc = "Toggle Markdown Preview" })
      end,
    })
  end,
}
