#!/bin/bash

CONFIG="$HOME/Library/Application Support/com.mitchellh.ghostty/config.ghostty"
BLUR_LINE="background-blur = 20"

if grep -q '^background-blur' "$CONFIG" 2>/dev/null; then
    sed -i '' '/^background-blur/d' "$CONFIG"
else
    printf '%s\n' "$BLUR_LINE" >> "$CONFIG"
fi

for pid in $(ps -axo pid=,comm= | awk '$2 ~ /\/ghostty$/ {print $1}'); do kill -USR2 "$pid" 2>/dev/null; done
