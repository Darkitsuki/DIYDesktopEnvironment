#!/usr/bin/env bash
set -euo pipefail

CACHE_DIR="$HOME/.cache/diy-theme"
STATE_FILE="$CACHE_DIR/state.json"
QUEUE_FILE="$CACHE_DIR/queue.txt"
WALLPAPER_DIR="$HOME/Pictures/Wallpapers"
MATUGEN_CFG="$HOME/.config/matugen/config.toml"
TIMER_UNIT="diy-wallpaper-rotate.timer"
TIMER_DROPIN_DIR="$HOME/.config/systemd/user/${TIMER_UNIT}.d"
TIMER_DROPIN_FILE="$TIMER_DROPIN_DIR/interval.conf"
TRANSITION_DURATION="5"
TRANSITION_DURATION_MS="$(awk -v d="$TRANSITION_DURATION" 'BEGIN { printf "%d", d * 1000 + 0.5 }')"
WALLPAPER_DECODE_DELAY="0.3"
SNAP_DELAY="$(awk -v d="$TRANSITION_DURATION" 'BEGIN { printf "%.2f", d * 0.5 }')"
WALLPAPER_PID=""

mkdir -p "$CACHE_DIR"

wallpaper_cmd() {
  if command -v awww >/dev/null 2>&1; then
    echo "awww"
  elif command -v swww >/dev/null 2>&1; then
    echo "swww"
  else
    echo ""
  fi
}

ensure_state() {
  if [ ! -f "$STATE_FILE" ] || ! jq empty "$STATE_FILE" >/dev/null 2>&1; then
    cat >"$STATE_FILE" <<'EOF'
{
  "wallpaper": "",
  "mode": "static",
  "scheme": "scheme-tonal-spot",
  "transitionOrigin": "cursor",
  "autoRotate": false,
  "interval": "30m",
  "intervalMin": 30,
  "skipFullscreen": true
}
EOF
  fi
}

