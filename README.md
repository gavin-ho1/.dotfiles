# dotfiles

My macOS setup.

https://github.com/user-attachments/assets/f54d37f6-8b6f-42ad-bf21-37f34bb8774c

It's lowkey a bit laggy sometimes but I'm running an M2 Macbook Air so idk. It also doesn't showcase the wallpaper switcher or live wallpaper, which I added after recording this.
## Install

```sh
git clone --recurse-submodules https://github.com/gavin-ho1/.dotfiles.git ~/dotfiles
cd ~/dotfiles
brew bundle            # installs the Brewfile (it's big, look through it first)
./install.sh           # symlinks home/ into ~
./macos/defaults.sh    # optional: Dock, Finder, keyboard and trackpad settings
```

`install.sh` symlinks everything in `home/` into `~`. Anything already there gets moved to `~/.dotfiles-backup/<timestamp>/`. LaunchAgents and fonts are copied, not linked, and LaunchAgents aren't loaded for you:

```sh
launchctl load ~/Library/LaunchAgents/git.acsandmann.rift.plist
```

Rift and the helper scripts need Accessibility permission, and a few need Input Monitoring too (System Settings → Privacy & Security).

### Apps

`apps/` has some of my own apps. Build them after `brew bundle`:

```sh
./apps/wallpaper-switcher/build.sh   # or ./apps/live-wallpaper/build.sh, not both
./apps/default-browser-guard/build.sh
```

The wallpaper switcher and Live wallpaper are either/or: Live wallpaper covers the desktop with its own window, so it hides whatever the switcher sets. I use the wallpaper switcher.

- **Wallpaper switcher** (Swift): swww-style wallpaper switching. `alt+w` / `alt+shift+w` go to the next / previous image in `~/Desktop/wallpapers`, growing out from the cursor; `alt+s` opens a coverflow picker (h/l, arrows or a sideways swipe to move, Return to apply). Hotkeys, folder, transition, accent color and blur are set in `~/.config/wallpaper-switcher/config.yaml`. The build puts `Wallpaper Switcher.app` in `/Applications`, and it adds itself as a login item.
- **Live wallpaper** (Swift): uses a web page as the wallpaper. The build puts `LiveWallpaper.app` in `/Applications` and uses Node to build the wallpaper into `~/Projects/ascii-wallpapers/live/topographic-slate/`. It adds itself as a login item on first launch. Needs the Xcode command line tools.
- **Default Browser Guard** (AppleScript): clicks "Keep" whenever Chrome asks to be the default browser. Give it Accessibility permission, then `launchctl load ~/Library/LaunchAgents/com.user.default-browser-guard.plist`.
- **boring.notch** (submodule): [my fork](https://github.com/gavin-ho1/boring.notch) of [Boring Notch](https://github.com/TheBoredTeam/boring.notch), cut down to just the volume/brightness HUD in the notch. Open `apps/boring.notch/boringNotch.xcodeproj` in Xcode and build it. If you cloned without `--recurse-submodules`, run `git submodule update --init` first.

### Neovim: LaTeX and Markdown

- **LaTeX:** VimTeX compiles with `latexmk` and opens the PDF in Skim, with forward and inverse search. Inverse search goes through `nvr` at `/tmp/nvimsocket`. Quitting Neovim stops the compiler and closes the PDF.
- **Markdown preview:** `<leader>mp` toggles a live preview window ([peek.nvim](https://github.com/toppair/peek.nvim), needs Deno).
- **In-buffer rendering:** render-markdown.nvim renders Markdown in the buffer, snacks.nvim draws `$...$` and `$$...$$` math as images through Ghostty's image protocol, and image.nvim opens image files.

BasicTeX, Skim, Tectonic, Deno and ImageMagick are in the Brewfile. `nvr` is `pip install neovim-remote`.

### Custom cursor

The cursor theme is `~/Library/Application Support/MaCursor/cursors/BibataModernClassic.cursor`. Install MaCursor and pick it there.

### Not in the Brewfile

- MaCursor: from [GitHub](https://github.com/writronic/macursor)
- `zsh-syntax-highlighting`: clone to `~/zsh-syntax-highlighting`
- `tui-saver` (lock screen screensaver): `npm i -g tui-saver`
- `termflix`, `terminal-toys`: `cargo install termflix terminal-toys`
- `gloomberb` (aliased to `gb`) and `lorenz-cli`: installed separately
- `tdf` (PDF viewer for `sedit`): `cargo install --git https://github.com/itsjunetime/tdf`
- Rift: build [my fork](https://github.com/gavin-ho1/rift) in `~/Projects/rift-custom`. The LaunchAgent runs it with `~/.config/rift/scripts/run-custom.sh`. For upstream [Rift](https://github.com/acsandmann/rift) from Homebrew, use `~/.config/rift/rift-launchagent.plist` instead, which runs `scripts/run-rift.sh`
- Trackpad swiping: build [aerospace-swipe](https://github.com/acsandmann/aerospace-swipe) into `~/.local/share/aerospace-swipe`. Works with Rift too
- Barik: the Brewfile installs upstream, build [my fork](https://github.com/gavin-ho1/barik) for this config

### Notes

- `XDG_CONFIG_HOME` is `~/.config/ghostty`, so most TUI apps keep their config there. `~/.config/nvim` is a symlink into it.
- The Rift config and LaunchAgents have hardcoded `/Users/student/...` paths and my monitors' display UUIDs and names. Change them for your machine.
- `sedit` (the superfile opener) needs Homebrew Bash 4+, `timg` and LibreOffice.

## Layout

```text
home/       mirrors ~ (symlinked by install.sh)
apps/       live wallpaper, Default Browser Guard, boring.notch
macos/      defaults.sh and the keyboard shortcut plist
Brewfile    Homebrew formulae, casks and taps
install.sh  symlink installer
```
