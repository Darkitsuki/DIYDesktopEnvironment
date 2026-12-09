#!/usr/bin/env bash
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
THEME_NAME="hyprlock-mocha"
SRC_THEME="$SCRIPT_DIR/themes/$THEME_NAME"
DEST_THEME="/usr/share/sddm/themes/$THEME_NAME"
CONF_DIR="/etc/sddm.conf.d"
CONF_FILE="$CONF_DIR/99-theme.conf"
CONF_EXAMPLE="$SCRIPT_DIR/99-theme.conf.example"

ENABLE_THEME=0

usage() {
  cat <<EOF
Usage: $(basename "$0") [--enable]

Install the $THEME_NAME SDDM theme into $DEST_THEME.

Options:
  --enable    Enable $THEME_NAME in $CONF_FILE (updates Current= if present,
              or installs 99-theme.conf.example if missing).
  -h, --help  Show this help message.
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --enable)
      ENABLE_THEME=1
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "Error: unknown argument: $1" >&2
      usage >&2
      exit 1
      ;;
  esac
done

if [[ ! -d "$SRC_THEME" ]]; then
  echo "Error: source theme directory not found: $SRC_THEME" >&2
  exit 1
fi

sudo install -d -m 0755 -o root -g root "$DEST_THEME"
sudo cp -a "$SRC_THEME/." "$DEST_THEME/"
sudo chown -R root:root "$DEST_THEME"
sudo find "$DEST_THEME" -type d -exec chmod 0755 {} +
sudo find "$DEST_THEME" -type f -exec chmod 0644 {} +

echo "Installed SDDM theme to $DEST_THEME"

if [[ "$ENABLE_THEME" -eq 1 ]]; then
  if [[ -f "$CONF_FILE" ]]; then
    if grep -Eq '^[[:space:]]*Current=' "$CONF_FILE"; then
      sudo sed -i -E "s|^[[:space:]]*Current=.*|Current=$THEME_NAME|" "$CONF_FILE"
    elif grep -Eq '^[[:space:]]*\[Theme\]' "$CONF_FILE"; then
      sudo sed -i -E "/^[[:space:]]*\[Theme\]/a Current=$THEME_NAME" "$CONF_FILE"
    else
      printf '\n[Theme]\nCurrent=%s\n' "$THEME_NAME" | sudo tee -a "$CONF_FILE" >/dev/null
    fi
    echo "Updated Current=$THEME_NAME in $CONF_FILE"
  else
    if [[ ! -f "$CONF_EXAMPLE" ]]; then
      echo "Error: template not found: $CONF_EXAMPLE" >&2
      exit 1
    fi
    sudo install -d -m 0755 -o root -g root "$CONF_DIR"
    sudo install -m 0644 -o root -g root "$CONF_EXAMPLE" "$CONF_FILE"
    echo "Installed $CONF_FILE from $CONF_EXAMPLE"
  fi
fi

echo "Note: sddm.service was not restarted."
echo "Preview safely with:"
echo "  sddm-greeter-qt6 --test-mode --theme /usr/share/sddm/themes/hyprlock-mocha"