write_static_theme() {
  cat >"$CACHE_DIR/colors.json" <<EOF
{
  "mode": "static",
  "transitionDurationMs": ${TRANSITION_DURATION_MS},
  "base": "#1e1e2e",
  "mantle": "#181825",
  "crust": "#11111b",
  "surface0": "#313244",
  "surface1": "#45475a",
  "surface2": "#585b70",
  "overlay0": "#6c7086",
  "overlay1": "#7f849c",
  "text": "#cdd6f4",
  "subtext1": "#bac2de",
  "subtext0": "#a6adc8",
  "accent": "#89b4fa",
  "accentActive": "#288cff",
  "onAccent": "#11111b",
  "blue": "#89b4fa",
  "sapphire": "#74c7ec",
  "teal": "#94e2d5",
  "green": "#a6e3a1",
  "yellow": "#f9e2af",
  "peach": "#fab387",
  "red": "#f38ba8",
  "mauve": "#cba6f7"
}
EOF

  cat >"$CACHE_DIR/hyprland-colors.lua" <<'EOF'
return {
  active_border = { colors = {"rgba(288cff55)", "rgba(33ccff55)"}, angle = 45 },
  inactive_border = "rgba(595959aa)",
}
EOF

  cat >"$CACHE_DIR/ags-colors.css" <<'EOF'
@define-color base #1e1e2e;
@define-color mantle #181825;
@define-color crust #11111b;
@define-color surface0 #313244;
@define-color surface1 #45475a;
@define-color surface2 #585b70;
@define-color overlay0 #6c7086;
@define-color text #cdd6f4;
@define-color subtext0 #a6adc8;
@define-color subtext1 #bac2de;
@define-color blue #89b4fa;
@define-color electric_blue #288cff;
@define-color on_accent #11111b;
@define-color sapphire #74c7ec;
@define-color sky #89dceb;
@define-color red #f38ba8;
EOF

  cat >"$CACHE_DIR/gtk-colors.css" <<'EOF'
@define-color theme_fg_color #cdd6f4;
@define-color theme_text_color #cdd6f4;
@define-color theme_bg_color #1e1e2e;
@define-color theme_base_color #1e1e2e;
@define-color theme_selected_bg_color #288cff;
@define-color theme_selected_fg_color #11111b;

@define-color insensitive_bg_color #181825;
@define-color insensitive_fg_color #6c7086;
@define-color insensitive_base_color #181825;

@define-color theme_unfocused_fg_color #a6adc8;
@define-color theme_unfocused_text_color #a6adc8;
@define-color theme_unfocused_bg_color #1e1e2e;
@define-color theme_unfocused_base_color #1e1e2e;
@define-color theme_unfocused_selected_bg_color rgba(40, 140, 255, 0.25);
@define-color theme_unfocused_selected_fg_color #cdd6f4;

@define-color borders #313244;
@define-color unfocused_borders #313244;
@define-color content_view_bg #1e1e2e;
@define-color text_view_bg #1e1e2e;

@define-color accent_color #89b4fa;
@define-color accent_bg_color #288cff;
@define-color accent_fg_color #11111b;
@define-color window_bg_color #1e1e2e;
@define-color window_fg_color #cdd6f4;
@define-color view_bg_color #1e1e2e;
@define-color view_fg_color #cdd6f4;
@define-color headerbar_bg_color #181825;
@define-color headerbar_fg_color #cdd6f4;
@define-color headerbar_border_color #313244;
@define-color headerbar_backdrop_color #11111b;
@define-color sidebar_bg_color #181825;
@define-color sidebar_fg_color #cdd6f4;
@define-color sidebar_backdrop_color #11111b;
@define-color sidebar_shade_color rgba(17, 17, 27, 0.35);
@define-color card_bg_color #313244;
@define-color card_fg_color #cdd6f4;
@define-color popover_bg_color #181825;
@define-color popover_fg_color #cdd6f4;
@define-color dialog_bg_color #1e1e2e;
@define-color dialog_fg_color #cdd6f4;
@define-color surface0 #313244;
@define-color surface1 #45475a;
EOF

  cat >"$CACHE_DIR/kitty-colors.conf" <<'EOF'
cursor                       #89b4fa
cursor_text_color            #1e1e2e
cursor_trail_color           #288cff

background                   #1e1e2e
foreground                   #cdd6f4
selection_foreground         #1e1e2e
selection_background         #89b4fa
url_color                    #89b4fa

active_tab_foreground        #11111b
active_tab_background        #89b4fa
inactive_tab_foreground      #a6adc8
inactive_tab_background      #181825
EOF

  cat >"$CACHE_DIR/hyprlock-colors.conf" <<'EOF'
$base     = rgb(30, 30, 46)
$mantle   = rgb(24, 24, 37)
$surface0 = rgb(49, 50, 68)
$text     = rgb(205, 214, 244)
$subtext0 = rgb(166, 173, 200)
$blue     = rgb(137, 180, 250)
$electric = rgb(40, 140, 255)
$red      = rgb(243, 139, 168)
EOF

  cat >"$CACHE_DIR/hyprtoolkit-colors.conf" <<'EOF'
background       = 0xd91e1e2e
base             = 0xe6181825
alternate_base   = 0xff313244
text             = 0xffcdd6f4
bright_text      = 0xfff5e0dc
link_text        = 0xff89b4fa
accent           = 0xff89b4fa
accent_secondary = 0xff288cff
EOF

  cat >"$CACHE_DIR/btop.theme" <<'EOF'
# DIYDesktopEnvironment Static Theme for btop (Catppuccin Mocha + Electric Blue)

theme[main_bg]="#1e1e2e"
theme[main_fg]="#cdd6f4"
theme[title]="#89b4fa"
theme[hi_fg]="#288cff"
theme[selected_bg]="#288cff"
theme[selected_fg]="#11111b"
theme[inactive_fg]="#6c7086"
theme[graph_text]="#a6adc8"
theme[meter_bg]="#45475a"
theme[proc_misc]="#74c7ec"

theme[cpu_box]="#89b4fa"
theme[mem_box]="#94e2d5"
theme[net_box]="#cba6f7"
theme[proc_box]="#6c7086"
theme[div_line]="#45475a"

theme[temp_start]="#a6e3a1"
theme[temp_mid]="#f9e2af"
theme[temp_end]="#f38ba8"

theme[cpu_start]="#94e2d5"
theme[cpu_mid]="#89b4fa"
theme[cpu_end]="#288cff"

theme[free_start]="#94e2d5"
theme[free_mid]="#a6e3a1"
theme[free_end]="#89b4fa"

theme[cached_start]="#74c7ec"
theme[cached_mid]="#89b4fa"
theme[cached_end]="#cba6f7"

theme[available_start]="#89b4fa"
theme[available_mid]="#74c7ec"
theme[available_end]="#94e2d5"

theme[used_start]="#fab387"
theme[used_mid]="#eba0ac"
theme[used_end]="#f38ba8"

theme[download_start]="#74c7ec"
theme[download_mid]="#89b4fa"
theme[download_end]="#288cff"

theme[upload_start]="#cba6f7"
theme[upload_mid]="#f5c2e7"
theme[upload_end]="#f38ba8"

theme[process_start]="#74c7ec"
theme[process_mid]="#89b4fa"
theme[process_end]="#cba6f7"
EOF
}

