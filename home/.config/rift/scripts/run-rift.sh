#!/bin/bash
set -eu
export PATH="/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin"
"$HOME/.config/rift/scripts/print-config.py"
exec /opt/homebrew/bin/rift --restore --config "$HOME/.config/rift/config.toml"
