# Hyprland 0.57.2 Lua Rules (`home-manager/dotfiles/hypr/`)

Applies when editing `hyprland.lua`, `modules/*.lua`, `hyprland-gui.lua`, `hyprlock.conf`, `hyprlauncher.conf`, or `hypr/scripts/`.

## Hyprland 0.57.2 Lua API Conventions

- **Use Native Lua Bindings:** Configure options with `hl.config({...})`, variables with `hl.env(k, v)`, curves with `hl.curve(name, {...})`, animations with `hl.animation({...})`, monitors with `hl.monitor({...})`, and binds with `hl.bind(keys, dispatcher, opts)`.
- **Structured Dispatchers (`hl.dsp.*`):** Prefer `hl.dsp.exec_cmd(...)`, `hl.dsp.window.close()`, `hl.dsp.window.float({ action = "toggle" })`, `hl.dsp.window.fullscreen("0")`, `hl.dsp.window.move({...})`, `hl.dsp.focus({...})`, `hl.dsp.layout(...)` over legacy raw string dispatchers.
- **Rule Tables & Handles:** Use `hl.window_rule({ name = "...", match = { ... }, ... })` and `hl.layer_rule({ name = "...", match = { namespace = "^...$" }, ... })`. Store handles when toggling via `:set_enabled(bool)`.
- **Include Order & Module Layout:** `hyprland.lua` loads `modules/{env,monitors,autostart,appearance,input,keybinds,rules}.lua` in order; keep `scroll-sync.lua` and `steam-ws-follow.lua` at top level (for Quickshell `hyprctl eval` `require()` calls), with `pcall(require, "machine-local")` (gitignored) and `pcall(require, "hyprland-gui")` (HyprMod) at the bottom.
- **Single-Instance Services:** Do NOT start `quickshell` or `ags run` via `hl.on("hyprland.start", ...)` — Quickshell runs as the single active desktop shell under `systemd/user/quickshell.service` (`ags.service` is disabled as a preserved rollback target).

## UWSM Session & Launch Prefix

- `hyprlauncher.conf` MUST preserve `desktop_launch_prefix = uwsm app --` so GUI apps launch in dedicated systemd scopes.
- Session exit commands (`hypr/scripts/powermenu.sh` and AGS `services/system.ts`) MUST check `uwsm check is-active` and run `uwsm stop` before falling back to `hyprctl dispatch exit`.
- GPU routing (`uwsm/env`): Selects `/dev/dri/dgpu:/dev/dri/igpu` when a display is wired to dGPU, or `/dev/dri/igpu:/dev/dri/dgpu` with Mesa EGL/Vulkan/GLX isolation when undocked.

## Layer Rule Invariants

- `quickshellBarBlur` (`match = { namespace = "^quickshell-bar$" }`): Keep `quickshellBarBlur:set_enabled(false)`; use `quickshellBarAnim` (`animation = "fade"`) only.
- `quickshellLauncherBlur` (`^quickshell-launcher$`), `quickshellClipboardBlur` (`^quickshell-clipboard$`), `quickshellWallpaperBlur` (`^quickshell-wallpaper$`), `quickshellSnippingBlur` (`^quickshell-snipping$`), `hyprlauncherBlur` (`^hyprlauncher$`): Preserve `blur = true`, `ignore_alpha = 0.25`, `animation = "popin 86%"`. (`ControlCenterWindow` is a native tiled `xdg_toplevel` `FloatingWindow` titled `"Control Center"` with no layer rule or forced `float` rule.)
- `quickSettingsBlur`, `audioMenuBlur`, `powerMenuBlur` (AGS) and `quickshellQuickSettingsBlur`, `quickshellAudioMenuBlur`, `quickshellPowerMenuBlur`: `blur = true`, `ignore_alpha = 0.2`, `animation = "slide top"`; `osdBlur` and `quickshellOsdBlur` use `animation = "slide bottom"`.
- `perfOverlayRule` (`^perf-overlay$`), `quickshellPerfOverlayRule` (`^quickshell-perf-overlay$`), and `screenshotFreezeNoAnim` (`^(hyprpicker|selection)$`): Keep `blur = false, no_anim = true`.

## Mandatory Keybinding Invariants

| Keybind | Action |
| :--- | :--- |
| `SUPER + R` | `hl.dsp.exec_cmd("quickshell ipc call launcher openApps")` |
| `SUPER + W` | `hl.dsp.exec_cmd("quickshell ipc call wallpaper toggle")` |
| `SUPER + I` | `hl.dsp.exec_cmd("quickshell ipc call settings toggle")` |
| `SUPER + V` | `hl.dsp.window.float({ action = "toggle" })` |
| `SUPER + SHIFT + V` | `hl.dsp.exec_cmd("quickshell ipc call launcher openClipboard")` |
| `SUPER + period` | `hl.dsp.exec_cmd("quickshell ipc call clipboard openEmoji")` |
| `SUPER + SHIFT + S` | `hl.dsp.exec_cmd("quickshell ipc call snipping toggle")` |
| `SUPER + grave` | `hl.dsp.workspace.toggle_special("magic")` |
| `SUPER + SHIFT + grave` | `hl.dsp.window.move({ workspace = "special:magic", silent = true })` |
| `SUPER + Tab` | `hl.dsp.focus({ workspace = "previous" })` |
| `SUPER + N` | `hl.dsp.focus({ workspace = "empty" })` |
| `ALT + R` | `hl.dsp.exec_cmd("quickshell ipc call popups togglePerfOverlay")` |

## Validation

```bash
for f in "$HOME/.config/home-manager/dotfiles/hypr/"*.lua "$HOME/.config/home-manager/dotfiles/hypr/modules/"*.lua; do luac -p "$f" || exit 1; done
hyprctl configerrors
hyprctl layers
```