reload_consumers() {
  if command -v hyprctl >/dev/null 2>&1 && [ -f "$CACHE_DIR/hyprland-colors.lua" ]; then
    hyprctl eval 'local ok, c = pcall(dofile, os.getenv("HOME") .. "/.cache/diy-theme/hyprland-colors.lua"); if ok and c then hl.config({ general = { col = { active_border = c.active_border, inactive_border = c.inactive_border } } }) end' >/dev/null 2>&1 || true
  fi

  if command -v ags >/dev/null 2>&1; then
    ags request reload-css >/dev/null 2>&1 || true
  fi

  local kitty_pids
  kitty_pids="$(pidof kitty 2>/dev/null || true)"
  if [ -n "$kitty_pids" ]; then
    # shellcheck disable=SC2086
    kill -SIGUSR1 $kitty_pids 2>/dev/null || true
  fi

  pkill -USR2 -x btop 2>/dev/null || true
}

apply_theme() {
  local mode scheme wallpaper
  mode="$(jq -r '.mode // "static"' "$STATE_FILE")"
  scheme="$(jq -r '.scheme // "scheme-tonal-spot"' "$STATE_FILE")"
  wallpaper="$(jq -r '.wallpaper // ""' "$STATE_FILE")"

  if [ -n "${WALLPAPER_PID:-}" ]; then
    sleep "$WALLPAPER_DECODE_DELAY"
  fi

  if [ "$mode" = "dynamic" ] && [ -n "$wallpaper" ] && [ -f "$wallpaper" ]; then
    matugen image "$wallpaper" -m dark -t "$scheme" --source-color-index 0 -c "$MATUGEN_CFG" -q
    local tmp_colors
    tmp_colors="$(mktemp "$CACHE_DIR/colors.json.XXXXXX")"
    jq --argjson ms "$TRANSITION_DURATION_MS" '. + {transitionDurationMs: $ms}' "$CACHE_DIR/colors.json" >"$tmp_colors"
    mv "$tmp_colors" "$CACHE_DIR/colors.json"
  else
    write_static_theme
  fi

  if [ -n "${WALLPAPER_PID:-}" ]; then
    sleep "$SNAP_DELAY"
  fi
  reload_consumers
}

compute_transition_pos() {
  local origin="$1"
  if [ "$origin" = "random" ]; then
    local seed
    seed="$(od -An -N4 -tu4 /dev/urandom | tr -d ' ')"
    awk -v s="$seed" 'BEGIN {
      srand(s + 0);
      printf "%.2f,%.2f\n", 0.10 + rand() * 0.80, 0.10 + rand() * 0.80;
    }'
    return 0
  fi

  local cpos mon_json
  cpos="$(hyprctl cursorpos 2>/dev/null || true)"
  mon_json="$(hyprctl monitors -j 2>/dev/null || true)"
  if [ -n "$cpos" ] && [ -n "$mon_json" ]; then
    local cx cy mx my mw mh
    cx="${cpos%%,*}"
    cy="${cpos#*,}"
    cx="${cx// /}"
    cy="${cy// /}"
    read -r mx my mw mh < <(printf '%s' "$mon_json" | jq -r '(map(select(.focused == true)) | .[0]) // .[0] | "\(.x // 0) \(.y // 0) \(.width // 1920) \(.height // 1080)"' 2>/dev/null || echo "0 0 1920 1080")
    if [ -n "$cx" ] && [ -n "$cy" ] && [ "${mw:-0}" -gt 0 ] && [ "${mh:-0}" -gt 0 ]; then
      awk -v cx="$cx" -v cy="$cy" -v mx="$mx" -v my="$my" -v mw="$mw" -v mh="$mh" 'BEGIN {
        nx = (cx - mx) / mw;
        ny = (cy - my) / mh;
        if (nx < 0.0) nx = 0.0; if (nx > 1.0) nx = 1.0;
        if (ny < 0.0) ny = 0.0; if (ny > 1.0) ny = 1.0;
        printf "%.2f,%.2f\n", nx, ny;
      }'
      return 0
    fi
  fi

  echo "0.50,0.50"
}

