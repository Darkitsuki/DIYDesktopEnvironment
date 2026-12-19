# DIYDesktopEnvironment — Core Agent Rules

Arch Linux + UWSM + Hyprland `0.57.2` Wayland desktop repository (`Darkitsuki/DIYDesktopEnvironment`) rooted at `$HOME/.config` (branch `main`).
Load domain rules from `$HOME/.config/.antigravity/rules/` only when editing that subsystem.

## Architecture & Directory Map

| Path | Target / Wiring (`home.nix`) | Role |
| :--- | :--- | :--- |
| `home-manager/flake.nix`, `home.nix` | Flake root (`nixpkgs-unstable`) | Declares `Colloid-Catppuccin-Dark` icons and `xdg.configFile` symlinks |
| `home-manager/dotfiles/hypr/` | `~/.config/hypr` (`mkOutOfStoreSymlink`) | Hyprland Lua config (`hyprland.lua`), `hyprlock.conf`, `hypridle.conf`, `hyprpaper.conf`, `hyprlauncher.conf` |
| `home-manager/dotfiles/quickshell/` | `~/.config/quickshell` (`mkOutOfStoreSymlink`) | Active Qt6/QML bar, app/clipboard launcher, snipping overlay |
| `home-manager/dotfiles/ags/` | `~/.config/ags` (`mkOutOfStoreSymlink`) | AGS v3 / Astal GTK4 + TS quick settings, audio/power menus, OSD, perf overlay |
| `home-manager/dotfiles/waybar/` | `~/.config/waybar` (`mkOutOfStoreSymlink`) | Legacy status bar; MUST stay intact as rollback target |
| `home-manager/dotfiles/kitty/` | `~/.config/kitty` (`mkOutOfStoreSymlink`) | Terminal (`JetBrainsMono Nerd Font`, cursor trail, iGPU frame pacing) |
| `home-manager/dotfiles/gtk-3.0/`, `gtk-4.0/`, `xsettingsd/` | `~/.config/{gtk-3.0,gtk-4.0,xsettingsd}` (`mkOutOfStoreSymlink`) | GTK dark theme (`Adwaita` + `prefer-dark`), `Colloid-Catppuccin-Dark`, `Roboto 11` |
| `home-manager/dotfiles/xdg-desktop-portal/` | `~/.config/xdg-desktop-portal` (`mkOutOfStoreSymlink`) | `hyprland;gtk` portal routing and filechooser backend |
| `home-manager/dotfiles/mangohud/MangoHud.conf` | `~/.config/mangohud/MangoHud.conf` (`mkOutOfStoreSymlink`) | Compact top-left Catppuccin Mocha game telemetry HUD (`Shift_R+F12`) |
| `home-manager/dotfiles/brave-flags.conf` | `~/.config/brave-flags.conf` (`mkOutOfStoreSymlink`) | Ozone Wayland + VA-API zero-copy decode flags |
| `home-manager/dotfiles/matugen/` | `~/.config/matugen` (`mkOutOfStoreSymlink`) | Matugen 4.2.0 templates generating `$HOME/.cache/diy-theme/` |
| `home-manager/dotfiles/antigravity-cli/` | `~/.gemini/antigravity-cli/statusline.py` (`home.file` `mkOutOfStoreSymlink`) | Minimalist Codex-style Catppuccin Mocha statusline for Antigravity CLI |
| `sddm/` | `/usr/share/sddm/themes/hyprlock-mocha`, `/etc/sddm.conf.d/99-theme.conf` (`install-theme.sh`) | Backed-up `hyprlock-mocha` SDDM theme, drop-in config template (`99-theme.conf.example`), and deploy script |
| `systemd/user/` | Live units (gitignored via `systemd/`) | `quickshell.service`, `ags.service`, `swww-daemon.service`, `diy-wallpaper-rotate.{service,timer}`, `rclone-*.service/.timer`, `sd-card-automount.service` |
| `$HOME/.local/bin/` | External scripts (outside repo) | Sync (`sync-config-gdrive.sh`, `mirror-gdrive-sd.sh`, `gdrive-emblems.py`), screenshot/HDR/clipboard helpers |

## Non-Negotiable Hardware & Compositor Invariants

- **Dual-GPU Affinity & NVIDIA `D3cold`:**
  - `MESA_VK_DEVICE_SELECT="8086:46a6!"`, `__EGL_VENDOR_LIBRARY_FILENAMES="/usr/share/glvnd/egl_vendor.d/50_mesa.json"`, and `__GLX_VENDOR_LIBRARY_NAME="mesa"` are dynamically exported via `$HOME/.config/uwsm/env` (lines 23–32) on the undocked branch (`AQ_DRM_DEVICES="/dev/dri/igpu:/dev/dri/dgpu"`), while docked external-dGPU mode routes `AQ_DRM_DEVICES="/dev/dri/dgpu:/dev/dri/igpu"`.
  - In undocked/battery mode, `quickshell.service`, `ags.service`, and `swww-daemon.service` MUST keep **0 handles** on `/dev/nvidia*` and `/dev/dri/renderD129` (verify via `lsof`) so the RTX 3050 Ti enters `D3cold`.
  - Never route desktop shell units onto the dGPU; only explicit offload wrappers (e.g., `curseforge-nvidia`, `prime-run`) unset Mesa isolation.
- **External Monitor `HDMI-A-2`:** Preserve `1920x1080@180`, `bitdepth = 8`, `cm = "srgb"`, `misc.vrr = 0`, `render.direct_scanout = 2` (`home-manager/dotfiles/hypr/hyprland.lua:189`), and `render.cm_auto_hdr = 0` (explicit HDR toggling lives in `$HOME/.local/bin/hypr-hdr-toggle`).

## Visual & UX Identity

