#!/usr/bin/env bash
set -uo pipefail

target="${1:-}"
if [[ ! "$target" =~ ^[1-9][0-9]*$ ]]; then
    exit 1
fi

STEP_DELAY="${WS_GLIDE_STEP_DELAY:-0.075}"
PID_FILE="/tmp/hypr-ws-glide-${UID}.pid"

if [[ -f "$PID_FILE" ]]; then
    old_pid="$(cat "$PID_FILE" 2>/dev/null || true)"
    if [[ "$old_pid" =~ ^[0-9]+$ && "$old_pid" -ne "$$" ]] && kill -0 "$old_pid" 2>/dev/null; then
        if ps -p "$old_pid" -o args= 2>/dev/null | grep -q "ws-glide.sh"; then
            kill "$old_pid" 2>/dev/null || true
        fi
    fi
fi

printf '%s\n' "$$" > "$PID_FILE"

cleanup() {
    if [[ -f "$PID_FILE" ]] && [[ "$(cat "$PID_FILE" 2>/dev/null || true)" == "$$" ]]; then
        rm -f "$PID_FILE"
    fi
}
trap cleanup EXIT

dispatch_ws() {
    hyprctl dispatch "hl.dsp.focus({ workspace = $1 })" >/dev/null 2>&1
}

IFS=$'\t' read -r mon current < <(
    hyprctl monitors -j 2>/dev/null | jq -r '
        (map(select(.focused == true))[0] // .[0])
        | "\(.name // "")\t\(.activeWorkspace.id // 0)"
    '
)

if [[ -z "${mon:-}" || ! "${current:-}" =~ ^[1-9][0-9]*$ ]]; then
    dispatch_ws "$target"
    exit 0
fi

if (( current == target )); then
    exit 0
fi

diff=$(( target > current ? target - current : current - target ))
if (( diff <= 1 )) || awk -v d="$STEP_DELAY" 'BEGIN { exit !(d + 0 <= 0) }'; then
    dispatch_ws "$target"
    exit 0
fi

if (( target > current )); then
    mapfile -t steps < <(
        hyprctl workspaces -j 2>/dev/null | jq -r --arg mon "$mon" --argjson cur "$current" --argjson tgt "$target" '
            [ .[] | select(.monitor == $mon and .id > $cur and .id < $tgt and (.windows // 0) > 0 and (.hasfullscreen // false) == false) | .id ]
            | sort | .[]
        '
    )
else
    mapfile -t steps < <(
        hyprctl workspaces -j 2>/dev/null | jq -r --arg mon "$mon" --argjson cur "$current" --argjson tgt "$target" '
            [ .[] | select(.monitor == $mon and .id < $cur and .id > $tgt and (.windows // 0) > 0 and (.hasfullscreen // false) == false) | .id ]
            | sort | reverse | .[]
        '
    )
fi

for ws in "${steps[@]}"; do
    [[ "$ws" =~ ^[1-9][0-9]*$ ]] || continue
    dispatch_ws "$ws"
    sleep "$STEP_DELAY"
done

dispatch_ws "$target"