compute_multimonitor_plan() {
  local origin="$1"
  local duration="$2"
  local mon_json="$3"
  local cpos="$4"

  [ -n "$mon_json" ] || return 0
  command -v python3 >/dev/null 2>&1 || return 0

  MON_JSON="$mon_json" python3 - "$origin" "$duration" "$cpos" <<'PY'
import json, math, os, secrets, sys

origin = sys.argv[1]
duration = max(0.35, float(sys.argv[2]))
cpos = sys.argv[3].strip()

try:
    raw = json.loads(os.environ.get("MON_JSON", ""))
except Exception:
    sys.exit(0)

if not isinstance(raw, list) or len(raw) < 2:
    sys.exit(0)

monitors = []
for m in raw:
    if m.get("disabled"):
        continue
    name = m.get("name", "")
    if not name:
        continue
    scale = float(m.get("scale") or 1.0)
    if scale <= 0:
        scale = 1.0
    lw = float(m.get("width") or 1920) / scale
    lh = float(m.get("height") or 1080) / scale
    if int(m.get("transform") or 0) % 2 == 1:
        lw, lh = lh, lw
    monitors.append({
        "name": name,
        "x": float(m.get("x") or 0.0),
        "y": float(m.get("y") or 0.0),
        "lw": lw,
        "lh": lh,
        "focused": bool(m.get("focused", False)),
    })

if len(monitors) < 2:
    sys.exit(0)

rng = secrets.SystemRandom()
gx = gy = None

if origin == "random":
    m0 = max(monitors, key=lambda m: (m["x"], m["y"]))
    gx = m0["x"] + (0.10 + rng.random() * 0.80) * m0["lw"]
    gy = m0["y"] + (0.10 + rng.random() * 0.80) * m0["lh"]
else:
    if "," in cpos:
        parts = cpos.split(",", 1)
        try:
            gx = float(parts[0].strip())
            gy = float(parts[1].strip())
        except ValueError:
            gx = gy = None
    if gx is None or gy is None:
        m0 = next((m for m in monitors if m["focused"]), monitors[0])
        gx = m0["x"] + m0["lw"] * 0.5
        gy = m0["y"] + m0["lh"] * 0.5

def corners(m):
    x0, y0, x1, y1 = m["x"], m["y"], m["x"] + m["lw"], m["y"] + m["lh"]
    return ((x0, y0), (x1, y0), (x0, y1), (x1, y1))

r_max = max(
    math.hypot(cx - gx, cy - gy)
    for m in monitors
    for (cx, cy) in corners(m)
)
if r_max <= 0:
    r_max = 1.0
speed = r_max / duration

for m in monitors:
    nx = (gx - m["x"]) / m["lw"] if m["lw"] > 0 else 0.5
    ny = (gy - m["y"]) / m["lh"] if m["lh"] > 0 else 0.5
    d_exit = max(math.hypot(px - gx, py - gy) for (px, py) in corners(m))
    if nx >= 0.0 and ny >= 0.0:
        out_nx, out_ny = nx, ny
        delay_m = 0.0
        dur_m = max(0.35, d_exit / speed)
    else:
        eff_x = max(gx, m["x"])
        eff_y = max(gy, m["y"])
        out_nx = max(0.0, nx)
        out_ny = max(0.0, ny)
        d_enter = math.hypot(eff_x - gx, eff_y - gy)
        delay_m = d_enter / speed
        dur_m = max(0.35, (d_exit - d_enter) / speed)
    print(f"{m['name']}\t{out_nx:.2f},{out_ny:.2f}\t{delay_m:.2f}\t{dur_m:.2f}")
PY
}

