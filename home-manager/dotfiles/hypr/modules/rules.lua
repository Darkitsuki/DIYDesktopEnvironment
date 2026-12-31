-- Window rules, layer rules, and Steam game workspace routing.
-- Preserve rule order: later matching window rules override earlier ones.

local suppressMaximizeRule = hl.window_rule({
  name  = "suppress-maximize-events",
  match = { class = ".*" },
  suppress_event = "maximize",
})
suppressMaximizeRule:set_enabled(true)

hl.window_rule({
  name  = "fix-xwayland-drags",
  match = {
    class      = "^$",
    title      = "^$",
    xwayland   = true,
    float      = true,
    fullscreen = false,
    pin        = false,
  },
  no_focus = true,
})

-- Layer rules (AGS legacy rollback + Quickshell active overlays)
local quickSettingsBlur = hl.layer_rule({
  name = "quick-settings-blur",
  match = { namespace = "^quick-settings$" },
  blur = true,
  ignore_alpha = 0.2,
  animation = "slide top",
})
quickSettingsBlur:set_enabled(true)

local audioMenuBlur = hl.layer_rule({
  name = "audio-menu-blur",
  match = { namespace = "^audio-menu$" },
  blur = true,
  ignore_alpha = 0.2,
  animation = "slide top",
})
audioMenuBlur:set_enabled(true)

local powerMenuBlur = hl.layer_rule({
  name = "power-menu-blur",
  match = { namespace = "^power-menu$" },
  blur = true,
  ignore_alpha = 0.2,
  animation = "slide top",
})
powerMenuBlur:set_enabled(true)

local osdBlur = hl.layer_rule({
  name = "osd-blur",
  match = { namespace = "^osd$" },
  blur = true,
  ignore_alpha = 0.2,
  animation = "slide bottom",
})
osdBlur:set_enabled(true)

local perfOverlayRule = hl.layer_rule({
  name = "perf-overlay-no-anim",
  match = { namespace = "^perf-overlay$" },
  blur = false,
  no_anim = true,
})
perfOverlayRule:set_enabled(true)

local hyprlauncherBlur = hl.layer_rule({
  name = "hyprlauncher-blur",
  match = { namespace = "^hyprlauncher$" },
  blur = true,
  ignore_alpha = 0.25,
  animation = "popin 86%",
})
hyprlauncherBlur:set_enabled(true)

local quickshellLauncherBlur = hl.layer_rule({
  name = "quickshell-launcher-blur",
  match = { namespace = "^quickshell-launcher$" },
  blur = true,
  ignore_alpha = 0.25,
  animation = "popin 86%",
})
quickshellLauncherBlur:set_enabled(true)

local quickshellClipboardBlur = hl.layer_rule({
  name = "quickshell-clipboard-blur",
  match = { namespace = "^quickshell-clipboard$" },
  blur = true,
  ignore_alpha = 0.25,
  animation = "popin 86%",
})
quickshellClipboardBlur:set_enabled(true)

local quickshellWallpaperBlur = hl.layer_rule({
  name = "quickshell-wallpaper-blur",
  match = { namespace = "^quickshell-wallpaper$" },
  blur = true,
  ignore_alpha = 0.25,
  animation = "popin 86%",
})
quickshellWallpaperBlur:set_enabled(true)

local quickshellQuickSettingsBlur = hl.layer_rule({
  name = "quickshell-quick-settings-blur",
  match = { namespace = "^quickshell-quick-settings$" },
  blur = true,
  ignore_alpha = 0.2,
  animation = "slide top",
})
quickshellQuickSettingsBlur:set_enabled(true)

local quickshellAudioMenuBlur = hl.layer_rule({
  name = "quickshell-audio-menu-blur",
  match = { namespace = "^quickshell-audio-menu$" },
  blur = true,
  ignore_alpha = 0.2,
  animation = "slide top",
})
quickshellAudioMenuBlur:set_enabled(true)

local quickshellPowerMenuBlur = hl.layer_rule({
  name = "quickshell-power-menu-blur",
  match = { namespace = "^quickshell-power-menu$" },
  blur = true,
  ignore_alpha = 0.2,
  animation = "slide top",
})
quickshellPowerMenuBlur:set_enabled(true)

local quickshellOsdBlur = hl.layer_rule({
  name = "quickshell-osd-blur",
  match = { namespace = "^quickshell-osd$" },
  blur = true,
  ignore_alpha = 0.2,
  animation = "slide bottom",
})
quickshellOsdBlur:set_enabled(true)

