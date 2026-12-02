#!/bin/bash
# Runs inside the lock window: loop a random screensaver, ask for the password to unlock.

set -u

# NO_COLOR makes tui-saver fall back to ASCII.
unset NO_COLOR
export PATH="/opt/homebrew/bin:$HOME/.cargo/bin:$HOME/.local/bin:$HOME/bin:$PATH"

CONF="$HOME/.config/rift/scripts/lock-screensavers.conf"

# lock-screen.sh finds this window by the token title ~/.zshrc just set; a
# saver could overwrite that title, so hold off until it's done (bounded).
for _ in $(seq 1 100); do
  [ -f /tmp/rift-lock-identifying ] || break
  sleep 0.1
done

# name -> alias expansion, e.g. SAVER_life="tarts life"
declare -a ALL_NAMES=()
while IFS= read -r line; do
  name="$(echo "$line" | sed -E 's/^alias ([a-zA-Z0-9_]+)=.*/\1/')"
  expansion="$(echo "$line" | sed -E 's/^alias [a-zA-Z0-9_]+="(.*)"$/\1/')"
  case "$expansion" in
    "tui-saver "*) expansion="$expansion --no-awake --battery-floor 0 --mode braille --braille --color truecolor" ;;
  esac
  ALL_NAMES+=("$name")
  eval "SAVER_$name=\$expansion"
done < <(grep -oE '^alias [a-zA-Z0-9_-]+="(tui-saver|tarts|cmatrix|pipes\.sh|metropolis|cbonsai|drift|termflix|terminal-toys|lorenz-cli|cava|script -q /dev/null termflix|script -q /dev/null lorenz-cli)[^"]*"' ~/.zshrc)

declare -a WANTED_NAMES=()
if [ -f "$CONF" ]; then
  while IFS= read -r line; do
    line="${line%%#*}"
    line="$(echo "$line" | xargs)"
    [ -z "$line" ] && continue
    WANTED_NAMES+=("$line")
  done < "$CONF"
fi
[ "${#WANTED_NAMES[@]}" -eq 0 ] && WANTED_NAMES=("${ALL_NAMES[@]}")

declare -a SAVERS=()
for name in "${WANTED_NAMES[@]}"; do
  var="SAVER_$name"
  if [ -n "${!var:-}" ]; then
    SAVERS+=("${!var}")
  else
    echo "lock-wrapper.sh: unknown screensaver '$name' in $CONF (skipped)" >&2
  fi
done

if [ "${#SAVERS[@]}" -eq 0 ]; then
  echo "No usable screensavers (check $CONF and ~/.zshrc)" >&2
  sleep 5
  exit 1
fi

# cava only makes sense with audio: it's forced while Spotify plays and
# dropped from the random pool otherwise.
CAVA_CMD="${SAVER_cava:-}"
declare -a QUIET_SAVERS=()
for cmd in "${SAVERS[@]}"; do
  [ "$cmd" = "$CAVA_CMD" ] || QUIET_SAVERS+=("$cmd")
done
if [ "${#QUIET_SAVERS[@]}" -eq 0 ]; then
  echo "lock-wrapper.sh: only cava configured; using it even without music" >&2
  QUIET_SAVERS=("${SAVERS[@]}")
fi

# Check without launching Spotify if it isn't already running.
spotify_playing() {
  [ "$(/usr/bin/osascript -e 'if application "Spotify" is running then tell application "Spotify" to return player state as string' 2>/dev/null)" = "playing" ]
}

# Run a Ghostty action (e.g. font size) on the focused terminal via AppleScript.
ghostty_action() {
  /usr/bin/osascript -e \
    "tell application \"Ghostty\" to perform action \"$1\" on focused terminal of selected tab of front window" \
    >/dev/null 2>&1
}

saver_pid=""
cleanup_session() {
  if [ -n "$saver_pid" ]; then
    kill "$saver_pid" 2>/dev/null
    wait "$saver_pid" 2>/dev/null
    saver_pid=""
  fi
  ghostty_action "reset_font_size"
  printf '\033[?25h\033[?1049l\033[0m'
}
trap cleanup_session EXIT
trap 'exit 130' INT TERM HUP

last_cmd=""
while true; do
  # Exit if the lock window was closed instead of starting another saver.
  { : >/dev/tty; } 2>/dev/null || exit 0
  clear
  if [ -n "$CAVA_CMD" ] && spotify_playing; then
    cmd="$CAVA_CMD"
  else
    cmd="${QUIET_SAVERS[$((RANDOM % ${#QUIET_SAVERS[@]}))]}"
    if [ "${#QUIET_SAVERS[@]}" -gt 1 ]; then
      while [ "$cmd" = "$last_cmd" ]; do
        cmd="${QUIET_SAVERS[$((RANDOM % ${#QUIET_SAVERS[@]}))]}"
      done
    fi
  fi
  last_cmd="$cmd"
  /opt/homebrew/bin/python3 "$HOME/.config/rift/scripts/lock-saver.py" $cmd &
  saver_pid=$!
  first_key="$(/opt/homebrew/bin/python3 "$HOME/.config/rift/scripts/lock-prompt.py" --read-wake-key)"
  kill "$saver_pid" 2>/dev/null
  wait "$saver_pid" 2>/dev/null
  saver_pid=""
  printf '\033[?25h\033[?1049l\033[0m\033[2J\033[H'

  # Zoom in before the prompt starts so curses sees the final size.
  ghostty_action "set_font_size:24.0"
  LOCK_PROMPT_SEED="$first_key" /opt/homebrew/bin/python3 "$HOME/.config/rift/scripts/lock-prompt.py"
  status=$?
  first_key=""
  ghostty_action "reset_font_size"

  if [ "$status" -eq 0 ]; then
    break
  fi
done

exit 0
