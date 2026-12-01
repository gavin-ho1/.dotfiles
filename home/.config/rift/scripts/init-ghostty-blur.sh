#!/bin/bash

sleep 1

for pid in $(ps -axo pid=,comm= | awk '$2 ~ /\/ghostty$/ {print $1}'); do kill -USR2 "$pid" 2>/dev/null; done
sleep 0.3

~/.config/rift/scripts/sync-ghostty-blur.sh
