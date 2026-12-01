return {
  -- Lualine
  {
    "nvim-lualine/lualine.nvim",
    opts = function(_, opts)
      opts.options.theme = "kanagawa"
    end,
  },
  -- Bufferline
  {
    "akinsho/bufferline.nvim",
    opts = {
      options = {
        mode = "tabs",
        separator_style = "slant",
      },
    },
  },
  -- Image viewer
  {
    "3rd/image.nvim",
    build = false,
    event = "VeryLazy",
    opts = {
      backend = "kitty",
      kitty_method = "normal",
      processor = "magick_rock",
      integrations = {
        markdown = {
          enabled = true,
          clear_in_insert_mode = false,
          download_remote_images = true,
          only_render_image_at_cursor = true,
          filetypes = { "markdown", "vimwiki" },
        },
      },
      max_width = nil,
      max_height = nil,
      max_width_window_percentage = nil,
      max_height_window_percentage = 50,
      window_overlap_clear_enabled = false,
      tmux_show_only_in_active_window = true,
    },
    config = function(_, opts)
      local ok, image = pcall(require, "image")
      if not ok then
        return
      end

      -- warn if lua-magick is missing
      local magick_ok = pcall(require, "magick")
      if not magick_ok then
        vim.notify(
          "image.nvim: lua-magick rock not found. Install it with:\n  luarocks --local install magick",
          vim.log.levels.WARN
        )
      end

      image.setup(opts)

      -- Auto-render image files when opened directly in nvim
      vim.api.nvim_create_autocmd("BufReadPost", {
        group = vim.api.nvim_create_augroup("ImageFileRender", { clear = true }),
        pattern = { "*.png", "*.jpg", "*.jpeg", "*.gif", "*.webp", "*.heic", "*.bmp" },
        callback = function(args)
          local buf = args.buf
          local win = vim.fn.bufwinid(buf)
          if win == -1 then
            return
          end

          local path = vim.api.nvim_buf_get_name(buf)
          vim.api.nvim_set_option_value("modifiable", true, { buf = buf })
          vim.api.nvim_buf_set_lines(buf, 0, -1, false, {})

          local rendered = pcall(function()
            if image.hijack_buffer then
              local img = image.hijack_buffer(path, buf, win, {})
              if img and img.render then
                img:render()
              end
            end
          end)

          if not rendered then
            vim.api.nvim_buf_set_lines(buf, 0, -1, false, {
              "Image: " .. vim.fn.fnamemodify(path, ":t"),
              "Path: " .. path,
              "",
              "Could not render image automatically.",
            })
          end
          vim.api.nvim_set_option_value("modifiable", false, { buf = buf })
        end,
      })
    end,
  },
  -- Markdown rendering with inline images
  {
    "MeanderingProgrammer/render-markdown.nvim",
    dependencies = { "nvim-treesitter/nvim-treesitter", "nvim-tree/nvim-web-devicons" },
    opts = {},
  },
}