set_wallpaper_image() {
  local img="$1"
  local cmd origin pos mon_json cpos plan
  cmd="$(wallpaper_cmd)"
  if [ -n "$cmd" ] && [ -f "$img" ]; then
    origin="$(jq -r '.transitionOrigin // "cursor"' "$STATE_FILE")"
    mon_json="$(hyprctl monitors -j 2>/dev/null || true)"
    cpos="$(hyprctl cursorpos 2>/dev/null || true)"
    plan="$(compute_multimonitor_plan "$origin" "$TRANSITION_DURATION" "$mon_json" "$cpos" 2>/dev/null || true)"

    if [ -n "$plan" ]; then
      while IFS=$'\t' read -r m_name m_pos m_delay m_dur; do
        [ -n "$m_name" ] || continue
        echo "Transition[${m_name}]: origin=${origin} pos=${m_pos} delay=${m_delay}s duration=${m_dur}s"
      done <<<"$plan"

      (
        pids=()
        while IFS=$'\t' read -r m_name m_pos m_delay m_dur; do
          [ -n "$m_name" ] || continue
          (
            if [ "$m_delay" != "0.00" ]; then
              sleep "$m_delay"
            fi
            "$cmd" img -o "$m_name" "$img" --transition-type grow --transition-pos="${m_pos}" --invert-y --transition-duration "$m_dur" --transition-bezier 0,0,1,1 --transition-fps 144 >/dev/null 2>&1 || \
              "$cmd" img -o "$m_name" "$img" >/dev/null 2>&1 || true
          ) &
          pids+=("$!")
        done <<<"$plan"
        for pid in "${pids[@]}"; do
          wait "$pid" 2>/dev/null || true
        done
      ) &
      WALLPAPER_PID=$!
    else
      pos="$(compute_transition_pos "$origin")"
      echo "Transition: origin=${origin} --transition-pos ${pos} --invert-y --transition-duration ${TRANSITION_DURATION}"
      (
        "$cmd" img "$img" --transition-type grow --transition-pos "$pos" --invert-y --transition-duration "$TRANSITION_DURATION" --transition-fps 144 >/dev/null 2>&1 || \
          "$cmd" img "$img" >/dev/null 2>&1 || true
      ) &
      WALLPAPER_PID=$!
    fi
  fi
}

wait_wallpaper() {
  if [ -n "${WALLPAPER_PID:-}" ]; then
    wait "$WALLPAPER_PID" 2>/dev/null || true
    WALLPAPER_PID=""
  fi
}

trap wait_wallpaper EXIT

update_state_field() {
  local jq_expr="$1"
  shift
  local tmp
  tmp="$(mktemp "$CACHE_DIR/state.json.XXXXXX")"
  jq "$@" "$jq_expr" "$STATE_FILE" >"$tmp"
  mv "$tmp" "$STATE_FILE"
}

check_smart_guards() {
  local skip_fs
  skip_fs="$(jq -r 'if .skipFullscreen == null then true else .skipFullscreen end' "$STATE_FILE")"
  if [ "$skip_fs" = "true" ] && command -v hyprctl >/dev/null 2>&1; then
    local fs
    fs="$(hyprctl activewindow -j 2>/dev/null | jq -r '.fullscreen // 0' 2>/dev/null || echo 0)"
    if [ -n "$fs" ] && [ "$fs" != "0" ] && [ "$fs" != "null" ]; then
      echo "Skipping rotation: active window is fullscreen ($fs)."
      return 1
    fi
  fi

  if command -v gamemoded >/dev/null 2>&1 && gamemoded -s 2>/dev/null | grep -qi "gamemode is active"; then
    echo "Skipping rotation: gamemoded is active."
    return 1
  fi

  return 0
}

pick_next_wallpaper() {
  local current
  current="$(jq -r '.wallpaper // ""' "$STATE_FILE")"

  if [ ! -s "$QUEUE_FILE" ]; then
    if [ ! -d "$WALLPAPER_DIR" ]; then
      echo "Wallpaper directory not found: $WALLPAPER_DIR" >&2
      return 1
    fi
    find "$WALLPAPER_DIR" -maxdepth 1 -type f \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' -o -iname '*.webp' -o -iname '*.gif' \) | shuf >"$QUEUE_FILE"
  fi

  if [ ! -s "$QUEUE_FILE" ]; then
    echo "No wallpapers found in $WALLPAPER_DIR" >&2
    return 1
  fi

  local next_img
  next_img="$(head -n 1 "$QUEUE_FILE")"
  sed -i '1d' "$QUEUE_FILE"

  # Avoid repeating the current wallpaper if another exists in the queue
  if [ "$next_img" = "$current" ] && [ -s "$QUEUE_FILE" ]; then
    local alt_img
    alt_img="$(head -n 1 "$QUEUE_FILE")"
    sed -i '1d' "$QUEUE_FILE"
    printf '%s\n' "$next_img" >>"$QUEUE_FILE"
    next_img="$alt_img"
  fi

  printf '%s' "$next_img"
}

