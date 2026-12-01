#!/bin/bash
# Entry point for the lock window, kept separate so Ghostty only asks for permission once.

exec "$HOME/.config/rift/scripts/lock-wrapper.sh"
