#!/usr/bin/env bash
# Symlink everything in home/ into $HOME. Existing files are moved to
# ~/.dotfiles-backup/<timestamp>/ first. LaunchAgents and fonts are copied,
# since macOS doesn't reliably follow symlinks for those.
set -euo pipefail

DOTFILES="$(cd "$(dirname "$0")" && pwd)"
BACKUP="$HOME/.dotfiles-backup/$(date +%Y%m%d-%H%M%S)"

backup() {
  local dest="$1"
  if [ -e "$dest" ] || [ -L "$dest" ]; then
    mkdir -p "$BACKUP/$(dirname "${dest#"$HOME"/}")"
    mv "$dest" "$BACKUP/${dest#"$HOME"/}"
  fi
}

cd "$DOTFILES/home"
find . \( -type f -o -type l \) ! -name .DS_Store | sed 's|^\./||' | sort | while read -r f; do
  src="$DOTFILES/home/$f"
  dest="$HOME/$f"
  mkdir -p "$(dirname "$dest")"

  if [ -L "$src" ]; then
    # e.g. ~/.config/nvim -> ghostty/nvim: recreate the relative link as-is
    target="$(readlink "$src")"
    [ "$(readlink "$dest" 2>/dev/null)" = "$target" ] && continue
    backup "$dest"
    ln -s "$target" "$dest"
  else
    case "$f" in
      Library/LaunchAgents/*|Library/Fonts/*)
        [ -f "$dest" ] && [ ! -L "$dest" ] && cmp -s "$src" "$dest" && continue
        backup "$dest"
        cp "$src" "$dest"
        ;;
      *)
        [ "$(readlink "$dest" 2>/dev/null)" = "$src" ] && continue
        backup "$dest"
        ln -s "$src" "$dest"
        ;;
    esac
  fi
  echo "  ~/$f"
done

if [ -d "$BACKUP" ]; then
  echo "Replaced files were moved to $BACKUP"
fi
echo "Done. LaunchAgents are copied but not loaded."
