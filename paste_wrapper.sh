#!/usr/bin/env bash
# Smart clipboard paste wrapper for tmux (Wayland / X11) with live client env sync and 1s hang timeout.

set -u

if [ -n "${TMUX:-}" ] && command -v tmux >/dev/null 2>&1; then
    read -r client_pid client_display < <(
        tmux display-message -p '#{client_pid} #{client_display}' 2>/dev/null
    ) || true

    if [ -n "${client_pid:-}" ] && [ -r "/proc/$client_pid/environ" ]; then
        client_wayland=""
        client_disp=""
        while IFS='=' read -r -d '' k v; do
            case "$k" in
                WAYLAND_DISPLAY) client_wayland="$v" ;;
                DISPLAY) client_disp="$v" ;;
            esac
        done < "/proc/$client_pid/environ"
        export WAYLAND_DISPLAY="${client_wayland:-}"
        export DISPLAY="${client_disp:-${client_display:-}}"
    elif [ -n "${client_display:-}" ]; then
        export DISPLAY="$client_display"
    fi
fi

run_clip() {
    if command -v timeout >/dev/null 2>&1; then
        timeout 1 "$@" 2>/dev/null
    else
        "$@" 2>/dev/null
    fi
}

if [ -n "${WAYLAND_DISPLAY:-}" ] && command -v wl-paste >/dev/null 2>&1; then
    run_clip wl-paste --no-newline
elif [ -n "${DISPLAY:-}" ] && command -v xclip >/dev/null 2>&1; then
    run_clip xclip -selection clipboard -o
elif [ -n "${DISPLAY:-}" ] && command -v xsel >/dev/null 2>&1; then
    run_clip xsel -b -o
fi
