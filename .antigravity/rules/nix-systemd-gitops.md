# Nix Home Manager, Systemd & GitOps Rules

Applies when editing `home-manager/flake.nix`, `home-manager/home.nix`, `home-manager/modules/services/*`, `home-manager/hosts/example/*`, `systemd/user/*`, or sync scripts.

## Home Manager `mkOutOfStoreSymlink` Rules

- **Direct Symlinks:** `home.nix` maps `xdg.configFile` and `home.file` targets via `config.lib.file.mkOutOfStoreSymlink "${config.home.homeDirectory}/.config/home-manager/dotfiles/<target>"` so live edits take effect without rebuilding Nix store derivations.
- **No `recursive = true` on Directory Symlinks:** Never add `recursive = true` to directory `mkOutOfStoreSymlink` entries (breaks whole-directory symlinking and causes store conflicts).
- **Flake Visibility:** Nix flakes only read Git-tracked files. Stage new files explicitly (`git -C "$HOME/.config" add <path>`) BEFORE running `home-manager switch --flake "$HOME/.config/home-manager#$USER"`.
- **Local Machine Overrides:** `home-manager/flake.nix` sets the host-local `username` (default `"your-username"` in `home.nix`) and `.gitignore` excludes `machine-config.env` and `home-manager/dotfiles/hypr/machine-local.lua`. Keep machine-specific edits unstaged unless intentionally updating defaults, and never run `git add -A` or `git add .`.

## Declarative User Services & GPU Affinity

- **Declarative Core & Wallpaper Modules (`home-manager/modules/services/`):**
  - `default.nix`, `core.nix`, `wallpaper.nix`, `optional.nix` are imported by `home.nix` under `diy.desktop.*`.
  - `diy.desktop.runtime` (`"quickshell"` | `"legacy-ags"` | `"legacy-waybar"`) declares **exclusively one** active shell service so two desktop shell runtimes are never enabled simultaneously.
  - `diy.desktop.useSystemBinaries` (`true` on Arch Linux via `${pkgs.coreutils}/bin/env` + `PATH`; `false` on NixOS using `diy.desktop.packages.*`, guarded by non-null `assertions`).
  - **Active core & wallpaper units (declarative):** `quickshell.service`, `swww-daemon.service` (`awww-daemon`), `diy-wallpaper-rotate.{service,timer}`.
  - **Disabled rollback units:** `ags.service`, `waybar.service` (never run concurrently with `quickshell.service`).
- **Host-Local Units & Templates (Outside Git):**
  - `home-manager/hosts/example/` (`services.nix`, `machine-config.env.example`, `README.md`) is an unimported zero-secret template.
  - `systemd/` is gitignored; host-local backup/storage units (`rclone-config-sync.{service,timer}`, `rclone-gdrive-sd.{service,timer}`, `rclone-gdrive-sd-fast.service`, `rclone-gdrive-sd-watch.service`, `sd-card-automount.service`) remain outside Git.
- Keep `quickshell.service` (`QT_QPA_PLATFORM=wayland`, `QSG_RHI_BACKEND=opengl`, `QT_QPA_PLATFORMTHEME=gtk3`) and `swww-daemon.service` bound to `graphical-session.target` with Mesa/iGPU isolation sourced dynamically from `$HOME/.config/uwsm/env` and optional `EnvironmentFile=-%h/.config/machine-config.env` so the dGPU enters `D3cold` (`DGPU_CLEAN`, 0 handles on `/dev/nvidia*` and `/dev/dri/renderD129` in undocked mode).

## 2-Layer Backup Architecture (`rclone`) & Opt-In GitOps

| Layer | Units & Schedule | Script & Behavior |
| :--- | :--- | :--- |
| **1. Config -> Cloud (1-way)** | `rclone-config-sync.service` + `.timer` (`6h`, `OnBootSec=3min`) | `${DIY_SCRIPTS_DIR:-$HOME/.local/bin}/sync-config-gdrive.sh`: `rclone sync ~/.config "Google Drive:.config"` with `--exclude-from ~/.config/rclone/config-backup-exclude.txt`, `--max-delete 100`, `flock` |
| **2. Cloud <-> SD Card (2-way)** | `rclone-gdrive-sd.service` + `.timer` (`1h`), `rclone-gdrive-sd-fast.service`, `rclone-gdrive-sd-watch.service` (inotify), `sd-card-automount.service` | `${DIY_SCRIPTS_DIR:-$HOME/.local/bin}/mirror-gdrive-sd.sh`: `rclone bisync` (`--resilient --recover --conflict-resolve newer --max-delete 50`; `--fast` excludes `/Shared Modpack/**`), auto `--resync` recovery, and `gdrive-emblems.py` GVfs `metadata::emblems` sync badges |

- Never modify or bypass `rclone/config-backup-exclude.txt` or read/embed `rclone/rclone.conf`.
- **Strict Opt-In GitOps:** Per `.antigravity/rules.md`, never run `git commit`, `git push`, or `systemctl --user start rclone-config-sync.service` unless explicitly authorized by the user. When authorized, verify newly tracked paths with `git check-ignore -v`, stage explicit paths only, pass the secret/portability/size gate on `git diff --cached`, and require separate explicit approval for force-pushes or history rewrites.

## Validation

```bash
nix build "path:$HOME/.config/home-manager#homeConfigurations.$USER.activationPackage" --no-link
systemd-analyze --user verify "$HOME/.config/systemd/user/"*.service "$HOME/.config/systemd/user/"*.timer
systemctl --user status quickshell.service swww-daemon.service --no-pager
git -C "$HOME/.config" status -s
```