local quickshellPerfOverlayRule = hl.layer_rule({
  name = "quickshell-perf-overlay-no-anim",
  match = { namespace = "^quickshell-perf-overlay$" },
  blur = false,
  no_anim = true,
})
quickshellPerfOverlayRule:set_enabled(true)

local wofiNoAnim = hl.layer_rule({
  name = "wofi-no-anim",
  match = { namespace = "^wofi$" },
  no_anim = true,
})
wofiNoAnim:set_enabled(true)

local quickshellBarBlur = hl.layer_rule({
  name = "quickshell-bar-blur",
  match = { namespace = "^quickshell-bar$" },
  blur = true,
  ignore_alpha = 0.2,
})
quickshellBarBlur:set_enabled(false)

local quickshellBarAnim = hl.layer_rule({
  name = "quickshell-bar-anim",
  match = { namespace = "^quickshell-bar$" },
  animation = "fade",
})
quickshellBarAnim:set_enabled(true)

local screenshotFreezeNoAnim = hl.layer_rule({
  name = "screenshot-freeze-no-anim",
  match = { namespace = "^(hyprpicker|selection)$" },
  no_anim = true,
  blur = false,
})
screenshotFreezeNoAnim:set_enabled(true)

local quickshellSnippingBlur = hl.layer_rule({
  name = "quickshell-snipping-blur",
  match = { namespace = "^quickshell-snipping$" },
  no_anim = true,
  blur = false,
})
quickshellSnippingBlur:set_enabled(true)

-- Application window rules
hl.window_rule({
  name  = "move-hyprland-run",
  match = { class = "hyprland-run" },
  move  = "20 monitor_h-120",
  float = true,
})

hl.window_rule({
  name    = "portal-filechooser-float",
  match   = { class = "^(xdg-desktop-portal-gtk)$" },
  float   = true,
  center  = true,
  size    = { 860, 500 },
  opacity = "0.95 0.85",
})

hl.window_rule({
  name   = "steam-float-size",
  match  = { class = "steam" },
  float  = true,
  size   = { 1280, 720 },
  center = true,
})

hl.window_rule({
  name  = "pavucontrol-float-size",
  match = { class = "org.pulseaudio.pavucontrol" },
  float = true,
  size  = { 960, 540 },
  move  = { 960, 50 },
})

hl.window_rule({
  name  = "nmtui-float-size",
  match = { class = "kitty", title = "nmtui" },
  float = true,
  size  = { 960, 540 },
  move  = { 960, 50 },
})

hl.window_rule({
  name      = "steam-games-smooth",
  match     = { class = "^(steam_app_.*|gamescope|\\.gamescope-wrapped|.*\\.exe)$" },
  no_blur   = true,
  no_anim   = true,
  no_shadow = true,
})

-- Route newly opened Steam game windows to Steam's active or recently closed workspace
-- (kept at top-level hypr/ for Quickshell hyprctl eval require() calls)
require("steam-ws-follow").apply({
  tray_grace_sec = 90,
  launch_ttl_sec = 45,
})

hl.window_rule({
  name    = "nautilus-default-float",
  match   = { class = "^(org\\.gnome\\.Nautilus)$" },
  float   = true,
  center  = true,
  size    = { 960, 540 },
  opacity = "0.95 0.85",
})

hl.window_rule({
  name = "nautilus-filechooser-float",
  match = {
    class = "^(org\\.gnome\\.Nautilus|xdg-desktop-portal-gnome)$",
    title = "^(Open|Save|Select|Choose|Upload).*$",
  },
  float   = true,
  center  = true,
  size    = { 860, 500 },
  opacity = "0.95 0.85",
})

hl.window_rule({
  name = "nautilus-dialogs-float",
  match = {
    class = "^(org\\.gnome\\.Nautilus)$",
    title = "^(Properties|File Operations|Compress|Extract|Rename|Open Files|Save File).*$",
  },
  float  = true,
  center = true,
})

hl.window_rule({
  name   = "sushi-quicklook-float",
  match  = { class = "^(org\\.gnome\\.NautilusPreviewer)$" },
  float  = true,
  center = true,
})

hl.window_rule({
  name      = "minecraft-fullscreen-smooth",
  match     = { class = "^(Minecraft.*|com\\.mojang\\.minecraft.*)$" },
  no_blur   = true,
  no_shadow = true,
  no_anim   = true,
})

hl.window_rule({
  name   = "curseforge-launcher-float",
  match  = { class = "^(CurseForge|curseforge)$" },
  float  = true,
  center = true,
  size   = { 1180, 740 },
})

hl.window_rule({
  name   = "minecraft-launcher-float",
  match  = { class = "^(minecraft-launcher)$" },
  float  = true,
  center = true,
})
