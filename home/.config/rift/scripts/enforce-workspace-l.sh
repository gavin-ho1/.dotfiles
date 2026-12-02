#!/bin/bash
# Move any window other than the lock window off workspace L.

export PATH="/opt/homebrew/bin:$PATH"

LOCK_WINDOW_FILE=/tmp/rift-lock-window-id
PREV_WORKSPACE_FILE=/tmp/rift-lock-prev-workspace
FALLBACK_WORKSPACE=1

# lock-screen.sh is opening the lock window on L and hasn't recorded its id yet.
[ -f /tmp/rift-lock-launching ] && exit 0

ids="$("$HOME/.config/rift/scripts/rift-compat.py" list-windows --workspace L --format '%{window-id}' 2>/dev/null)"
[ -z "$ids" ] && exit 0

legit_id="$(cat "$LOCK_WINDOW_FILE" 2>/dev/null)"
if [ -n "$legit_id" ] && ! echo "$ids" | grep -qx "$legit_id"; then
  legit_id=""
fi

dest="${RIFT_PREV_WORKSPACE:-}"
if [ -z "$dest" ] || [ "$dest" = "L" ]; then
  dest="$(cat "$PREV_WORKSPACE_FILE" 2>/dev/null)"
fi
if [ -z "$dest" ] || [ "$dest" = "L" ]; then
  dest="$FALLBACK_WORKSPACE"
fi

moved=0
while IFS= read -r id; do
  [ -z "$id" ] && continue
  if [ -n "$legit_id" ] && [ "$id" = "$legit_id" ]; then
    continue
  fi
  "$HOME/.config/rift/scripts/rift-compat.py" move-node-to-workspace "$dest" --window-id "$id" 2>/dev/null
  moved=1
done <<< "$ids"

if [ "$moved" = "1" ] && [ -z "$legit_id" ]; then
  focused="$("$HOME/.config/rift/scripts/rift-compat.py" list-workspaces --focused 2>/dev/null)"
  [ "$focused" = "L" ] && "$HOME/.config/rift/scripts/rift-compat.py" workspace "$dest"
fi
