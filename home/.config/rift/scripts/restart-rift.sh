#!/bin/bash
# Restart Rift through its LaunchAgent: launchd kills the running instance and starts a fresh one.
set -euo pipefail
label="git.acsandmann.rift"
domain="gui/$(id -u)"
plist="$HOME/Library/LaunchAgents/$label.plist"
if launchctl print "$domain/$label" >/dev/null 2>&1; then
  launchctl kickstart -k "$domain/$label"
else
  launchctl bootstrap "$domain" "$plist"
fi
