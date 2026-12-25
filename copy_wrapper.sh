#!/usr/bin/env bash
# Smart clipboard copy wrapper for tmux (Wayland / X11 / SSH OSC 52).
# Reads live environment from the active attached client PID so detach/reattach never uses stale DISPLAY/SSH state.

set -u

is_ssh=""
target_tty=""

if [ -n "${TMUX:-}" ] && command -v tmux >/dev/null 2>&1; then
    read -r client_pid client_tty client_display < <(
        tmux display-message -p '#{client_pid} #{client_tty} #{client_display}' 2>/dev/null
    ) || true
    target_tty="${client_tty:-}"

    if [ -n "${client_pid:-}" ] && [ -r "/proc/$client_pid/environ" ]; then
        client_wayland=""
        client_disp=""
        while IFS='=' read -r -d '' k v; do
            case "$k" in
                WAYLAND_DISPLAY) client_wayland="$v" ;;
                DISPLAY) client_disp="$v" ;;
                SSH_CONNECTION|SSH_CLIENT|SSH_TTY) [ -n "$v" ] && is_ssh=1 ;;
            esac
        done < "/proc/$client_pid/environ"
        export WAYLAND_DISPLAY="${client_wayland:-}"
        export DISPLAY="${client_disp:-${client_display:-}}"
    else
        [ -n "${client_display:-}" ] && export DISPLAY="$client_display"
        if tmux show-environment 2>/dev/null | grep -qE '^SSH_(CONNECTION|CLIENT)='; then
            is_ssh=1
        fi
    fi
fi

# Preserve exact clipboard bytes (strip trailing newline only if none existed; command substitution strips trailing \n, so append sentinel)
input="$(cat; printf x)"
input="${input%x}"

# --- 1. Local GUI clipboard (Wayland / X11) ---
# Redirect stdout/stderr to /dev/null so background selection-holder daemons (wl-copy / xclip) never hold tmux pipe open.
if [ -n "${WAYLAND_DISPLAY:-}" ] && command -v wl-copy >/dev/null 2>&1; then
    printf '%s' "$input" | wl-copy >/dev/null 2>&1
elif [ -n "${DISPLAY:-}" ] && command -v xclip >/dev/null 2>&1; then
    printf '%s' "$input" | xclip -selection clipboard -i >/dev/null 2>&1
    printf '%s' "$input" | xclip -selection primary -i >/dev/null 2>&1
elif [ -n "${DISPLAY:-}" ] && command -v xsel >/dev/null 2>&1; then
    if command -v timeout >/dev/null 2>&1; then
        printf '%s' "$input" | timeout 1 xsel -b -i >/dev/null 2>&1 || true
    else
        printf '%s' "$input" | xsel -b -i >/dev/null 2>&1 || true
    fi
fi

# --- 2. OSC 52 (sync to remote SSH host terminal) ---
# Only emit OSC 52 when the active client is over SSH (prevents garbage output in local unsupported terminals),
# and cap raw payload at 74,994 bytes (<100 KB base64) so multi-MB copies never flood client_tty.
if [ -n "$is_ssh" ] && [ -n "$target_tty" ] && [ -w "$target_tty" ] && command -v base64 >/dev/null 2>&1; then
    byte_len=$(LC_ALL=C; printf '%s' "${#input}")
    if [ "$byte_len" -le 74994 ]; then
        payload=$(printf '%s' "$input" | base64 | tr -d '\r\n')
        printf '\033]52;c;%s\a' "$payload" > "$target_tty"
    fi
fi
