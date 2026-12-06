#!/usr/bin/env bash
# Smart hyprlock wrapper: places UI widgets on an active external monitor when
# connected, falling back to the internal display (empty $primary_monitor).

if pidof hyprlock >/dev/null 2>&1; then
    exit 0
fi

PRIMARY_MON=$(hyprctl monitors 2>/dev/null | awk '/^Monitor / && $2 ~ /^(HDMI|DP|USB-C|DVI|VGA)/ {print $2; exit}')
CACHE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}"
mkdir -p "$CACHE_DIR"
printf '$primary_monitor = %s\n' "$PRIMARY_MON" > "$CACHE_DIR/hyprlock-primary-monitor.conf"

exec hyprlock "$@"
