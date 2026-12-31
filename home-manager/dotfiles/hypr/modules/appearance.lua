-- Look and feel, dynamic Matugen border colors, Bezier curves, animations,
-- layouts, rendering, and compositor misc settings.

local diyThemeOk, diyThemeColors = pcall(dofile, (os.getenv("HOME") or "") .. "/.cache/diy-theme/hyprland-colors.lua")
local activeBorderColor = (diyThemeOk and diyThemeColors and diyThemeColors.active_border)
  or { colors = { "rgba(288cff55)", "rgba(33ccff55)" }, angle = 45 }
local inactiveBorderColor = (diyThemeOk and diyThemeColors and diyThemeColors.inactive_border)
  or "rgba(595959aa)"

hl.config({
  general = {
    gaps_in  = 5,
    gaps_out = { top = 8, right = 10, bottom = 10, left = 10 },

    border_size = 1,

    col = {
      active_border   = activeBorderColor,
      inactive_border = inactiveBorderColor,
    },

    resize_on_border = true,
    allow_tearing    = false,
    layout           = "dwindle",
  },

  render = {
    direct_scanout = 2,
    cm_auto_hdr    = 0,
  },

  decoration = {
    rounding       = 14,
    rounding_power = 2,

    active_opacity   = 1,
    inactive_opacity = 0.90,

    dim_inactive = true,
    dim_strength = 0.08,

    shadow = {
      enabled      = false,
      range        = 4,
      render_power = 3,
      color        = 0xee1a1a1a,
    },

    blur = {
      enabled  = true,
      size     = 5,
      passes   = 1,
      vibrancy = 0.1696,
    },
  },

  animations = {
    enabled = true,
  },
})

-- Clean, non-bouncy Bezier curves and One UI exponential deceleration
-- (oneUiGlide and linear are also referenced at runtime by scripts/ws-glide.sh)
hl.curve("oneUiGlide",   { type = "bezier", points = { { 0.22, 1.0 }, { 0.36, 1.0 } } })
hl.curve("fluentDecel",  { type = "bezier", points = { { 0.05, 0.9 }, { 0.1, 1.0 }  } })
hl.curve("snappy",       { type = "bezier", points = { { 0.2, 0.0 },  { 0.0, 1.0 }  } })
hl.curve("easeOutQuint", { type = "bezier", points = { { 0.23, 1 },   { 0.32, 1 }   } })
hl.curve("linear",       { type = "bezier", points = { { 0, 0 },      { 1, 1 }      } })
hl.curve("almostLinear", { type = "bezier", points = { { 0.5, 0.5 },  { 0.75, 1 }   } })
hl.curve("quick",        { type = "bezier", points = { { 0.15, 0 },   { 0.1, 1 }    } })

hl.animation({ leaf = "global",        enabled = true,  speed = 2.6, bezier = "oneUiGlide" })
hl.animation({ leaf = "border",        enabled = true,  speed = 2.6, bezier = "oneUiGlide" })
hl.animation({ leaf = "borderangle",   enabled = false })
hl.animation({ leaf = "windows",       enabled = true,  speed = 2.8, bezier = "oneUiGlide", style = "popin 82%" })
hl.animation({ leaf = "windowsIn",     enabled = true,  speed = 2.8, bezier = "oneUiGlide", style = "popin 82%" })
hl.animation({ leaf = "windowsOut",    enabled = true,  speed = 2.4, bezier = "oneUiGlide", style = "popin 84%" })
hl.animation({ leaf = "windowsMove",   enabled = true,  speed = 3.0, bezier = "oneUiGlide" })
hl.animation({ leaf = "fade",          enabled = true,  speed = 2.4, bezier = "oneUiGlide" })
hl.animation({ leaf = "fadeIn",        enabled = true,  speed = 2.4, bezier = "oneUiGlide" })
hl.animation({ leaf = "fadeOut",       enabled = true,  speed = 2.4, bezier = "oneUiGlide" })
hl.animation({ leaf = "fadeDim",       enabled = true,  speed = 2.4, bezier = "oneUiGlide" })
hl.animation({ leaf = "layers",        enabled = true,  speed = 2.5, bezier = "oneUiGlide", style = "popin 86%" })
hl.animation({ leaf = "layersIn",      enabled = true,  speed = 2.5, bezier = "oneUiGlide", style = "popin 86%" })
hl.animation({ leaf = "layersOut",     enabled = true,  speed = 2.2, bezier = "oneUiGlide", style = "popin 88%" })
hl.animation({ leaf = "fadeLayersIn",  enabled = true,  speed = 2.4, bezier = "oneUiGlide" })
hl.animation({ leaf = "fadeLayersOut", enabled = true,  speed = 2.2, bezier = "oneUiGlide" })
hl.animation({ leaf = "workspaces",    enabled = true,  speed = 4.0, bezier = "oneUiGlide", style = "slide" })
hl.animation({ leaf = "workspacesIn",  enabled = true,  speed = 4.0, bezier = "oneUiGlide", style = "slide" })
hl.animation({ leaf = "workspacesOut", enabled = true,  speed = 4.0, bezier = "oneUiGlide", style = "slide" })
hl.animation({ leaf = "zoomFactor",    enabled = true,  speed = 2.6, bezier = "oneUiGlide" })

hl.config({
  dwindle = {
    preserve_split = true,
  },
})

hl.config({
  master = {
    new_status = "master",
  },
})

hl.config({
  scrolling = {
    fullscreen_on_one_column = true,
  },
})

hl.config({
  misc = {
    force_default_wallpaper    = 0,
    disable_hyprland_logo      = true,
    vrr                        = 0,
    session_lock_xray          = true,
    session_lock_blur          = true,
    initial_workspace_tracking = 2,
  },
})