set_interval() {
  local iv="$1"
  local mins="30"
  case "$iv" in
    30s)    mins="0.5"; iv="30s" ;;
    1m|1)   mins="1";   iv="1m" ;;
    15m|15) mins="15";  iv="15m" ;;
    30m|30) mins="30";  iv="30m" ;;
    1h|60)  mins="60";  iv="1h" ;;
    3h|180) mins="180"; iv="3h" ;;
    *)
      echo "Invalid interval: $iv (expected 30s|1m|15m|30m|1h|3h)" >&2
      exit 1
      ;;
  esac

  mkdir -p "$TIMER_DROPIN_DIR"
  cat >"$TIMER_DROPIN_FILE" <<EOF
[Timer]
AccuracySec=1s
OnActiveSec=${iv}
OnUnitActiveSec=${iv}
EOF
  update_state_field '.interval = $iv | .intervalMin = ($m | tonumber)' --arg iv "$iv" --arg m "$mins"
  systemctl --user daemon-reload
  systemctl --user try-restart "$TIMER_UNIT" >/dev/null 2>&1 || true
}

set_auto_rotate() {
  local val="$1"
  case "$val" in
    on|true|1)
      update_state_field '.autoRotate = true'
      systemctl --user enable --now "$TIMER_UNIT" >/dev/null 2>&1 || true
      ;;
    off|false|0)
      update_state_field '.autoRotate = false'
      systemctl --user disable --now "$TIMER_UNIT" >/dev/null 2>&1 || true
      ;;
    *)
      echo "Invalid auto-rotate value: $val (expected on|off)" >&2
      exit 1
      ;;
  esac
}

ensure_state

if [ $# -eq 0 ]; then
  set -- --init
fi

while [ $# -gt 0 ]; do
  case "$1" in
    --init)
      if [ ! -f "$CACHE_DIR/colors.json" ]; then
        apply_theme
      fi
      wp="$(jq -r '.wallpaper // ""' "$STATE_FILE")"
      if [ -n "$wp" ] && [ -f "$wp" ]; then
        set_wallpaper_image "$wp"
        wait_wallpaper
      fi
      shift
      ;;
    --wallpaper)
      wp="${2:-}"
      if [ -z "$wp" ] || [ ! -f "$wp" ]; then
        echo "Wallpaper file not found: $wp" >&2
        exit 1
      fi
      update_state_field '.wallpaper = $w' --arg w "$wp"
      set_wallpaper_image "$wp"
      apply_theme
      wait_wallpaper
      systemctl --user try-restart "$TIMER_UNIT" >/dev/null 2>&1 || true
      shift 2
      ;;
    --mode)
      m="${2:-}"
      if [ "$m" != "dynamic" ] && [ "$m" != "static" ]; then
        echo "Invalid mode: $m (expected dynamic|static)" >&2
        exit 1
      fi
      update_state_field '.mode = $m' --arg m "$m"
      apply_theme
      shift 2
      ;;
    --scheme)
      s="${2:-}"
      case "$s" in
        scheme-tonal-spot|scheme-fidelity|scheme-vibrant) ;;
        *)
          echo "Invalid scheme: $s" >&2
          exit 1
          ;;
      esac
      update_state_field '.scheme = $s' --arg s "$s"
      apply_theme
      shift 2
      ;;
    --next)
      if check_smart_guards; then
        next_wp="$(pick_next_wallpaper)"
        update_state_field '.wallpaper = $w' --arg w "$next_wp"
        set_wallpaper_image "$next_wp"
        apply_theme
        wait_wallpaper
        systemctl --user try-restart "$TIMER_UNIT" >/dev/null 2>&1 || true
      fi
      shift
      ;;
    --auto-rotate)
      set_auto_rotate "${2:-}"
      shift 2
      ;;
    --interval)
      set_interval "${2:-}"
      shift 2
      ;;
    --transition-origin)
      orig="${2:-}"
      if [ "$orig" != "cursor" ] && [ "$orig" != "random" ]; then
        echo "Invalid transition origin: $orig (expected cursor|random)" >&2
        exit 1
      fi
      update_state_field '.transitionOrigin = $o' --arg o "$orig"
      shift 2
      ;;
    *)
      echo "Unknown option: $1" >&2
      exit 1
      ;;
  esac
done
