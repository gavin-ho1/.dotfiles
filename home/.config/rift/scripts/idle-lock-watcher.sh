#!/bin/bash
# Lock the screen after the idle timeout in lock-idle-timeout.conf.

export PATH="/opt/homebrew/bin:$PATH"

TIMEOUT_CONF="$HOME/.config/rift/scripts/lock-idle-timeout.conf"
LOCK_MARKER=/tmp/rift-lock-active
LOCK_PID_FILE=/tmp/rift-lock-pid
LAST_ATTEMPT_FILE=/tmp/rift-lock-last-attempt
POLL_SECONDS=10
COOLDOWN_SECONDS=30
LOCK_LAUNCH_FINGERPRINT="macos-titlebar-style=hidden"

reap_stray_lock_windows() {
  legit_pid=""
  if [ -f "$LOCK_MARKER" ] && [ -f "$LOCK_PID_FILE" ]; then
    legit_pid="$(cat "$LOCK_PID_FILE" 2>/dev/null)"
  fi
  while IFS= read -r pid; do
    [ -z "$pid" ] && continue
    [ -n "$legit_pid" ] && [ "$pid" = "$legit_pid" ] && continue
    kill "$pid" 2>/dev/null
  done < <(pgrep -f "$LOCK_LAUNCH_FINGERPRINT" 2>/dev/null)
}

while true; do
  sleep "$POLL_SECONDS"

  reap_stray_lock_windows

  # lock-screen.sh pauses Leader Key while locked. Resume it if a lock ended
  # without doing so (e.g. interrupted by sleep).
  [ -f "$LOCK_MARKER" ] || pkill -CONT -x "Leader Key" 2>/dev/null

  timeout_minutes="$(grep -oE '^[0-9]+' "$TIMEOUT_CONF" 2>/dev/null | head -1)"
  [ -z "$timeout_minutes" ] && timeout_minutes=5
  timeout_seconds=$((timeout_minutes * 60))

  [ -f "$LOCK_MARKER" ] && continue

  idle_ns="$(ioreg -c IOHIDSystem | grep -o '"HIDIdleTime" = [0-9]*' | grep -o '[0-9]*$')"
  [ -z "$idle_ns" ] && continue
  idle_seconds=$((idle_ns / 1000000000))

  if [ "$idle_seconds" -ge "$timeout_seconds" ]; then
    display_sleep_prevented="$(pmset -g assertions | grep -oE '^\s*PreventUserIdleDisplaySleep\s+[0-9]+' | grep -oE '[0-9]+$')"
    if [ "$display_sleep_prevented" = "1" ]; then
      continue
    fi
    # Only lock after a full wake. The event type is the 4th column; matching
    # the whole line also hits "Delays to Sleep notifications" lines.
    last_power_event="$(pmset -g log 2>/dev/null | awk '$4=="Sleep" || $4=="Wake" || $4=="DarkWake" {e=$4} END {print e}')"
    [ "$last_power_event" = "Wake" ] || continue
    now="$(date +%s)"
    last_attempt="$(cat "$LAST_ATTEMPT_FILE" 2>/dev/null)"
    if [ -n "$last_attempt" ] && [ $((now - last_attempt)) -lt "$COOLDOWN_SECONDS" ]; then
      continue
    fi
    echo "$now" > "$LAST_ATTEMPT_FILE"
    "$HOME/.config/rift/scripts/lock-screen.sh"
  fi
done