- **Design Language:** **Catppuccin Mocha + Electric Blue** palette, `Colloid-Catppuccin-Dark` icons across GTK3/GTK4/xsettingsd with `QT_QPA_PLATFORMTHEME=gtk3` in `quickshell.service`, and **One UI glide** deceleration (`oneUiGlide`).
- **Authoritative Styling Sources:** Do not guess or hardcode spacing, pill/bar heights, corner radii, animation durations, or blur parameters; inspect the authoritative source (`quickshell/Theme.qml`, `hypr/hyprland.lua`, or `ags/style.css`) before modifying UI styling.
- **GTK CSS Scoping Invariant:** In `gtk-3.0/gtk.css` and `gtk-4.0/gtk.css`, only `@define-color` tokens and the Matugen `@import` may be global; every layout/geometry/surface rule (`padding`, `min-height`, `border`, `font-size`, widget selectors) MUST be scoped to a target container (e.g., `filechooser`, `.nautilus-window`) to prevent breaking complex GTK3/GTK4 apps (LibreOffice, GIMP, Inkscape, Pavucontrol).
- **Session Qt Theming:** `uwsm/env` exports `QT_QPA_PLATFORMTHEME="${QT_QPA_PLATFORMTHEME:-gtk3}"` so Qt5/Qt6 apps inherit the active dark palette and `Colloid-Catppuccin-Dark` icons.

## Portability & No-Hardcoding Rules

- **No Personal / Machine Hardcoding:** Never hardcode personal usernames, literal `/home/<user>` paths, hostnames, storage/SD-card UUIDs, or `/run/media/<user>/...` mount paths in tracked code, QML, TSX, Lua, SDDM, or scripts. Always resolve via `$HOME`, `XDG_CONFIG_HOME`, `Quickshell.env("HOME")`, or `machine-config.env` variables (e.g., `DIY_SCRIPTS_DIR`, `DIY_SD_CARD_MOUNT`, `DIY_PRIMARY_MONITOR`, `DIY_EXTERNAL_MONITOR`).
- **No Distro-Specific FHS Paths:** Avoid hardcoding `/usr/bin/...`, `/usr/local/bin/...`, or `/usr/share/...` in new or modified UI code, scripts, and user systemd units. Resolve executables via `PATH` (or env vars) and provide NixOS-compatible fallbacks where system paths are unavoidable (e.g., check `/run/opengl-driver/share/glvnd/...` alongside `/usr/share/glvnd/...`).
- **Graceful Degradation for Optional Helpers:** Any UI widget or script calling optional/hardware-specific helpers (`diy-fan-boost`, `diy-hotspot`, `rclone-*` units, DDC/CI) MUST feature-detect availability and hide or degrade cleanly when absent instead of failing or logging errors.
- **Keep UI Core Pure (No Nix Interpolation in UI Source):** Keep QML, TSX, CSS, and Lua files free of Nix `${pkgs.*}` interpolation so the same files stay usable on both NixOS (via Home Manager / Flakes) and non-NixOS distros (Arch/Fedora).
- **Legacy Exception Rule:** Do not perform unrequested sweeping refactors of existing legacy hardcoded lines outside the current task's scope; enforce this standard strictly on all newly added or modified lines.

## Token-Saving Execution Rules

- **Targeted Reads Only:** Use `codesearch` / `grep -rn` to locate symbols first, then read minimal line ranges (`StartLine`/`EndLine`). Never run full-tree scans or read `node_modules/`, `@girs/`, caches, or binary state.
- **Plan Multi-File Edits:** Form an explicit edit plan before modifying multiple files. Output concise diffs/summaries rather than pasting full files.
- **Progressive Disclosure:** Read only the matching domain rule file before editing:
  - Hyprland Lua / keybinds / layer rules -> `.antigravity/rules/hyprland-lua.md`
  - Quickshell / QML / launcher / snipping -> `.antigravity/rules/quickshell-qml.md`
  - AGS v3 / Astal GTK4 / TypeScript -> `.antigravity/rules/ags-gtk4.md`
  - Home Manager / systemd / rclone GitOps -> `.antigravity/rules/nix-systemd-gitops.md`
- **Rule Drift Prevention:** Whenever a task intentionally changes repository layout, core keybinds, service topology, or any invariant documented in `AGENTS.md` / `.antigravity/rules/*.md`, update the affected rule file(s) in the same scoped Git commit so rules never drift from disk.
- **Secret Boundary:** NEVER read or embed `rclone/rclone.conf`, `gh/`, `machine-config.env`, `antigravity/plugin-secrets.json`, `antigravity/credential-user-scope`, `*.pem`, or `*.key`.

## Mandatory Post-Task Git & Cloud Sync Contract

After any authorized edit inside `$HOME/.config`:
1. **Run Domain Validation:** Execute the subsystem's syntax/lint/service checks first.
2. **Scoped Staging Only:** Run `git -C "$HOME/.config" add <explicit-paths>`. NEVER run `git add -A` or `git add .` (preserves unstaged local overrides such as `btop/btop.conf`, `pavucontrol.ini`, or machine-local `home-manager/flake.nix`).
3. **Secret, Portability & Size Gate:** Confirm `git -C "$HOME/.config" diff --cached` contains zero secrets, tokens, files `>= 10 MiB`, or newly hardcoded personal/machine/FHS paths.
4. **Conventional Commit & Push:**
   ```bash
   git -C "$HOME/.config" commit -m "<type>(<scope>): <summary>"
   GIT_TERMINAL_PROMPT=0 git -C "$HOME/.config" push origin main
   ```
5. **Cloud Config Backup:** Trigger 1-way sync and verify `status=0/SUCCESS`:
   ```bash
   systemctl --user start rclone-config-sync.service
   systemctl --user status rclone-config-sync.service --no-pager
   ```
