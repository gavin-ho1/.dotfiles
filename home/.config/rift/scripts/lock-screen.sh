#!/bin/bash
# Open the lock screen: a fullscreen Ghostty window on workspace L.

export PATH="/opt/homebrew/bin:$PATH"

LOCK_MARKER=/tmp/rift-lock-active
PREV_WORKSPACE_FILE=/tmp/rift-lock-prev-workspace
LOCK_WINDOW_FILE=/tmp/rift-lock-window-id
LOCK_PID_FILE=/tmp/rift-lock-pid
SINGLETON_LOCK_DIR=/tmp/rift-lock-singleton.lock
READY_FILE=/tmp/rift-lock-ready
IDENTIFYING_FILE=/tmp/rift-lock-identifying
LAUNCHING_FILE=/tmp/rift-lock-launching

if ! mkdir "$SINGLETON_LOCK_DIR" 2>/dev/null; then
  "$HOME/.config/rift/scripts/rift-compat.py" mode locked
  "$HOME/.config/rift/scripts/rift-compat.py" workspace L
  exit 0
fi
trap 'rm -rf "$SINGLETON_LOCK_DIR"; rm -f "$IDENTIFYING_FILE" "$LAUNCHING_FILE"' EXIT

if ! "$HOME/.config/rift/scripts/rift-compat.py" list-workspaces --all >/dev/null 2>&1; then
  echo "lock-screen.sh: rift unresponsive, aborting" >&2
  exit 1
fi

rm -f /tmp/rift-lock-pending-restore
existing_id="$("$HOME/.config/rift/scripts/rift-compat.py" list-windows --workspace L --format '%{window-id} %{app-name}' 2>/dev/null | awk '$2=="Ghostty"{print $1; exit}')"
if [ -n "${existing_id:-}" ]; then
  touch "$LOCK_MARKER"
  echo "$existing_id" > "$LOCK_WINDOW_FILE"
  existing_pid="$("$HOME/.config/rift/scripts/rift-compat.py" list-windows --workspace L --format '%{window-id} %{app-pid}' 2>/dev/null | awk -v id="$existing_id" '$1==id{print $2; exit}')"
  [ -n "$existing_pid" ] && echo "$existing_pid" > "$LOCK_PID_FILE"
  "$HOME/.config/rift/scripts/rift-compat.py" mode locked
  "$HOME/.config/rift/scripts/rift-compat.py" workspace L
  "$HOME/.config/rift/scripts/rift-compat.py" focus --window-id "$existing_id"
  pkill -STOP -x "Leader Key" 2>/dev/null
  nohup "$HOME/.config/rift/scripts/lock-watchdog.sh" "$existing_id" "$existing_pid" >/dev/null 2>&1 &
  disown
  exit 0
fi

current_ws="$("$HOME/.config/rift/scripts/rift-compat.py" list-workspaces --focused)"
if [ "$current_ws" = "L" ]; then
  if [ ! -s "$PREV_WORKSPACE_FILE" ]; then
    echo "1" > "$PREV_WORKSPACE_FILE"
  fi
else
  echo "$current_ws" > "$PREV_WORKSPACE_FILE"
fi

touch "$LOCK_MARKER"
"$HOME/.config/rift/scripts/rift-compat.py" mode locked

pkill -STOP -x "Leader Key" 2>/dev/null

# Switch to L before opening Ghostty so the window spawns there. The launching
# marker keeps enforce-workspace-l.sh from evicting it before its id is known.
touch "$LAUNCHING_FILE"
"$HOME/.config/rift/scripts/rift-compat.py" workspace L
# rift-cli returns before the switch happens, so wait for it.
for _ in $(seq 1 20); do
  [ "$("$HOME/.config/rift/scripts/rift-compat.py" list-workspaces --focused 2>/dev/null)" = "L" ] && break
  sleep 0.05
done

before="$("$HOME/.config/rift/scripts/rift-compat.py" list-windows --monitor all --format '%{window-id}' --app-bundle-id com.mitchellh.ghostty 2>/dev/null)"

LAUNCH_TOKEN="$(uuidgen 2>/dev/null || echo "$$-$(date +%s%N)")"
rm -f "$READY_FILE"
touch "$IDENTIFYING_FILE"
echo "$LAUNCH_TOKEN" > /tmp/rift-lock-launch-requested
# --window-save-state=never: a fresh instance would otherwise restore the main
# Ghostty's saved windows as a stray shell window beside the lock.
open -na "Ghostty" --args \
  --window-save-state=never \
  --env=RIFT_LOCK_BACKEND=rift \
  --desktop-notifications=false \
  --app-notifications="" \
  --macos-titlebar-style=hidden \
  --theme=Ardoise \
  --background-opacity=0.60 \
  --background-blur=20 \
  --keybind=super+w=ignore \
  --keybind=super+q=ignore

