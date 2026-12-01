#!/bin/bash

MAIN_CONFIG="$HOME/.config/ghostty/config"
CONFIG="$HOME/Library/Application Support/com.mitchellh.ghostty/config.ghostty"

BASE_OPACITY=$(grep -E '^background-opacity[[:space:]]*=' "$MAIN_CONFIG" 2>/dev/null | tail -1 | sed -E 's/^background-opacity[[:space:]]*=[[:space:]]*//')
BASE_OPACITY="${BASE_OPACITY:-1}"
BASE_LINE="background-opacity = $BASE_OPACITY"
SOLID_LINE="background-opacity = 1"

out=$("$HOME/.config/rift/scripts/rift-compat.py" list-windows --all --format '%{app-name}|%{window-is-fullscreen}|%{workspace-is-visible}' 2>/dev/null) || exit 0

count=$(printf '%s\n' "$out" | awk -F'|' '$1 == "Ghostty" && $2 == "true" && $3 == "true" { n++ } END { print n+0 }')

needs_solid="off"
[ "$count" -gt 0 ] && needs_solid="on"
[ -f "$HOME/.config/rift/.ghostty-solid" ] && needs_solid="on"

desired_lines="$BASE_LINE"
[ "$needs_solid" = "on" ] && desired_lines="$BASE_LINE
$SOLID_LINE"

# Preserve any non-opacity lines (e.g. keybind), then re-append the current opacity line(s)
other_lines=$(grep -v -E '^background-opacity[[:space:]]*=' "$CONFIG" 2>/dev/null)
new_content=$(printf '%s\n%s\n' "$other_lines" "$desired_lines" | sed '/^$/d')

current_content=$(cat "$CONFIG" 2>/dev/null)

[ "$new_content" = "$current_content" ] && exit 0

printf '%s\n' "$new_content" > "$CONFIG"

for pid in $(ps -axo pid=,comm= | awk '$2 ~ /\/ghostty$/ {print $1}'); do kill -USR2 "$pid" 2>/dev/null; done
