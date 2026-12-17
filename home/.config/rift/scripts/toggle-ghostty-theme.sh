#!/bin/bash

# Resolve the symlink so sed -i edits the file instead of replacing the link.
CONFIG="$(realpath "$HOME/.config/ghostty/config")"
DARK_THEME="Ardoise"
LIGHT_THEME="GitHub Light Default"

current="$(grep '^theme' "$CONFIG" | sed 's/^theme *= *//')"

if [ "$current" = "$DARK_THEME" ]; then
    new_theme="$LIGHT_THEME"
else
    new_theme="$DARK_THEME"
fi

sed -i '' "s/^theme *=.*/theme = $new_theme/" "$CONFIG"

for pid in $(ps -axo pid=,comm= | awk '$2 ~ /\/ghostty$/ {print $1}'); do kill -USR2 "$pid" 2>/dev/null; done
