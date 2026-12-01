-- Ensure Homebrew binaries and libs are in PATH on macOS (fixes GUI launch issues)
if vim.fn.has("mac") == 1 then
  local homebrew_bin = "/opt/homebrew/bin"
  if vim.env.PATH:find(homebrew_bin, 1, true) == nil then
    vim.env.PATH = homebrew_bin .. ":" .. vim.env.PATH
  end
  -- Let dlopen find ImageMagick dylibs for lua-magick
  local homebrew_lib = "/opt/homebrew/lib"
  if vim.env.DYLD_LIBRARY_PATH == nil then
    vim.env.DYLD_LIBRARY_PATH = homebrew_lib
  elseif not vim.env.DYLD_LIBRARY_PATH:find(homebrew_lib, 1, true) then
    vim.env.DYLD_LIBRARY_PATH = homebrew_lib .. ":" .. vim.env.DYLD_LIBRARY_PATH
  end
end

-- Add luarocks paths so Neovim can find lua-magick
package.path = package.path
  .. ";" .. vim.fn.expand("~/.luarocks/share/lua/5.1/?.lua")
  .. ";" .. vim.fn.expand("~/.luarocks/share/lua/5.1/?/init.lua")
package.cpath = package.cpath
  .. ";" .. vim.fn.expand("~/.luarocks/lib/lua/5.1/?.so")
  .. ";" .. vim.fn.expand("~/.luarocks/lib64/lua/5.1/?.so")

-- bootstrap lazy.nvim, LazyVim and your plugins
require("config.lazy")