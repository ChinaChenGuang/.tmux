#!/usr/bin/env bash
# Lightweight native CPU & Battery status-right generator for tmux (Gruvbox Dark).
# Automatically hides BAT on headless/desktop machines without a battery.

set -u

uid="${UID:-$(id -u)}"
cache="/tmp/tmux_cpu_stat_${uid}"
cache_tmp="${cache}.tmp.$$"

read -r _ user nice sys idle iowait irq softirq steal _ < /proc/stat
total=$((user + nice + sys + idle + iowait + irq + softirq + steal))
idle_all=$((idle + iowait))

cpu_pct=0
if [ -r "$cache" ] && read -r prev_total prev_idle < "$cache" 2>/dev/null; then
    dt=$((total - prev_total))
    di=$((idle_all - prev_idle))
    if [ "$dt" -gt 0 ]; then
        cpu_pct=$((( (dt - di) * 100 + dt / 2 ) / dt))
    elif [ "$total" -gt 0 ]; then
        cpu_pct=$((( (total - idle_all) * 100 + total / 2 ) / total))
    fi
elif [ "$total" -gt 0 ]; then
    cpu_pct=$((( (total - idle_all) * 100 + total / 2 ) / total))
fi

[ "$cpu_pct" -lt 0 ] && cpu_pct=0
[ "$cpu_pct" -gt 100 ] && cpu_pct=100

if printf '%s %s\n' "$total" "$idle_all" > "$cache_tmp" 2>/dev/null; then
    mv -f "$cache_tmp" "$cache" 2>/dev/null || rm -f "$cache_tmp"
fi

if [ "$cpu_pct" -ge 80 ]; then
    printf '#[fg=#fb4934,bg=#282828,bold] CPU %d%% #[nobold,bg=#1d2021] ' "$cpu_pct"
else
    printf '#[fg=#a89984,bg=#282828] CPU %d%% #[bg=#1d2021] ' "$cpu_pct"
fi

for cap_file in /sys/class/power_supply/BAT*/capacity; do
    [ -r "$cap_file" ] || continue
    cap=$(tr -d '[:space:]' < "$cap_file" 2>/dev/null)
    case "$cap" in
        ''|*[!0-9]*) continue ;;
    esac

    status=""
    status_file="${cap_file%/capacity}/status"
    [ -r "$status_file" ] && status=$(tr -d '\r\n' < "$status_file" 2>/dev/null)

    suffix=""
    [ "$status" = "Charging" ] && suffix="+"

    if [ "$cap" -le 20 ] && [ "$status" != "Charging" ]; then
        printf '#[fg=#fb4934,bg=#282828,bold] BAT %d%%%s #[nobold,bg=#1d2021] ' "$cap" "$suffix"
    else
        printf '#[fg=#a89984,bg=#282828] BAT %d%%%s #[bg=#1d2021] ' "$cap" "$suffix"
    fi
    break
done
