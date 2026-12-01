#!/usr/bin/env python3
"""Centered password prompt for the lock screen.

Exits 0 on the correct password, 1 on Esc or Ctrl-C.
"""
import curses
import codecs
import os
import select
import string
import subprocess
import sys
import termios
import time
import tty

ICON = ""  # Nerd Font padlock
ACCENT = 1
ERROR = 3
NORMAL = 2  # (-1, -1): the terminal's actual default fg/bg, for bkgd()
INPUT_HORIZONTAL_OFFSET = 4
ALLOWED_PASSWORD_CHARACTERS = frozenset(
    string.ascii_letters + string.digits + string.punctuation + " "
)


def filter_terminal_input(text: str, escape_state=None):
    """Discard terminal control sequences as complete units.

    Mouse wheels, arrows, function keys, and modified special keys arrive as
    ANSI sequences whose coordinates and terminators can otherwise look like
    ordinary digits and letters.
    """
    output = []
    state = escape_state

    for ch in text:
        if state is None:
            if ch == "\x1b":
                state = "escape"
            else:
                output.append(ch)
            continue

        if state == "escape":
            if ch == "[":
                state = "csi"
            elif ch == "]":
                state = "osc"
            elif ch == "O":
                state = "ss3"
            else:
                # Alt+key is commonly encoded as ESC plus the printable key.
                state = None
            continue

        if state in ("csi", "ss3"):
            # ANSI CSI/SS3 sequences end in the 0x40...0x7e range.
            if "@" <= ch <= "~":
                state = None
            continue

        if state == "osc":
            if ch == "\x07":
                state = None
            elif ch == "\x1b":
                state = "osc_escape"
            continue

        if state == "osc_escape":
            if ch == "\\":
                state = None
            elif ch != "\x1b":
                state = "osc"

    return output, state


def read_wake_key() -> int:
    """Wait for one ASCII key while the screensaver runs and print it.

    Raw mode drops mouse and special-key sequences whole, so none of their
    bytes end up in the password.
    """
    fd = 0
    original_mode = termios.tcgetattr(fd)
    decoder = codecs.getincrementaldecoder("utf-8")("ignore")
    escape_state = None
    try:
        tty.setraw(fd)
        while True:
            timeout = 0.075 if escape_state is not None else None
            ready, _, _ = select.select([fd], [], [], timeout)
            if not ready:
                escape_state = None
                continue
            raw = os.read(fd, 4096)
            if not raw:
                return 1
            filtered, escape_state = filter_terminal_input(
                decoder.decode(raw), escape_state
            )
            for ch in filtered:
                if ch in ALLOWED_PASSWORD_CHARACTERS:
                    sys.stdout.write(ch)
                    sys.stdout.flush()
                    return 0
    finally:
        termios.tcsetattr(fd, termios.TCSADRAIN, original_mode)


def start_async_check(pw: str):
    """Check the password with `dscl -authonly` in the background.

    stdout is a pipe so the input loop can select() on it and wake up when
    the check finishes."""
    if not pw:
        return None
    try:
        return subprocess.Popen(
            ["dscl", ".", "-authonly", os.environ["USER"], pw],
            stdout=subprocess.PIPE,
            stderr=subprocess.DEVNULL,
        )
    except OSError:
        return None


