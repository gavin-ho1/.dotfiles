return {
  "lervag/vimtex",
  lazy = false,
  init = function()
    vim.g.vimtex_view_method = "skim"
    vim.g.vimtex_quickfix_mode = 0
    vim.g.vimtex_compiler_method = "latexmk"

    vim.g.vimtex_view_skim_sync = 1
    vim.g.vimtex_view_skim_activate = 1
  end,
  config = function()
    -- Socket for Skim inverse search
    local nvim_socket = "/tmp/nvimsocket"

    vim.api.nvim_create_autocmd("FileType", {
      pattern = "tex",
      callback = function()
        pcall(vim.fn.serverstart, nvim_socket)
      end,
    })

    vim.api.nvim_create_autocmd("VimLeavePre", {
      callback = function()
        pcall(vim.fn.serverstop, nvim_socket)
        pcall(vim.fn.delete, nvim_socket)

        pcall(vim.cmd, "VimtexStopAll")

        vim.fn.jobstart({
          "osascript",
          "-e",
          'tell application "Skim" to close (every document)',
        }, { detach = true })
      end,
    })
  end,
}
