#!/bin/bash
# Toggle Ghostty between transparent and solid.

FLAG="$HOME/.config/rift/.ghostty-solid"

if [ -f "$FLAG" ]; then
    rm -f "$FLAG"
else
    touch "$FLAG"
fi

~/.config/rift/scripts/sync-ghostty-blur.sh
