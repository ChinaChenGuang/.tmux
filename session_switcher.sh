#!/usr/bin/env bash
# Modern session & project switcher for tmux.
# Priority: sesh -> fzf (+ zoxide) -> tmux choose-tree fallback.

set -u

if command -v sesh >/dev/null 2>&1; then
    target="$(sesh picker -Hds)" || exit 0
    if [ -n "$target" ]; then
        exec sesh connect "$target"
    fi
    exit 0
fi

if command -v fzf >/dev/null 2>&1; then
    list_candidates() {
        tmux list-sessions -F '[tmux] #{session_name}' 2>/dev/null || true
        if command -v zoxide >/dev/null 2>&1; then
            zoxide query -l 2>/dev/null | sed 's/^/[dir] /'
        fi
    }

    selection="$(list_candidates | fzf --reverse --prompt="Session > " --header="Enter: switch/create | Esc: cancel")" || exit 0
    [ -z "$selection" ] && exit 0

    case "$selection" in
        "[tmux] "*)
            session_name="${selection#\[tmux\] }"
            exec tmux switch-client -t "=$session_name"
            ;;
        "[dir] "*)
            dir_path="${selection#\[dir\] }"
            base_name="$(basename "$dir_path")"
            session_name="$(printf '%s' "$base_name" | tr '.:' '__')"
            if ! tmux has-session -t "=$session_name" 2>/dev/null; then
                tmux new-session -d -s "$session_name" -c "$dir_path"
            fi
            exec tmux switch-client -t "=$session_name"
            ;;
    esac
    exit 0
fi

tmux display-message "Hint: install sesh or fzf for fuzzy session switching; opening choose-tree"
exec tmux choose-tree -Zs
