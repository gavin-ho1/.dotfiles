#!/bin/bash
set -eu
export PATH="/opt/homebrew/bin:/usr/bin:/bin:/usr/sbin:/sbin"
ROOT="$HOME/.config/rift"
"$ROOT/scripts/display-gaps.py"
/opt/homebrew/bin/rift-cli execute config get
# One bridge per daemon. The daemon runs startup commands once, not on reload.
"$ROOT/scripts/init-ghostty-blur.sh" &
exec rift-cli subscribe cli --event '*' --command /opt/homebrew/bin/python3 --args "$ROOT/scripts/event-bridge.py"
