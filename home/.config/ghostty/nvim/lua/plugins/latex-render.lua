-- Render LaTeX math inside markdown with snacks.image
return {
  {
    "folke/snacks.nvim",
    opts = {
      image = {
        enabled = true,
        -- image.nvim handles image files
        formats = {},
        doc = {
          enabled = true,
          inline = true,
        },
        math = {
          enabled = true,
          latex = {
            font_size = "normalsize",
          },
        },
      },
    },
  },
  {
    "nvim-treesitter/nvim-treesitter",
    opts = { ensure_installed = { "latex" } },
  },
  {
    "MeanderingProgrammer/render-markdown.nvim",
    opts = { latex = { enabled = false } },
  },
  {
    "3rd/image.nvim",
    opts = {
      integrations = { markdown = { enabled = false } },
    },
  },
}
