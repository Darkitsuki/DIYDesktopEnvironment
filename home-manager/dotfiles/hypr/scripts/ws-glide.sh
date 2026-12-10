#!/usr/bin/env bash
set -uo pipefail

target="${1:-}"
if [[ ! "$target" =~ ^[1-9][0-9]*$ ]]; then
    exit 1
fi

STEP_SPEED="${WS_GLIDE_STEP_SPEED:-1.6}"
STEP_DELAY="${WS_GLIDE_STEP_DELAY:-0.145}"
LAND_SPEED="${WS_GLIDE_LAND_SPEED:-4.0}"
PID_FILE="/tmp/hypr-ws-glide-${UID}.pid"

KILLED_PREV=0
ANIM_OVERRIDDEN=0

set_ws_anim() {
    local speed="$1"
    local bezier="$2"
    hyprctl eval "hl.animation({ leaf = \"workspaces\", enabled = true, speed = ${speed}, bezier = \"${bezier}\", style = \"slide\" }); hl.animation({ leaf = \"workspacesIn\", enabled = true, speed = ${speed}, bezier = \"${bezier}\", style = \"slide\" }); hl.animation({ leaf = \"workspacesOut\", enabled = true, speed = ${speed}, bezier = \"${bezier}\", style = \"slide\" })" >/dev/null 2>&1
}

eval_anim_and_focus() {
    local speed="$1"
    local bezier="$2"
    local ws_id="$3"
    hyprctl eval "hl.animation({ leaf = \"workspaces\", enabled = true, speed = ${speed}, bezier = \"${bezier}\", style = \"slide\" }); hl.animation({ leaf = \"workspacesIn\", enabled = true, speed = ${speed}, bezier = \"${bezier}\", style = \"slide\" }); hl.animation({ leaf = \"workspacesOut\", enabled = true, speed = ${speed}, bezier = \"${bezier}\", style = \"slide\" }); hl.dispatch(hl.dsp.focus({ workspace = ${ws_id} }))" >/dev/null 2>&1
}

restore_ws_anim() {
    set_ws_anim "$LAND_SPEED" "oneUiGlide"
}

dispatch_ws() {
    hyprctl dispatch "hl.dsp.focus({ workspace = $1 })" >/dev/null 2>&1
}

if [[ -f "$PID_FILE" ]]; then
    old_pid="$(cat "$PID_FILE" 2>/dev/null || true)"
    if [[ "$old_pid" =~ ^[0-9]+$ && "$old_pid" -ne "$$" ]] && kill -0 "$old_pid" 2>/dev/null; then
        if ps -p "$old_pid" -o args= 2>/dev/null | grep -q "ws-glide.sh"; then
            kill "$old_pid" 2>/dev/null || true
            KILLED_PREV=1
        fi
    fi
fi

printf '%s\n' "$$" > "$PID_FILE"

cleanup() {
    if [[ -f "$PID_FILE" ]] && [[ "$(cat "$PID_FILE" 2>/dev/null || true)" == "$$" ]]; then
        if (( ANIM_OVERRIDDEN == 1 )); then
            restore_ws_anim
            ANIM_OVERRIDDEN=0
        fi
        rm -f "$PID_FILE"
    fi
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

IFS=$'\t' read -r mon current < <(
    hyprctl monitors -j 2>/dev/null | jq -r '
        (map(select(.focused == true))[0] // .[0])
        | "\(.name // "")\t\(.activeWorkspace.id // 0)"
    '
)

if [[ -z "${mon:-}" || ! "${current:-}" =~ ^[1-9][0-9]*$ ]]; then
    if (( KILLED_PREV == 1 )); then
        eval_anim_and_focus "$LAND_SPEED" "oneUiGlide" "$target"
    else
        dispatch_ws "$target"
    fi
    exit 0
fi

if (( current == target )); then
    if (( KILLED_PREV == 1 )); then
        restore_ws_anim
    fi
    exit 0
fi

diff=$(( target > current ? target - current : current - target ))
if (( diff <= 1 )) || awk -v d="$STEP_DELAY" 'BEGIN { exit !(d + 0 <= 0) }'; then
    if (( KILLED_PREV == 1 )); then
        eval_anim_and_focus "$LAND_SPEED" "oneUiGlide" "$target"
    else
        dispatch_ws "$target"
    fi
    exit 0
fi

if (( target > current )); then
    mapfile -t INTERMEDIATE < <(
        hyprctl workspaces -j 2>/dev/null | jq -r --arg mon "$mon" --argjson cur "$current" --argjson tgt "$target" '
            [ .[] | select(.monitor == $mon and .id > $cur and .id < $tgt and (.windows // 0) > 0 and (.hasfullscreen // false) == false) | .id ]
            | sort | .[]
        '
    )
else
    mapfile -t INTERMEDIATE < <(
        hyprctl workspaces -j 2>/dev/null | jq -r --arg mon "$mon" --argjson cur "$current" --argjson tgt "$target" '
            [ .[] | select(.monitor == $mon and .id < $cur and .id > $tgt and (.windows // 0) > 0 and (.hasfullscreen // false) == false) | .id ]
            | sort | reverse | .[]
        '
    )
fi

if (( ${#INTERMEDIATE[@]} == 0 )); then
    if (( KILLED_PREV == 1 )); then
        eval_anim_and_focus "$LAND_SPEED" "oneUiGlide" "$target"
    else
        dispatch_ws "$target"
    fi
    exit 0
fi

ANIM_OVERRIDDEN=1
eval_anim_and_focus "$STEP_SPEED" "linear" "${INTERMEDIATE[0]}"
sleep "$STEP_DELAY"

for (( i = 1; i < ${#INTERMEDIATE[@]}; i++ )); do
    ws="${INTERMEDIATE[$i]}"
    [[ "$ws" =~ ^[1-9][0-9]*$ ]] || continue
    dispatch_ws "$ws"
    sleep "$STEP_DELAY"
done

eval_anim_and_focus "$LAND_SPEED" "oneUiGlide" "$target"
ANIM_OVERRIDDEN=0
