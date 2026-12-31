# Host-Local Service & Environment Templates (`hosts/example/`)

This directory provides sanitized, zero-secret templates for per-machine configuration that should **not** be committed to Git.

## Service Layer Separation

| Layer | Location | Committed to Git? | Examples |
| :--- | :--- | :---: | :--- |
| **Core** | `home-manager/modules/services/{core,wallpaper}.nix` | Yes | `quickshell.service` (or rollback `ags`/`waybar`), `swww-daemon.service`, `diy-wallpaper-rotate.{service,timer}` |
| **Optional** | `home-manager/modules/services/optional.nix` | Yes | Opt-in distro-portable user services (`diy.desktop.optional.enable = true`) |
| **Host-Local** | Private local module + `~/.config/machine-config.env` | **No** | `rclone-*` cloud/SD sync, `sd-card-automount.service`, per-host UUIDs, monitors, PCI IDs |

## Using These Templates Safely

1. Copy `machine-config.env.example` to `$HOME/.config/machine-config.env` (gitignored) and fill in host-specific values.
2. Keep credentials such as `$HOME/.config/rclone/rclone.conf` outside `/nix/store` with `chmod 600`.
3. If you want Home Manager to manage host-local services, copy `services.nix` to a private gitignored path (or a local private flake input) and import it alongside `home.nix` without committing personal identifiers.

## Safe Migration from Manual `~/.config/systemd/user/` Units

Home Manager will refuse to overwrite unmanaged regular files under `$HOME/.config/systemd/user/`. Before running `home-manager switch`:

```bash
# 1. Back up existing manual core/wallpaper unit files (and drop-in backups if desired)
mkdir -p "$HOME/.local/share/diy-systemd-backup"
mv "$HOME/.config/systemd/user/quickshell.service" \
   "$HOME/.config/systemd/user/swww-daemon.service" \
   "$HOME/.config/systemd/user/diy-wallpaper-rotate.service" \
   "$HOME/.config/systemd/user/diy-wallpaper-rotate.timer" \
   "$HOME/.local/share/diy-systemd-backup/"

# 2. Apply Home Manager (stage new tracked files in Git first if using the flake directly)
home-manager switch --flake "$HOME/.config/home-manager#$USER"

# 3. Reload systemd user daemon and restart managed units
systemctl --user daemon-reload
systemctl --user restart quickshell.service swww-daemon.service

# 4. Verify active runtime, disabled rollback unit, and DGPU_CLEAN
systemctl --user is-active quickshell.service swww-daemon.service
systemctl --user is-enabled ags.service || true
lsof /dev/nvidia* /dev/dri/renderD129 2>/dev/null | grep -iE "quickshell|swww" || true
```
