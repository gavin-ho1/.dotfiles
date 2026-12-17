#!/bin/bash
set -euo pipefail
# Apps started by Rift should get color even if NO_COLOR is set.
unset NO_COLOR
RIFT_PROJECT_DIR="$HOME/Projects/rift-custom"
RIFT_CONFIG_PATH="$HOME/.config/rift/custom-animations.toml"
"$RIFT_PROJECT_DIR/target/release/rift" --check-config --config "$RIFT_CONFIG_PATH"
exec "$RIFT_PROJECT_DIR/target/release/rift" --restore --config "$RIFT_CONFIG_PATH"