claimed=""
for _ in $(seq 1 50); do
  sleep 0.1
  if [ "$(cat "$READY_FILE" 2>/dev/null)" = "$LAUNCH_TOKEN" ]; then
    claimed=1
    break
  fi
done
rm -f "$READY_FILE"

new_id=""
if [ -n "$claimed" ]; then
  for _ in $(seq 1 50); do
    sleep 0.2
    new_id="$("$HOME/.config/rift/scripts/rift-compat.py" list-windows --monitor all --format '%{window-id}|%{window-title}' --app-bundle-id com.mitchellh.ghostty 2>/dev/null | awk -F'|' -v t="rift-lock-$LAUNCH_TOKEN" '$2==t{print $1; exit}')"
    [ -n "$new_id" ] && break
  done
  if [ -z "$new_id" ]; then
    after="$("$HOME/.config/rift/scripts/rift-compat.py" list-windows --monitor all --format '%{window-id}' --app-bundle-id com.mitchellh.ghostty 2>/dev/null)"
    new_id="$(comm -13 <(echo "$before" | sort) <(echo "$after" | sort) | sort -n | tail -n1)"
  fi
fi
rm -f "$IDENTIFYING_FILE"

if [ -n "$new_id" ]; then
  echo "$new_id" > "$LOCK_WINDOW_FILE"
  rm -f "$LAUNCHING_FILE"
  new_pid="$("$HOME/.config/rift/scripts/rift-compat.py" list-windows --monitor all --format '%{window-id} %{app-pid}' --app-bundle-id com.mitchellh.ghostty 2>/dev/null | awk -v id="$new_id" '$1==id{print $2; exit}')"
  [ -n "$new_pid" ] && echo "$new_pid" > "$LOCK_PID_FILE"
  if [ -n "$new_pid" ]; then
    "$HOME/.config/rift/scripts/rift-compat.py" list-windows --monitor all --format '%{window-id} %{app-pid}' --app-bundle-id com.mitchellh.ghostty 2>/dev/null \
      | awk -v id="$new_id" -v pid="$new_pid" '$2==pid && $1!=id{print $1}' \
      | while read -r extra_id; do "$HOME/.config/rift/scripts/rift-compat.py" close --window-id "$extra_id" 2>/dev/null; done
  fi
  "$HOME/.config/rift/scripts/rift-compat.py" move-node-to-workspace L --window-id "$new_id" 2>/dev/null
  "$HOME/.config/rift/scripts/rift-compat.py" workspace L
  "$HOME/.config/rift/scripts/rift-compat.py" focus --window-id "$new_id" 2>/dev/null
  nohup "$HOME/.config/rift/scripts/lock-watchdog.sh" "$new_id" "$new_pid" >/dev/null 2>&1 &
  disown
else
  echo "lock-screen.sh: couldn't find the new Ghostty window to move; aborting lock" >&2
  after="$("$HOME/.config/rift/scripts/rift-compat.py" list-windows --monitor all --format '%{window-id} %{app-pid}' --app-bundle-id com.mitchellh.ghostty 2>/dev/null)"
  before_ids_sorted="$(echo "$before" | sort)"
  echo "$after" | while IFS=' ' read -r stray_id stray_pid; do
    [ -z "$stray_id" ] && continue
    if ! echo "$before_ids_sorted" | grep -qx "$stray_id"; then
      [ -n "$stray_pid" ] && kill "$stray_pid" 2>/dev/null
    fi
  done
  rm -f "$LOCK_MARKER" "$LOCK_WINDOW_FILE" "$LOCK_PID_FILE" /tmp/rift-lock-launch-requested
  "$HOME/.config/rift/scripts/rift-compat.py" mode main
  pkill -CONT -x "Leader Key" 2>/dev/null
  if [ -f "$PREV_WORKSPACE_FILE" ]; then
    prev="$(cat "$PREV_WORKSPACE_FILE")"
    rm -f "$PREV_WORKSPACE_FILE"
    [ -n "$prev" ] && "$HOME/.config/rift/scripts/rift-compat.py" workspace "$prev"
  fi
fi
