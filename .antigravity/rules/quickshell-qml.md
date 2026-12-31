# Quickshell & Qt6 QML Rules (`home-manager/dotfiles/quickshell/`)

Applies when editing `shell.qml`, `Theme.qml`, `qmldir`, `services/*.qml`, or `widgets/**/*.qml`.

## Qt6 / QtQuick Conventions

- **Strict Component Scoping:** Begin widget files with `pragma ComponentBehavior: Bound` and declare `required property` on delegates (`BarWindow`, `BarPopoutHost`, `WorkspacePopout`, `WorkspacesWidget`, `LauncherPopup`, `SnippingOverlay`, `StatusCluster`, `TrayOverflowPopup`, `ControlCenterWindow`).
- **Singleton Theme & Services:** Define all colors, fonts, spacing, radii, and bar heights (`barHeight: 30`, `pillHeight: 28`, `radiusLg: 16`) in `Theme.qml` (`pragma Singleton`, registered via `qmldir`: `singleton Theme 1.0 Theme.qml`). Shared runtime singletons (`EnvConfig`, `ShellConfig`, `NetworkService`, `ThemeHyprService`, `AudioService`, `DisplayService`, `PowerThermalService`, `StateOverrides`, `TrayStatusService`) live under `services/` (registered via `services/qmldir`) and are imported via `import "../services"` in `widgets/`. Never duplicate palette hex values when a `Theme.*` token fits or duplicate per-monitor subprocess polling when a shared singleton exists.
- **Registry-Driven Control Center Pages:** `ControlCenterWindow.qml` loads pages dynamically from a single `tabs` registry (`pageFile`) via one `Loader.setSource(Qt.resolvedUrl("pages/" + tab.pageFile), { closeWindow: ... })` so adding a tab only requires a `tabs` entry and its `pages/<Name>Page.qml`.
- **No `eval` & Qt6 QV4 Safety:** Keep arithmetic evaluation strictly parser-based (`evaluateExpression` in `LauncherPopup.qml`). Never use `String.prototype.trimStart()`/`trimEnd()` (use `.replace(/^\s+/, "")` / `.replace(/\s+$/, "")`), never assign `Text.implicitHeight` (read-only; use `Layout.preferredHeight`), and never restart a `Process` synchronously inside `onExited` (defer via a 0 ms `Timer`). Export `.pragma library` JS symbols with top-level `var`.

## Layer-Shell Namespaces & IPC Targets

| Component | `WlrLayershell.namespace` | Layer / Exclusivity |
| :--- | :--- | :--- |
| `BarWindow.qml` | `quickshell-bar` | Default bar (`implicitHeight: Theme.barHeight`) |
| `BarPopoutHost.qml` | `quickshell-popout` | `WlrLayer.Overlay`, `ExclusionMode.Ignore` |
| `WorkspacePopout.qml` | `quickshell-ws-popout` | `WlrLayer.Overlay`, `ExclusionMode.Ignore` |
| `MprisWidget.qml` | `quickshell-media-island` | `WlrLayer.Top`, `ExclusionMode.Ignore` |
| `LauncherPopup.qml` | `quickshell-launcher` | `WlrLayer.Overlay`, `ExclusionMode.Ignore` (Apps / `>` / `@` / `?` / `f ` / `=` / `:hidden` + `cb ` handoff) |
| `ClipboardPopup.qml` | `quickshell-clipboard` | `WlrLayer.Overlay`, `ExclusionMode.Ignore` (4 tabs: Clipboard, Emoji, Kaomoji, Symbols + `widgets/clipboard/InsertCatalog.js`) |
| `WallpaperPicker.qml` | `quickshell-wallpaper` | `WlrLayer.Overlay`, `ExclusionMode.Ignore` |
| `ControlCenterWindow.qml` | `xdg_toplevel` (`FloatingWindow`, title `"Control Center"`) | Native tiled desktop window (default tiled on Hyprland) |
| `QuickSettingsPopup.qml` | `quickshell-quick-settings` | `WlrLayer.Overlay`, `ExclusionMode.Ignore` |
| `AudioMenuPopup.qml` | `quickshell-audio-menu` | `WlrLayer.Overlay`, `ExclusionMode.Ignore` |
| `PowerMenuPopup.qml` | `quickshell-power-menu` | `WlrLayer.Overlay`, `ExclusionMode.Ignore` |
| `OsdOverlay.qml` | `quickshell-osd` | `WlrLayer.Overlay`, `ExclusionMode.Ignore`, click-through |
| `PerfOverlay.qml` | `quickshell-perf-overlay` | `WlrLayer.Overlay`, `ExclusionMode.Ignore`, click-through |
| `SnippingOverlay.qml` | `quickshell-snipping` | `WlrLayer.Overlay`, `ExclusionMode.Ignore` |
| `RightEdgeRail.qml` | `quickshell-edge-right` | `WlrLayer.Top`, `ExclusionMode.Ignore` |
| `BottomEdgeDock.qml` | `quickshell-edge-bottom` | `WlrLayer.Top`, `ExclusionMode.Ignore` |

