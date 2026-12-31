# Nix Home Manager, Systemd & GitOps Rules

Applies when editing `home-manager/flake.nix`, `home-manager/home.nix`, `systemd/user/*`, or sync scripts.

## Home Manager `mkOutOfStoreSymlink` Rules

- **Direct Symlinks:** `home.nix` maps `xdg.configFile` and `home.file` targets via `config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/.config/home-manager/dotfiles/<target>"` so live edits take effect without rebuilding Nix store derivations.
- **No `recursive = true` on Directory Symlinks:** Never add `recursive = true` to directory `mkOutOfStoreSymlink` entries (breaks whole-directory symlinking and causes store conflicts).
- **Flake Visibility:** Nix flakes only read Git-tracked files. Stage new files explicitly (`git -C "$HOME/.config" add <path>`) BEFORE running `home-manager switch --flake "$HOME/.config/home-manager#$USER"`.
- **Local Machine Overrides:** `home-manager/flake.nix` sets the host-local `username` (default `"your-username"` in `home.nix`) and `.gitignore` excludes `machine-config.env` and `home-manager/dotfiles/hypr/machine-local.lua`. Keep machine-specific edits unstaged unless intentionally updating defaults, and never run `git add -A` or `git add .`.

## Systemd User Service Topology & GPU Affinity

- `systemd/` is gitignored; host-local unit files live under `$HOME/.config/systemd/user/` outside Git.
- **Active core units:** `quickshell.service`, `swww-daemon.service`, `diy-wallpaper-rotate.{service,timer}`
- **Disabled rollback units:** `ags.service`, `waybar.service` (kept intact; never run concurrently with `quickshell.service`)
- **Host-local backup/storage units (outside Git):** `rclone-config-sync.{service,timer}`, `rclone-gdrive-sd.{service,timer}`, `rclone-gdrive-sd-fast.service`, `rclone-gdrive-sd-watch.service`, `sd-card-automount.service`
- Verify unit syntax locally before reloading:
  ```bash
  systemd-analyze --user verify "$HOME/.config/systemd/user/"*.service "$HOME/.config/systemd/user/"*.timer
  systemctl --user daemon-reload
  ```
- Keep `quickshell.service` (`QT_QPA_PLATFORM=wayland`, `QSG_RHI_BACKEND=opengl`, `QT_QPA_PLATFORMTHEME=gtk3`) bound to `graphical-session.target` with Mesa/iGPU isolation variables sourced dynamically from `$HOME/.config/uwsm/env` and host-local `machine-config.env` (with NixOS-compatible fallback paths) so the dGPU enters `D3cold` (`DGPU_CLEAN`, 0 handles on `/dev/nvidia*` and `/dev/dri/renderD129` in undocked mode).

## 2-Layer Backup Architecture (`rclone`) & Opt-In GitOps

| Layer | Units & Schedule | Script & Behavior |
| :--- | :--- | :--- |
| **1. Config -> Cloud (1-way)** | `rclone-config-sync.service` + `.timer` (`6h`, `OnBootSec=3min`) | `${DIY_SCRIPTS_DIR:-$HOME/.local/bin}/sync-config-gdrive.sh`: `rclone sync ~/.config "Google Drive:.config"` with `--exclude-from ~/.config/rclone/config-backup-exclude.txt`, `--max-delete 100`, `flock` |
| **2. Cloud <-> SD Card (2-way)** | `rclone-gdrive-sd.service` + `.timer` (`1h`), `rclone-gdrive-sd-fast.service`, `rclone-gdrive-sd-watch.service` (inotify), `sd-card-automount.service` | `${DIY_SCRIPTS_DIR:-$HOME/.local/bin}/mirror-gdrive-sd.sh`: `rclone bisync` (`--resilient --recover --conflict-resolve newer --max-delete 50`; `--fast` excludes `/Shared Modpack/**`), auto `--resync` recovery, and `gdrive-emblems.py` GVfs `metadata::emblems` sync badges |

- Never modify or bypass `rclone/config-backup-exclude.txt` or read/embed `rclone/rclone.conf`.
- **Strict Opt-In GitOps:** Per `.antigravity/rules.md`, never run `git commit`, `git push`, or `systemctl --user start rclone-config-sync.service` unless explicitly authorized by the user. When authorized, verify newly tracked paths with `git check-ignore -v`, stage explicit paths only, pass the secret/portability/size gate on `git diff --cached`, and require separate explicit approval for force-pushes or history rewrites.

## Validation

```bash
systemctl --user status quickshell.service swww-daemon.service --no-pager
git -C "$HOME/.config" status -s
```
