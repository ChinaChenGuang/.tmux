#!/usr/bin/env bash
# Safely reap abandoned unnamed (pure-digit) tmux sessions on client-detached.
# Never kills named sessions, multi-window/multi-pane sessions, or shells with active child processes.

set -u

sock="${1:-}"
tmux_cmd=(tmux)
[ -n "$sock" ] && tmux_cmd=(tmux -S "$sock")

has_children() {
    local pid="$1" c f
    if [ -d "/proc/$pid/task" ]; then
        for f in "/proc/$pid/task"/*/children; do
            [ -r "$f" ] || continue
            read -r c < "$f" 2>/dev/null || true
            [ -n "$c" ] && return 0
        done
        return 1
    fi
    if command -v pgrep >/dev/null 2>&1; then
        pgrep -P "$pid" >/dev/null 2>&1
        return $?
    fi
    if command -v ps >/dev/null 2>&1; then
        [ -n "$(ps -o pid= --ppid "$pid" 2>/dev/null)" ]
        return $?
    fi
    # Fail safe: if process inspection is unavailable, never kill the session.
    return 0
}

"${tmux_cmd[@]}" list-panes -a -F '#{session_name} #{session_attached} #{session_windows} #{window_panes} #{pane_pid}' 2>/dev/null |
while read -r s att win panes pid; do
    case "$s" in
        ''|*[!0-9]*) continue ;;
    esac
    [ "$att" = "0" ] && [ "$win" = "1" ] && [ "$panes" = "1" ] && [ -n "$pid" ] || continue
    if ! has_children "$pid"; then
        "${tmux_cmd[@]}" kill-session -t "=$s" 2>/dev/null || true
    fi
done
