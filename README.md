# DIYDesktopEnvironment

A modular, Wayland-first Arch Linux desktop environment built around **Hyprland** (Lua configuration API), **UWSM**, and a **Single-Runtime Quickshell (Qt6/QML)** desktop shell, wired declaratively with **Nix Home Manager** (`mkOutOfStoreSymlink`).

[![Last Commit](https://img.shields.io/github/last-commit/Darkitsuki/DIYDesktopEnvironment?style=flat-square)](https://github.com/Darkitsuki/DIYDesktopEnvironment/commits/main)
[![Repository Size](https://img.shields.io/github/repo-size/Darkitsuki/DIYDesktopEnvironment?style=flat-square)](https://github.com/Darkitsuki/DIYDesktopEnvironment)
[![Primary Language](https://img.shields.io/github/languages/top/Darkitsuki/DIYDesktopEnvironment?style=flat-square)](https://github.com/Darkitsuki/DIYDesktopEnvironment)

> **Scope Note:** This repository is a version-controlled `$HOME/.config` (`XDG_CONFIG_HOME`) dotfiles tree paired with a Nix Home Manager flake for Arch Linux (`x86_64`)—not a full NixOS system configuration. Host packages come from Arch Linux (`pacman`/AUR), while Home Manager manages declarative symlinks and the `Colloid-Catppuccin-Dark` icon theme.

---

## Table of Contents

- [Overview & Design Philosophy](#overview--design-philosophy)
- [Architecture & Runtime Ownership](#architecture--runtime-ownership)
- [Repository Layout & Home Manager Symlinks](#repository-layout--home-manager-symlinks)
- [Dependencies & Installation](#dependencies--installation)
- [Quickshell IPC & Core Keybinds](#quickshell-ipc--core-keybinds)
- [Rollback Guide (Waybar & AGS)](#rollback-guide-waybar--ags)
- [Validation, Security Hygiene & AI Agent Governance](#validation-security-hygiene--ai-agent-governance)
- [Screenshots & License](#screenshots--license)

---

## Overview & Design Philosophy

`DIYDesktopEnvironment` consolidates the entire desktop shell (bar, launcher, clipboard, Control Center, popups, OSD, performance HUD, snipping overlay, wallpaper picker, and edge drawers) into a single Qt6/QML Quickshell runtime instead of coordinating separate bar and widget daemons.

- **Flat Borderless Soft Tonal UI:** Unified **Catppuccin Mocha + Electric Blue** visual language with dynamic **Matugen (Material You 3)** palette generation driven by `awww` wallpapers, **One UI glide** (`oneUiGlide`) deceleration, and `Colloid-Catppuccin-Dark` icons across GTK3/GTK4/Qt.
- **iGPU-Only Desktop Shell (`DGPU_CLEAN` / dGPU `D3cold`):** `uwsm/env` dynamically selects iGPU-first DRM ordering (`AQ_DRM_DEVICES`) and Mesa EGL/Vulkan/GLX isolation when undocked (and dGPU-first when docked to a dGPU-wired display). Desktop shell services (`quickshell.service`, `swww-daemon.service`) hold **0 handles** on `/dev/nvidia*` and `/dev/dri/renderD129` in undocked/battery mode so hybrid-GPU laptops enter `D3cold` cleanly.
- **No-Hardcoding & Distro-Neutral UI Core:** QML, Lua, CSS, and scripts stay free of Nix `${pkgs.*}` interpolation, personal usernames, literal host paths, and hardware IDs—resolving per-machine settings from `$HOME`, `machine-config.env`, and `machine-local.lua` so the same UI core remains portable across Arch Linux and future NixOS migrations.

---

## Architecture & Runtime Ownership

```mermaid
flowchart TD
    SDDM["SDDM (hyprlock-mocha)"] --> UWSM["UWSM Session & uwsm/env (GPU Routing + QT_QPA_PLATFORMTHEME=gtk3)"]
    UWSM --> HYPR["Hyprland Compositor (hyprland.lua + hyprlock + hypridle)"]
    HYPR --> QS["Single-Runtime Quickshell (quickshell.service)"]
    HYPR -. "Disabled Rollback Only" .-> LEGACY["Legacy Rollback: waybar.service + ags.service"]
    QS --> BAR["BarWindow (WorkspacesWidget, MprisWidget, StatusCluster)"]
    QS --> OVERLAYS["LauncherPopup, ClipboardPopup, WallpaperPicker, SnippingOverlay"]
    QS --> POPUPS["QuickSettingsPopup (Wi-Fi/BT Layers), AudioMenuPopup, PowerMenuPopup, OsdOverlay, PerfOverlay"]
    QS --> CC["ControlCenterWindow (13-Tab Native FloatingWindow) & Edge Drawers"]
    QS --> SVCS["9 Shared QML Singletons (quickshell/services/)"]
    AWWW["awww / Wallpaper Rotation"] --> MATUGEN["Matugen 4.2.0 (~/.cache/diy-theme/)"]
    MATUGEN --> THEME["Quickshell, Hyprland, Scoped GTK3/GTK4 CSS, Kitty, CAVA"]
```

| Subsystem | Components & Ownership | Status |
| :--- | :--- | :--- |
| **Compositor & Session** | Hyprland (`hyprland.lua` + `modules/*.lua` + `hyprland-gui.lua` + gitignored `machine-local.lua`), UWSM (`uwsm/env`), SDDM (`hyprlock-mocha`), `hyprlock`, `hypridle`, `hyprlauncher` | Active |
| **Single-Runtime Shell (`quickshell`)** | `BarWindow` (`WorkspacesWidget`, `MprisWidget` Media Island, `StatusCluster`, `ClockWidget`, `BarPopoutHost`, `WorkspacePopout`), `LauncherPopup` (Apps, `>` Command, `@` Window Switcher, `?` Web, `f ` File, `=` Calc, `:hidden`), standalone 4-tab `ClipboardPopup` (`InsertCatalog.js`), 13-tab 2-level responsive `ControlCenterWindow`, Flat Borderless Popups (`QuickSettingsPopup` with modular `QuickSettingsWifiLayer` & `QuickSettingsBtLayer`, `AudioMenuPopup`, `PowerMenuPopup`), `OsdOverlay`, `PerfOverlay`, `SnippingOverlay`, `WallpaperPicker`, `RightEdgeRail`, `BottomEdgeDock` | Active |
| **Quickshell Shared Singletons (`services/`)** | 9 runtime singletons registered via `services/qmldir`: `EnvConfig`, `ShellConfig`, `NetworkService`, `ThemeHyprService`, `AudioService`, `DisplayService`, `PowerThermalService`, `StateOverrides`, `TrayStatusService` | Active |
| **Dynamic Theming & Apps** | `matugen` + `awww` (`~/.cache/diy-theme/`), scoped GTK3/GTK4 CSS (`@define-color` + Matugen `@import` global only; all layout/surface rules scoped to containers like `filechooser` / `.nautilus-window` to protect LibreOffice, GIMP, Inkscape, Pavucontrol), `QT_QPA_PLATFORMTHEME=gtk3`, `kitty`, `cava`, `mangohud`, `brave-flags.conf` | Active |
| **Legacy / Rollback Targets** | `ags/` (AGS v3 / Astal GTK4 + TypeScript) and `waybar/` — kept intact for instant rollback; services disabled by default and **never** run concurrently with `quickshell.service` | Disabled / Rollback Only |

---

## Repository Layout & Home Manager Symlinks

`home-manager/home.nix` links all **13** `xdg.configFile` entries and **1** `home.file` entry using `mkOutOfStoreSymlink`, so live edits inside `home-manager/dotfiles/` take effect immediately without rebuilding Nix store derivations.

| Repository Path | Target / Wiring | Role |
| :--- | :--- | :--- |
| `home-manager/flake.nix`, `home.nix` | Flake root (`nixpkgs-unstable`) | Declares `Colloid-Catppuccin-Dark` icons, imports `modules/services`, and wires all 14 `mkOutOfStoreSymlink` targets |
| `home-manager/modules/services/` | Imported by `home.nix` | Declarative systemd user services (`default.nix`, `core.nix`, `wallpaper.nix`, `optional.nix`) with `diy.desktop.runtime` and `diy.desktop.useSystemBinaries` (Arch `PATH` vs. NixOS `packages.*`) |
| `home-manager/hosts/example/` | Unimported template | Zero-secret host-local templates (`services.nix`, `machine-config.env.example`, `README.md`) |
| `home-manager/dotfiles/quickshell/` | `~/.config/quickshell` (`xdg.configFile`) | Active Single-Runtime Qt6/QML desktop shell |
| `home-manager/dotfiles/hypr/` | `~/.config/hypr` (`xdg.configFile`) | Hyprland Lua config, `hyprlock`, `hypridle`, `hyprpaper`, `hyprlauncher` |
| `home-manager/dotfiles/ags/` | `~/.config/ags` (`xdg.configFile`) | **Legacy / rollback target** (AGS v3 / Astal GTK4; disabled by default) |
| `home-manager/dotfiles/waybar/` | `~/.config/waybar` (`xdg.configFile`) | **Legacy / rollback target** (Waybar status bar; disabled by default) |
| `home-manager/dotfiles/kitty/` | `~/.config/kitty` (`xdg.configFile`) | Terminal (`JetBrainsMono Nerd Font`, cursor trail, iGPU frame pacing) |
| `home-manager/dotfiles/gtk-3.0/` | `~/.config/gtk-3.0` (`xdg.configFile`) | Scoped GTK3 dark theme (`Adwaita` + `Colloid-Catppuccin-Dark`) |
| `home-manager/dotfiles/gtk-4.0/` | `~/.config/gtk-4.0` (`xdg.configFile`) | Scoped GTK4 dark theme (`Adwaita` + `Colloid-Catppuccin-Dark`) |
| `home-manager/dotfiles/xsettingsd/` | `~/.config/xsettingsd` (`xdg.configFile`) | XWayland GTK theme & icon sync |
| `home-manager/dotfiles/xdg-desktop-portal/` | `~/.config/xdg-desktop-portal` (`xdg.configFile`) | `hyprland;gtk` portal routing and filechooser backend |
| `home-manager/dotfiles/matugen/` | `~/.config/matugen` (`xdg.configFile`) | Matugen 4.2.0 Material You 3 templates (`~/.cache/diy-theme/`) |
| `home-manager/dotfiles/cava/` | `~/.config/cava` (`xdg.configFile`) | CAVA audio visualizer config, themes, and shaders |
| `home-manager/dotfiles/mangohud/MangoHud.conf` | `~/.config/mangohud/MangoHud.conf` (`xdg.configFile`) | Compact Catppuccin Mocha gaming HUD (`Shift_R+F12`) |
| `home-manager/dotfiles/brave-flags.conf` | `~/.config/brave-flags.conf` (`xdg.configFile`) | Ozone Wayland + VA-API zero-copy decode flags |
| `home-manager/dotfiles/antigravity-cli/statusline.py` | `~/.gemini/antigravity-cli/statusline.py` (`home.file`) | Catppuccin Mocha CLI statusline |
| `sddm/` | System SDDM theme (`install-theme.sh`) | `hyprlock-mocha` SDDM theme, `99-theme.conf.example`, deploy script |
| `uwsm/env` | `~/.config/uwsm/env` | UWSM session env, dynamic iGPU/dGPU routing, `QT_QPA_PLATFORMTHEME=gtk3` |
| `.antigravity/rules.md`, `.antigravity/rules/` | Symlinked at `AGENTS.md` & `.agents/rules` | Core + domain progressive-disclosure AI agent rules |
| `opencode/` | `~/.config/opencode` | OpenCode CLI config (`cli.json`, `opencode.jsonc`, `package.json`; secrets ignored) |
| `.gitleaks.toml` | Repo root | Scoped Gitleaks allowlist for verified `nmcli` false positives |
| `.github/workflows/ci.yml` | GitHub Actions CI | Automated 5-job CI (`lua-syntax`, `shellcheck`, `secret-scan`, `repo-hygiene`, `nix-eval`) |

---

## Dependencies & Installation

### 1. Arch Linux Packages (`pacman` & AUR)

```bash
# Compositor, session & portals
sudo pacman -S --needed hyprland uwsm hyprlock hypridle hyprpolkitagent \
  xdg-desktop-portal-hyprland xdg-desktop-portal-gtk sddm

# Qt6 / QML runtime, audio, networking & clipboard plumbing
sudo pacman -S --needed qt6-5compat qt6-shadertools qt6-declarative qt6-svg \
  qt6-wayland upower libdbusmenu-gtk3 pipewire wireplumber networkmanager \
  playerctl cliphist wl-clipboard fd brightnessctl grim slurp

# Terminal, file manager & utilities
sudo pacman -S --needed kitty cava nautilus btop mangohud

# AUR packages (Quickshell & dynamic theming)
yay -S --needed quickshell-git matugen-bin awww
```

*(Optional legacy rollback packages: `waybar`, `aylurs-gtk-shell`.)*

### 2. Home Manager Flake Setup

Clone into `$HOME/.config`, set your local Linux username in `home-manager/flake.nix` (passed to `home.nix` via `extraSpecialArgs`, default `"your-username"` in `home.nix`), and apply:

```bash
git clone https://github.com/Darkitsuki/DIYDesktopEnvironment.git "$HOME/.config"
# Edit `username` in "$HOME/.config/home-manager/flake.nix" (keep host-local edit unstaged)
home-manager switch --flake "$HOME/.config/home-manager#$USER"
```

*(Because Nix flakes only read Git-tracked files, stage any newly added files with explicit `git -C "$HOME/.config" add <path>` before running `home-manager switch`.)*

### 3. Systemd User Service Topology

> **Declarative Services:** Core and wallpaper user units are managed declaratively via [`home-manager/modules/services/`](home-manager/modules/services/) (`diy.desktop.runtime = "quickshell"`, `diy.desktop.useSystemBinaries = true` on Arch Linux or `false` with `diy.desktop.packages.*` on NixOS). Host-local units stay outside Git; see [`home-manager/hosts/example/README.md`](home-manager/hosts/example/README.md) for sanitized templates and safe migration from manual `~/.config/systemd/user/` files.

- **Active Core & Wallpaper Units (Declarative via `modules/services/`):** `quickshell.service`, `swww-daemon.service` (`awww-daemon`), `diy-wallpaper-rotate.{service,timer}`
- **Disabled Rollback Units (`diy.desktop.runtime` or manual switch):** `ags.service` (`legacy-ags`), `waybar.service` (`legacy-waybar`) — mutually exclusive with `quickshell.service`
- **Host-Local / Optional Integrations (Outside Git; see `hosts/example/`):** `machine-config.env` (per-host monitor/GPU/path overrides), `machine-local.lua` (per-host Hyprland overrides), `rclone-*` backup units, `sd-card-automount.service`, `diy-hotspot`, and `diy-fan-boost` (feature-detected with graceful degradation).

---

## Quickshell IPC & Core Keybinds

### `IpcHandler` Targets (`quickshell ipc call <target> <method>`)

| Target | Methods | Notes |
| :--- | :--- | :--- |
| `launcher` | `openApps()`, `openClipboard()`, `toggle()` | Modes: Apps, `>` Command, `@` Window, `?` Web, `f ` File, `=` Calc, `:hidden`, `cb ` handoff |
| `clipboard` | `open()`, `openEmoji()`, `openKaomoji()`, `openSymbols()`, `toggle()` | 4-tab standalone palette (`Clipboard`, `Emoji`, `Kaomoji`, `Symbols`) |
| `wallpaper` | `open()`, `close()`, `toggle()` | Wallpaper & Matugen theme picker |
| `settings` | `open(tab)`, `close()`, `toggle()` | 13 tabs: `home`, `network`, `sound`, `display`, `power`, `input`, `storage`, `appearance`, `keybinds`, `hyprland`, `apps`, `services`, `about` |
| `popups` | `toggleQuickSettings()`, `toggleAudioMenu()`, `togglePowerMenu()`, `togglePerfOverlay()`, `closeAll()`, `showOsd(kind, value, muted)`, `showVolume()`, `showMic()`, `showBrightness()` | Mutually exclusive popups + click-through OSD / Perf HUD |
| `snipping` | `open()`, `menu()`, `close()`, `toggle()` | Interactive region/screen capture bar |
| `edges` | `toggleRight()`, `toggleBottom()`, `closeAll()` | Monitor-aware edge drawers (`RightEdgeRail`, `BottomEdgeDock`) |

### Core Hyprland Keybinds (`home-manager/dotfiles/hypr/modules/keybinds.lua`)

| Keybind | Action |
| :--- | :--- |
| `SUPER + Q` / `SUPER + E` | Open terminal (`kitty`) / file manager (`nautilus`) |
| `SUPER + R` | App & command palette (`quickshell ipc call launcher openApps`) |
| `SUPER + SHIFT + V` | Clipboard history palette (`quickshell ipc call launcher openClipboard`) |
| `SUPER + .` (`period`) | Emoji, kaomoji & symbols picker (`quickshell ipc call clipboard openEmoji`) |
| `SUPER + I` | Toggle 13-tab Control Center (`quickshell ipc call settings toggle`) |
| `SUPER + W` | Toggle wallpaper & theme picker (`quickshell ipc call wallpaper toggle`) |
| `SUPER + SHIFT + S` | Toggle snipping overlay (`quickshell ipc call snipping toggle`) |
| `ALT + R` | Toggle performance overlay (`quickshell ipc call popups togglePerfOverlay`) |
| `SUPER + L` / `SUPER + M` | Smart screen lock (`hyprlock-smart.sh`) / exit session |
| `SUPER + C` / `V` / `F` / `P` / `J` | Close / toggle float / fullscreen / pseudotile / split (`dwindle`) |
| `SUPER + [1–0]` / `SUPER + SHIFT + [1–0]` | Switch workspace (`ws-glide.sh`) / move active window to workspace |
| `SUPER + grave` / `SUPER + SHIFT + grave` | Toggle / move window silently to `special:magic` scratchpad |
| `SUPER + Tab` / `SUPER + N` | Focus previous workspace / focus first empty workspace |
| `XF86Audio*` / `XF86MonBrightness*` | Volume, mute, brightness + Quickshell OSD (`showVolume` / `showMic` / `showBrightness`) |

---

## Rollback Guide (Waybar & AGS)

Both `home-manager/dotfiles/waybar/` and `home-manager/dotfiles/ags/` remain intact for instant fallback. Always stop `quickshell.service` before starting either legacy unit:

```bash
# Roll back to Waybar only
systemctl --user stop quickshell.service && systemctl --user start waybar.service

# Roll back to AGS only, or the full legacy Waybar + AGS pair
systemctl --user stop quickshell.service && systemctl --user start ags.service
systemctl --user stop quickshell.service && systemctl --user start waybar.service ags.service

# Return to Single-Runtime Quickshell
systemctl --user stop waybar.service ags.service && systemctl --user start quickshell.service

# Verify only one desktop shell runtime is active
systemctl --user list-units --type=service --state=running 'quickshell*' 'waybar*' 'ags*' --no-pager
```

---

## Validation, Security Hygiene & AI Agent Governance

### Automated CI vs. Local Validation

- **GitHub Actions CI ([`.github/workflows/ci.yml`](.github/workflows/ci.yml), `ubuntu-latest`, `actions/checkout@v7` on Node.js 24):** Runs **5 automated jobs** on pushes/PRs to `main` and manual dispatch:
  1. **`lua-syntax`:** Lua 5.4 syntax checks (`luac -p`) across all tracked `*.lua` files.
  2. **`shellcheck`:** `bash -n` plus `shellcheck` across all tracked `*.sh` files.
  3. **`secret-scan`:** Full-history `gitleaks` scan using `.gitleaks.toml`.
  4. **`repo-hygiene`:** Verifies 0 ignored-but-tracked files, 0 tracked files `>= 10 MiB`, valid `AGENTS.md`/`.agents/rules` symlinks, and agent rule line budgets.
  5. **`nix-eval` (`Home Manager Nix Eval`):** Installs Nix via `DeterminateSystems/nix-installer-action@v23` and dynamically evaluates `activationPackage.drvPath` for every exported `homeConfigurations` attribute in `home-manager/flake.nix`.
- **Local-Only Validation:** Qt6 `qmllint`, full `home-manager switch` activation, live `hyprctl configerrors`, and `DGPU_CLEAN` (`lsof`) checks run locally on the host.

### Subsystem Validation Commands

```bash
# 1. Hyprland Lua syntax & live config errors
for f in "$HOME/.config/home-manager/dotfiles/hypr/"*.lua "$HOME/.config/home-manager/dotfiles/hypr/modules/"*.lua; do luac -p "$f" || exit 1; done
hyprctl configerrors

# 2. Qt6 QML lint (Arch Linux may keep Qt6 qmllint at /usr/lib/qt6/bin/qmllint; other distros/NixOS use qmllint6 or Qt6 qmllint on PATH)
QMLLINT="$(command -v qmllint6 || ([ -x /usr/lib/qt6/bin/qmllint ] && echo /usr/lib/qt6/bin/qmllint) || command -v qmllint)"
"$QMLLINT" \
  "$HOME/.config/home-manager/dotfiles/quickshell/shell.qml" \
  "$HOME/.config/home-manager/dotfiles/quickshell/Theme.qml" \
  "$HOME/.config/home-manager/dotfiles/quickshell/services/"*.qml \
  "$HOME/.config/home-manager/dotfiles/quickshell/widgets/"*.qml \
  "$HOME/.config/home-manager/dotfiles/quickshell/widgets/controlcenter/"*.qml \
  "$HOME/.config/home-manager/dotfiles/quickshell/widgets/controlcenter/pages/"*.qml \
  "$HOME/.config/home-manager/dotfiles/quickshell/widgets/popups/"*.qml

# 3. Verify DGPU_CLEAN (0 handles on dGPU in undocked/battery mode)
lsof /dev/nvidia* /dev/dri/renderD129 2>/dev/null | grep -iE "quickshell|swww" || true

# 4. Full-history secret scan
gitleaks detect --source "$HOME/.config" --config "$HOME/.config/.gitleaks.toml" --no-banner --redact
```

### Security Hygiene & Verified Audit Baseline

- **`.gitignore` History Caveat:** Adding a path to `.gitignore` only prevents *untracked* files from being staged in future commits—it does **not** purge files already committed in Git history. Always inspect `git status -s` and `git diff --cached` before committing, avoid `git add -A` / `git add .` / `git add -f`, and never commit `rclone/rclone.conf`, `gh/`, `machine-config.env`, `opencode/service.json`, `antigravity/plugin-secrets.json`, or private keys.
- **Full-History Security Audit (`2026-12-31`, `266 commits` / `1e41fa9`):**
  - **0 real secrets** across full Git history (`gitleaks detect --config .gitleaks.toml` exits `0`, with `.gitleaks.toml` narrowly allowlisting 3 verified benign `nmcli` property-name strings in `NetworkService.qml`).
  - **0 blobs `>= 1 MiB`** across all history (largest blob is `0.22 MiB`; 0 SQLite DBs or browser state blobs).
  - **0 ignored-but-tracked files** (`git ls-files -i -c --exclude-standard` returns empty).
  - **Consistent GitHub `noreply` metadata** across author and committer history.

### AI Agent Governance (Opt-In GitOps)

Agent instructions are maintained in [`.antigravity/rules.md`](.antigravity/rules.md) (symlinked at [`AGENTS.md`](AGENTS.md)) with subsystem-scoped progressive-disclosure rules under [`.antigravity/rules/`](.antigravity/rules/) (`quickshell-qml.md`, `hyprland-lua.md`, `ags-gtk4.md`, `nix-systemd-gitops.md`). All Git commits, pushes, force-pushes, and `rclone-config-sync.service` runs follow a **strict opt-in policy**: agents validate changes, inspect `git status`/`git diff`, and propose scoped Conventional Commits, never committing, pushing, or syncing without explicit user authorization.

---

## Screenshots & License

### Screenshots

Real `1920x1080` captures from a live Single-Runtime Quickshell session (see [`screenshots/README.md`](screenshots/README.md) for the full catalog and capture/privacy guidelines):

| Desktop Overview (Hyprland + Kitty) | Quickshell Status Bar & Dynamic Wallpaper |
| :---: | :---: |
| ![Desktop Overview](screenshots/desktop-overview.png) | ![Quickshell Status Bar](screenshots/quickshell-status-bar.png) |
| **Quick Settings (Flat Borderless 1+2 Popup)** | **Application Launcher (`LauncherPopup`)** |
| ![Quick Settings](screenshots/quick-settings.png) | ![Application Launcher](screenshots/application-launcher.png) |
| **File Manager (Scoped GTK4 Nautilus)** | **System Monitoring (`PerfOverlay` + Control Center)** |
| ![File Manager](screenshots/file-manager.png) | ![System Monitoring](screenshots/system-monitoring.png) |

### License

No `LICENSE` file is currently present in this repository. Until the author explicitly adds a `LICENSE` file, all rights remain reserved under standard copyright defaults, and no open-source license (such as MIT, GPL, or Apache) should be assumed.

### Acknowledgements & Links

Built with [Hyprland](https://hyprland.org/), [Quickshell](https://quickshell.outfoxxed.me/), [UWSM](https://github.com/Vladimir-csp/uwsm), [Nix](https://nixos.org/) & [Home Manager](https://github.com/nix-community/home-manager), [Matugen](https://github.com/InioX/matugen), [Catppuccin](https://catppuccin.com/), [Colloid Icon Theme](https://github.com/vinceliuice/Colloid-icon-theme), [Waybar](https://github.com/Alexays/Waybar), [AGS](https://github.com/Aylur/ags), and [Arch Linux](https://archlinux.org/).

- **Author:** Darkitsuki
- **Repository:** [https://github.com/Darkitsuki/DIYDesktopEnvironment](https://github.com/Darkitsuki/DIYDesktopEnvironment)
