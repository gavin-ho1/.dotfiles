#!/usr/bin/env python3
"""Run a TUI saver in an isolated PTY and relay only its display output.
"""

import fcntl
import os
import pty
import select
import signal
import struct
import sys
import termios
import time


def terminal_size(fd: int) -> bytes:
    try:
        return fcntl.ioctl(fd, termios.TIOCGWINSZ, b"\0" * 8)
    except OSError:
        return struct.pack("HHHH", 24, 80, 0, 0)


def main(argv: list[str]) -> int:
    if not argv:
        return 2

    child_pid, master = pty.fork()
    if child_pid == 0:
        try:
            os.execvp("/bin/sh", ["/bin/sh", "-c", " ".join(argv)])
        except OSError as exc:
            os.write(2, f"lock-saver: {exc}\r\n".encode())
            os._exit(127)

    fcntl.ioctl(master, termios.TIOCSWINSZ, terminal_size(1))
    stopping = False
    returncode = None

    def poll_child():
        nonlocal returncode
        if returncode is not None:
            return returncode
        try:
            waited_pid, status = os.waitpid(child_pid, os.WNOHANG)
        except ChildProcessError:
            return returncode
        if waited_pid:
            returncode = os.waitstatus_to_exitcode(status)
        return returncode

    def stop(_signum=None, _frame=None):
        nonlocal stopping
        if stopping:
            return
        stopping = True
        try:
            os.killpg(child_pid, signal.SIGTERM)
        except (ProcessLookupError, PermissionError):
            pass

    def resize(_signum=None, _frame=None):
        try:
            fcntl.ioctl(master, termios.TIOCSWINSZ, terminal_size(1))
            os.killpg(child_pid, signal.SIGWINCH)
        except (OSError, ProcessLookupError, PermissionError):
            pass

    def drain(timeout):
        # Discard output so an exiting saver never blocks on a full pty.
        try:
            ready, _, _ = select.select([master], [], [], timeout)
            if master in ready:
                os.read(master, 65536)
        except OSError:
            time.sleep(timeout)

    for sig in (signal.SIGINT, signal.SIGTERM, signal.SIGHUP):
        signal.signal(sig, stop)
    signal.signal(signal.SIGWINCH, resize)

    try:
        while poll_child() is None:
            ready, _, _ = select.select([master], [], [], 0.1)
            if master not in ready:
                continue
            try:
                data = os.read(master, 65536)
            except OSError:
                break
            if not data:
                break
            try:
                view = memoryview(data)
                while view:
                    view = view[os.write(1, view) :]
            except OSError:
                # The lock window's terminal is gone.
                break
    finally:
        stop()
        deadline = time.monotonic() + 0.5
        while poll_child() is None and time.monotonic() < deadline:
            drain(0.01)
        if poll_child() is None:
            try:
                os.killpg(child_pid, signal.SIGKILL)
            except (ProcessLookupError, PermissionError):
                pass
        # Closing the master lets a killed saver finish exiting even if it
        # still has unread output, so the wait below can't hang.
        os.close(master)
        deadline = time.monotonic() + 2
        while poll_child() is None and time.monotonic() < deadline:
            time.sleep(0.01)
    return returncode or 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
