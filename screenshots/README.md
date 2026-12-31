# Screenshots Catalog & Capture Guide

This directory holds real `1920x1080` (`scale = 1`, `< 1 MiB`) PNG screenshots captured from a live **DIYDesktopEnvironment** Single-Runtime Quickshell session and embedded in [README.md](../README.md).

---

## Committed Screenshots

| Preview Slot | File | What It Shows |
| :--- | :--- | :--- |
| 1. Desktop Overview | [`desktop-overview.png`](./desktop-overview.png) | Clean Hyprland workspace with the Quickshell top bar, dynamic wallpaper, and a translucent Kitty terminal with a sanitized prompt |
| 2. Quickshell Status Bar | [`quickshell-status-bar.png`](./quickshell-status-bar.png) | Flat Borderless Quickshell top bar (`WorkspacesWidget`, `StatusCluster`, network/battery/clock pills) over the dynamic wallpaper |
| 3. Quick Settings | [`quick-settings.png`](./quick-settings.png) | Quickshell `QuickSettingsPopup` (1+2 Flat Borderless layout with Wi-Fi, Bluetooth, Hotspot, Max Fan, Theme, Power Profile, and volume/brightness sliders) |
| 4. Application Launcher | [`application-launcher.png`](./application-launcher.png) | Centered `LauncherPopup` Spotlight-style palette supporting Apps, `>` Command, `@` Window, `?` Web, `f ` File, and `=` Calc modes |
| 5. File Manager | [`file-manager.png`](./file-manager.png) | Nautilus styled with scoped GTK4 Catppuccin Mocha CSS and `Colloid-Catppuccin-Dark` icons opened on a neutral temporary directory |
| 6. System Monitoring | [`system-monitoring.png`](./system-monitoring.png) | Click-through `PerfOverlay` telemetry HUD (CPU, temperature, RAM, GPU state, battery, fan RPM) alongside the 13-tab `ControlCenterWindow` (`Services` view) |

---

## Refreshing Screenshots

### Technical Specifications

- **Format & Resolution:** PNG (`.png`) at native display scale (`scale = 1`, at least `1280x720`; current captures are `1920x1080`).
- **Size Hygiene:** Keep every PNG strictly `< 1 MiB` (`1,048,576` bytes; well below the CI `repo-hygiene` `< 10 MiB` cap). If a raw capture exceeds `1 MiB`, optimize it in place with `pngquant --quality=80-95 --speed 1 --force --output <file> <file>` (or `oxipng`).
- **Visual Consistency:** Capture with the active Single-Runtime Quickshell shell, Matugen/Catppuccin Mocha theme, and `Colloid-Catppuccin-Dark` icon set.

### Portable Capture Commands (`grim` + Quickshell IPC)

Switch to a clean empty workspace on your primary output (`$OUTPUT`) and capture with `grim`:

```bash
# Clean desktop / status bar
grim -o "$OUTPUT" screenshots/quickshell-status-bar.png

# Open Quickshell overlays via IPC before capturing
quickshell ipc call popups toggleQuickSettings
quickshell ipc call launcher openApps
quickshell ipc call popups togglePerfOverlay
quickshell ipc call settings open services
```

---

## Privacy & Hygiene Checklist

Before committing updated screenshots, visually review every PNG for:

- **No Personal Paths or Hostnames:** Use a sanitized shell prompt (`~ $`) and open Nautilus on a neutral temporary directory (e.g., `/tmp/diy-demo`) instead of `$HOME`.
- **No Secrets or Credentials:** Never capture `.env` files, `rclone/rclone.conf`, SSH keys, Wi-Fi passphrases, or API tokens.
- **Clean Chrome & Notifications:** Dismiss private desktop notifications, close unrelated tabs/apps, and check tray icons and sidebar bookmarks before committing.