def draw(stdscr, buf: str, error: bool):
    stdscr.erase()
    height, width = stdscr.getmaxyx()

    icon_y = height // 2 - 1
    input_y = height // 2 + 1

    def center_x(text_width: int) -> int:
        return max(0, (width - text_width) // 2)

    if 0 <= icon_y < height:
        if error:
            msg = "wrong password"
            x = center_x(len(msg))
            try:
                stdscr.addstr(icon_y, x, msg, curses.color_pair(ERROR) | curses.A_BOLD)
            except curses.error:
                pass
        else:
            # this glyph is 1 cell wide
            x = center_x(1)
            try:
                stdscr.addstr(icon_y, x, ICON, curses.color_pair(ACCENT) | curses.A_BOLD)
            except curses.error:
                pass

    masked = "•" * len(buf)
    prompt = "❯ "
    INPUT_FIELD_WIDTH = 20
    if 0 <= input_y < height:
        field_width = min(len(prompt) + INPUT_FIELD_WIDTH, width)
        x = min(center_x(field_width) + INPUT_HORIZONTAL_OFFSET, width - field_width)
        visible_width = max(0, field_width - len(prompt))
        visible_masked = masked[-visible_width:] if visible_width else ""
        try:
            stdscr.addstr(input_y, x, prompt, curses.color_pair(ACCENT) | curses.A_BOLD)
            stdscr.addstr(visible_masked)
        except curses.error:
            pass
        cursor_x = x + len(prompt) + len(visible_masked)
        curses.curs_set(1)
        try:
            stdscr.move(input_y, min(cursor_x, width - 1))
        except curses.error:
            pass

    stdscr.refresh()


def sync_geometry(stdscr):
    """Resize curses' drawing window to the kernel's current PTY geometry."""
    try:
        size = os.get_terminal_size(0)
    except OSError:
        return
    height, width = stdscr.getmaxyx()
    if (height, width) != (size.lines, size.columns):
        curses.resizeterm(size.lines, size.columns)


def main(stdscr) -> int:
    curses.curs_set(1)
    curses.start_color()
    curses.use_default_colors()
    curses.init_pair(ACCENT, 117, -1)  # light blue (matches the earlier gum version)
    curses.init_pair(ERROR, 196, -1)   # red
    curses.init_pair(NORMAL, -1, -1)
    stdscr.bkgd(' ', curses.color_pair(NORMAL))
    stdscr.keypad(False)

    stdscr.clear()
    stdscr.refresh()
    curses.doupdate()

    seed = os.environ.get("LOCK_PROMPT_SEED", "")
    buf = seed if len(seed) == 1 and seed in ALLOWED_PASSWORD_CHARACTERS else ""
    error = False
    pending_proc = None  # in-flight background password check, if any
    pending_value = None
    submitted_value = None
    # Check the password once typing pauses for 75 ms, not on every key.
    check_due_at = time.monotonic() + 0.075 if buf else None

    error_until = None  # timestamp the "wrong password" message should clear at
    input_queue = []
    decoder = codecs.getincrementaldecoder("utf-8")("ignore")
    escape_state = None
    escape_due_at = None

    while True:
        sync_geometry(stdscr)
        draw(stdscr, buf, error)
        watch = [0]
        if pending_proc is not None:
            watch.append(pending_proc.stdout.fileno())
        deadlines = []
        if error_until is not None:
            deadlines.append(error_until)
        if check_due_at is not None and pending_proc is None:
            deadlines.append(check_due_at)
        if escape_due_at is not None:
            deadlines.append(escape_due_at)
        timeout = max(0.0, min(deadlines) - time.monotonic()) if deadlines else None
        if input_queue:
            ready = [0]
        else:
            try:
                ready, _, _ = select.select(watch, [], [], timeout)
            except KeyboardInterrupt:
                return 1

        if not ready:
            now = time.monotonic()
            if error_until is not None and now >= error_until:
                error = False
                error_until = None
            if check_due_at is not None and now >= check_due_at and pending_proc is None:
                pending_value = buf
                pending_proc = start_async_check(pending_value)
                check_due_at = None
            if escape_due_at is not None and now >= escape_due_at:
                was_lone_escape = escape_state == "escape"
                escape_state = None
                escape_due_at = None
                if was_lone_escape:
                    return 1
            continue

        if pending_proc is not None and pending_proc.stdout.fileno() in ready:
            pending_proc.stdout.read()
            pending_proc.wait()
            matched = pending_proc.returncode == 0
            pending_proc.stdout.close()
            pending_proc = None
            checked_value = pending_value
            pending_value = None
            if matched and checked_value == buf:
                return 0
            if submitted_value == checked_value and checked_value == buf:
                buf = ""
                error = True
                error_until = time.monotonic() + 2
                check_due_at = None
                submitted_value = None
            elif check_due_at is not None and check_due_at <= time.monotonic():
                # A key arrived while the prior check was in flight. Start
                # the fresh check on the next loop without any key-path wait.
                check_due_at = time.monotonic()
            continue

        if 0 not in ready:
            continue

        if not input_queue:
            try:
                raw = os.read(0, 4096)
            except InterruptedError:
                continue
            except KeyboardInterrupt:
                return 1
            if not raw:
                return 1
            decoded = decoder.decode(raw)
            filtered, escape_state = filter_terminal_input(decoded, escape_state)
            input_queue.extend(filtered)
            escape_due_at = (
                time.monotonic() + 0.075 if escape_state is not None else None
            )
            if not input_queue:
                continue
        ch = input_queue.pop(0)

        if ch in ("\n", "\r"):
            # Enter also uses the asynchronous path; submitting must not
            # freeze the UI while Directory Services answers.
            if buf:
                submitted_value = buf
                if pending_proc is None:
                    check_due_at = time.monotonic()
            continue
        if ch in ("\x7f", "\x08"):
            buf = buf[:-1]
            error = False
            error_until = None
            submitted_value = None
            check_due_at = time.monotonic() + 0.075 if buf else None
            continue
        if ch in ALLOWED_PASSWORD_CHARACTERS:
            buf += ch
            error = False
            error_until = None
            submitted_value = None
            check_due_at = time.monotonic() + 0.075
            continue
        # ignore anything else (arrow keys, etc.)


if __name__ == "__main__":
    if sys.argv[1:] == ["--read-wake-key"]:
        try:
            result = read_wake_key()
        except (KeyboardInterrupt, OSError, termios.error):
            result = 1
    else:
        try:
            result = curses.wrapper(main)
        except Exception:
            result = 1
    sys.exit(result)
