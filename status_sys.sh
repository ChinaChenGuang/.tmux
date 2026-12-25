#!/usr/bin/env bash
# Lightweight zero-fork CPU & Battery status-right generator for tmux (Gruvbox Dark).
# Uses RAM tmpfs cache with short-interval debounce and hides BAT on machines without a battery.

set -u

uid="${UID:-0}"
if [ -n "${XDG_RUNTIME_DIR:-}" ] && [ -d "$XDG_RUNTIME_DIR" ] && [ -w "$XDG_RUNTIME_DIR" ]; then
    cache_dir="$XDG_RUNTIME_DIR"
elif [ -d /dev/shm ] && [ -w /dev/shm ]; then
    cache_dir="/dev/shm"
else
    cache_dir="/tmp"
fi
cache="${cache_dir}/tmux_cpu_stat_${uid}"
cache_tmp="${cache}.tmp.$$"

read -r _ user nice sys idle iowait irq softirq steal _ < /proc/stat
total=$((user + nice + sys + idle + iowait + irq + softirq + steal))
idle_all=$((idle + iowait))

cpu_pct=0
write_cache=1
if [ -r "$cache" ] && read -r prev_total prev_idle prev_pct < "$cache" 2>/dev/null; then
    dt=$((total - prev_total))
    di=$((idle_all - prev_idle))
    if [ "$dt" -ge 25 ] && [ "$di" -ge 0 ] && [ "$dt" -ge "$di" ]; then
        cpu_pct=$((( (dt - di) * 100 + dt / 2 ) / dt))
    elif [ "$dt" -ge 0 ] && [ "$dt" -lt 25 ] && [ -n "${prev_pct:-}" ]; then
        case "$prev_pct" in
            ''|*[!0-9]*) cpu_pct=0 ;;
            *) cpu_pct="$prev_pct"; write_cache=0 ;;
        esac
    elif [ "$total" -gt 0 ]; then
        cpu_pct=$((( (total - idle_all) * 100 + total / 2 ) / total))
    fi
elif [ "$total" -gt 0 ]; then
    cpu_pct=$((( (total - idle_all) * 100 + total / 2 ) / total))
fi

[ "$cpu_pct" -lt 0 ] && cpu_pct=0
[ "$cpu_pct" -gt 100 ] && cpu_pct=100

if [ "$write_cache" -eq 1 ]; then
    if printf '%s %s %s\n' "$total" "$idle_all" "$cpu_pct" > "$cache_tmp" 2>/dev/null; then
        mv -f "$cache_tmp" "$cache" 2>/dev/null || rm -f "$cache_tmp"
    fi
fi

if [ "$cpu_pct" -ge 80 ]; then
    printf '#[fg=#fb4934,bg=#282828,bold] CPU %d%% #[nobold,bg=#1d2021] ' "$cpu_pct"
else
    printf '#[fg=#a89984,bg=#282828] CPU %d%% #[bg=#1d2021] ' "$cpu_pct"
fi

for cap_file in /sys/class/power_supply/BAT*/capacity; do
    [ -r "$cap_file" ] || continue
    cap=""
    read -r cap < "$cap_file" 2>/dev/null || true
    cap="${cap//[[:space:]]/}"
    case "$cap" in
        ''|*[!0-9]*) continue ;;
    esac

    status=""
    status_file="${cap_file%/capacity}/status"
    if [ -r "$status_file" ]; then
        read -r status < "$status_file" 2>/dev/null || true
        status="${status//$'\r'/}"
    fi

    suffix=""
    [ "$status" = "Charging" ] && suffix="+"

    if [ "$cap" -le 20 ] && [ "$status" != "Charging" ]; then
        printf '#[fg=#fb4934,bg=#282828,bold] BAT %d%%%s #[nobold,bg=#1d2021] ' "$cap" "$suffix"
    else
        printf '#[fg=#a89984,bg=#282828] BAT %d%%%s #[bg=#1d2021] ' "$cap" "$suffix"
    fi
    break
done
