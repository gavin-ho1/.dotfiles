# dotfiles

## Install

```sh
git clone https://github.com/gavin-ho1/dotfiles.git ~/dotfiles
cd ~/dotfiles
brew bundle            # everything in the Brewfile. Skim it first, it's big
./install.sh           # symlink home/ into ~, backing up anything it replaces
./macos/defaults.sh    # optional: Dock, Finder, keyboard and trackpad settings
```

`install.sh` symlinks every file in `home/` into `~`. Existing files are moved to `~/.dotfiles-backup/<timestamp>/`. LaunchAgents and fonts are copied instead of linked. LaunchAgents are not loaded automatically:

```sh
launchctl load ~/Library/LaunchAgents/git.acsandmann.rift.plist
```

Rift and the helper scripts need **Accessibility** permission, and some also need **Input Monitoring**. Grant these in System Settings → Privacy & Security.

### Live wallpaper

```sh
./apps/live-wallpaper/build.sh
```

This builds my live wallpaper script as `LiveWallpaper.app` (Swift, needs the Xcode command line tools), copies it to `/Applications`, and uses Node to build the wallpaper into `~/Projects/ascii-wallpapers/live/topographic-slate/`. It adds itself as a login item the first time it runs.

### Neovim: LaTeX and Markdown

- **LaTeX:** VimTeX compiles with `latexmk` and shows the PDF in Skim, with forward and inverse search. Inverse search goes through `nvr` at `/tmp/nvimsocket`. Closing Neovim stops the compiler and closes the PDF.
- **Markdown preview:** `<leader>mp` toggles a live preview in a native window ([peek.nvim](https://github.com/toppair/peek.nvim), built with Deno).
- **In-buffer rendering:** render-markdown.nvim formats Markdown inside the buffer, and snacks.nvim draws `$...$` and `$$...$$` math as images using Ghostty's image protocol. image.nvim opens image files.

Install BasicTeX, Skim, Tectonic, Deno and ImageMagick from the Brewfile, plus `pip install neovim-remote` for `nvr`.

### Cursor

`~/Library/Application Support/MaCursor/cursors/BibataModernClassic.cursor` is the cursor theme. Install MaCursor, then select the theme in MaCursor.

### Not covered by the Brewfile

- MaCursor: download it from [GitHub](https://github.com/writronic/macursor)
- `zsh-syntax-highlighting`: clone it to `~/zsh-syntax-highlighting`
- `tui-saver` (lock-screen screensaver): `npm i -g tui-saver`
- `termflix`, `terminal-toys`: `cargo install termflix terminal-toys`
- `tdf` (PDF viewer used by `sedit`): `cargo install --git https://github.com/itsjunetime/tdf`
- Rift: build [my fork](https://github.com/gavin-ho1/rift) into `~/Projects/rift-custom`, which `run-custom.sh` expects. For upstream [Rift](https://github.com/acsandmann/rift) from Homebrew, use `scripts/run-rift.sh` instead
- Trackpad swiping: build [aerospace-swipe](https://github.com/acsandmann/aerospace-swipe) into `~/.local/share/aerospace-swipe`. It works with Rift too
- Barik: the Brewfile installs upstream Barik; build [my fork](https://github.com/gavin-ho1/barik) to match this config

### Notes

- `XDG_CONFIG_HOME` is set to `~/.config/ghostty`, so most TUI apps keep their config under that directory. `~/.config/nvim` is a symlink to it.
- The Rift config and LaunchAgents contain absolute `/Users/student/...` paths, plus display UUIDs and monitor names for my monitors. Change these for your machine.
- `sedit`, the superfile file opener, needs Homebrew's Bash 4+, `timg` and LibreOffice.

## Layout

```text
home/       Mirrors ~ (symlinked by install.sh)
apps/       Source for my live wallpaper script
macos/      defaults.sh plus the system keyboard shortcut plist
Brewfile    Homebrew formulae, casks and taps
install.sh  Symlink installer
```
