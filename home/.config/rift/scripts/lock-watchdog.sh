#!/bin/bash
# Keeps the lock window in place for the length of a lock session.

set -u

export PATH="/opt/homebrew/bin:$PATH"

WINDOW_ID="${1:?usage: lock-watchdog.sh <window-id> [pid]}"
LOCK_PID="${2:-}"
LOCK_MARKER=/tmp/rift-lock-active
LOCK_WINDOW_FILE=/tmp/rift-lock-window-id
LOCK_PID_FILE=/tmp/rift-lock-pid
PREV_WORKSPACE_FILE=/tmp/rift-lock-prev-workspace
PENDING_RESTORE=/tmp/rift-lock-pending-restore

restore() {
  # Another watchdog or a newer session may already own the lock state.
  [ "$(cat "$LOCK_WINDOW_FILE" 2>/dev/null)" = "$WINDOW_ID" ] || return
  rm -f "$LOCK_MARKER" "$LOCK_WINDOW_FILE" "$LOCK_PID_FILE" "$PENDING_RESTORE"
  if [ -n "$LOCK_PID" ] && kill -0 "$LOCK_PID" 2>/dev/null; then
    kill "$LOCK_PID" 2>/dev/null
  fi
  if [ -f "$PREV_WORKSPACE_FILE" ]; then
    prev="$(cat "$PREV_WORKSPACE_FILE")"
    rm -f "$PREV_WORKSPACE_FILE"
    if [ -n "$prev" ] && [ "$prev" != "L" ]; then
      "$HOME/.config/rift/scripts/rift-compat.py" workspace "$prev"
      # rift-cli returns before the switch happens, so wait for it.
      for ((attempt=0; attempt<20; attempt++)); do
        current="$("$HOME/.config/rift/scripts/rift-compat.py" list-workspaces --focused 2>/dev/null)" || break
        [ "$current" = "$prev" ] && break
        sleep 0.05
      done
    fi
  fi
  # Leave locked mode last, so Barik never shows workspace L.
  "$HOME/.config/rift/scripts/rift-compat.py" mode main
  pkill -CONT -x "Leader Key" 2>/dev/null
}

misses=0
while [ -f "$LOCK_MARKER" ]; do
  [ "$(cat "$LOCK_WINDOW_FILE" 2>/dev/null)" = "$WINDOW_ID" ] || exit 0
  sleep 0.03
  out="$("$HOME/.config/rift/scripts/rift-compat.py" list-windows --monitor all --format '%{window-id} %{app-pid}' 2>/dev/null)"
  if [ -z "$out" ]; then
    continue
  fi
  if echo "$out" | awk -v id="$WINDOW_ID" '$1==id{f=1} END{exit !f}'; then
    misses=0
    if [ -n "$LOCK_PID" ]; then
      extras="$(echo "$out" | awk -v id="$WINDOW_ID" -v pid="$LOCK_PID" '$2==pid && $1!=id{print $1}')"
      if [ -n "$extras" ]; then
        for extra_id in $extras; do
          "$HOME/.config/rift/scripts/rift-compat.py" close --window-id "$extra_id" 2>/dev/null
        done
        "$HOME/.config/rift/scripts/rift-compat.py" workspace L
        "$HOME/.config/rift/scripts/rift-compat.py" focus --window-id "$WINDOW_ID" 2>/dev/null
      fi
    fi
    continue
  fi
  misses=$((misses + 1))
  if [ "$misses" -ge 5 ]; then
    restore
    exit 0
  fi
done