- **`IpcHandler` Targets in `shell.qml`:**
  - `target: "launcher"` -> `openApps()`, `openClipboard()` (delegates to `clipboardPopup.openTab("clipboard")`), `toggle()`
  - `target: "clipboard"` -> `open()`, `openEmoji()`, `openKaomoji()`, `openSymbols()`, `toggle()`
  - `target: "wallpaper"` -> `open()`, `close()`, `toggle()`
  - `target: "settings"` -> `open(tab)` (`home`, `network`, `sound`, `display`, `power`, `input`, `storage`, `appearance`, `keybinds`, `hyprland`, `apps`, `services`, `about`), `close()`, `toggle()`
  - `target: "popups"` -> `toggleQuickSettings()`, `toggleAudioMenu()`, `togglePowerMenu()`, `togglePerfOverlay()`, `closeAll()`, `showOsd(kind, value, muted)`, `showVolume()`, `showMic()`, `showBrightness()`
  - `target: "snipping"` -> `open()`, `close()`, `toggle()`
  - `target: "edges"` -> `toggleRight()`, `toggleBottom()`, `closeAll()`
  - Preserve method signatures; `hyprland.lua` binds invoke `quickshell ipc call <target> <method>`.

## Clipboard Paste Focus-Release Timing

- In `ClipboardPopup.qml` (backed by offline `widgets/clipboard/InsertCatalog.js`), clipboard/insert activation (`pasteCliphistEntry`, `pastePlainText` using argv-safe `["wl-copy", "--", text]`) MUST release exclusive Wayland keyboard focus before dispatching paste:
  - **Unpinned:** Set `root.forceHideNow = true` and `close()`, then restart `pasteDispatchTimer` (`85ms`).
  - **Pinned:** Set `root.temporarilyUnfocusedForPaste = true` (switches `WlrLayershell.keyboardFocus` to `WlrKeyboardFocus.None`), restart `pasteDispatchTimer` (`85ms`) and `restoreFocusTimer` (`140ms`).
- `pasteDispatchTimer` inspects `hyprctl activewindow -j` and sends `CTRL SHIFT V` for terminals (`kitty`, `alacritty`, `foot`, `wezterm`, `ghostty`, `konsole`, `gnome-terminal`) or `CTRL V` otherwise (`hl.dsp.send_shortcut` with `wtype` fallback). Never remove these delays or paste will target the popup itself.

## Rollback Targets (`waybar` & `ags`)

- Keep `home-manager/dotfiles/waybar/`, `home-manager/dotfiles/ags/`, and user units `waybar.service` and `ags.service` intact (disabled/stopped during normal Quickshell operation; `waybar-gdrive-sync` is also polled by `TrayStatusService.qml`). Never run `waybar.service` or `ags.service` concurrently with `quickshell.service`.
- Rollback via `systemctl --user`:
  - `systemctl --user stop quickshell.service && systemctl --user start waybar.service` (status bar only)
  - `systemctl --user stop quickshell.service && systemctl --user start waybar.service ags.service` (full legacy pair)

## Validation

- Always lint with **Qt6 `qmllint`** (on Arch Linux it may live at `/usr/lib/qt6/bin/qmllint` while `qmllint` on `PATH` can be Qt5; on other distros/NixOS resolve `qmllint6` or Qt6 `qmllint` via `PATH`):

```bash
QMLLINT="$(command -v qmllint6 || ([ -x /usr/lib/qt6/bin/qmllint ] && echo /usr/lib/qt6/bin/qmllint) || command -v qmllint)"
"$QMLLINT" "$HOME/.config/home-manager/dotfiles/quickshell/shell.qml" "$HOME/.config/home-manager/dotfiles/quickshell/Theme.qml" "$HOME/.config/home-manager/dotfiles/quickshell/services/"*.qml "$HOME/.config/home-manager/dotfiles/quickshell/widgets/"*.qml "$HOME/.config/home-manager/dotfiles/quickshell/widgets/controlcenter/"*.qml "$HOME/.config/home-manager/dotfiles/quickshell/widgets/controlcenter/pages/"*.qml "$HOME/.config/home-manager/dotfiles/quickshell/widgets/popups/"*.qml
journalctl --user -u quickshell.service -n 50 --no-pager
lsof /dev/nvidia* /dev/dri/renderD129 2>/dev/null | grep -i quickshell || true
```
