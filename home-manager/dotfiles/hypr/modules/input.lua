-- Input devices, cursor warp policy, gestures, and scroll-sync profile.
-- Base input config must execute before scroll-sync.apply().

hl.cursor = {
  no_warps                 = true,
  warp_on_change_workspace = 0,
  persistent_warps         = false,
}

hl.config({
  input = {
    kb_layout  = "us",
    kb_variant = "",
    kb_model   = "",
    kb_options = "",
    kb_rules   = "",

    follow_mouse = 1,

    accel_profile = "flat",
    sensitivity   = 0,
  },
})

hl.gesture({
  fingers   = 3,
  direction = "horizontal",
  action    = "workspace",
})

-- Centralized touchpad & wheel scroll synchronization (kept at top-level hypr/)
require("scroll-sync").apply({
  touchpad_device      = "syna32cc:00-06cb:ce7d-touchpad",
  touchpad_sensitivity = 0.5,
  touchpad_accel       = "flat",
  natural_scroll       = true,
  base_touchpad        = 0.5,
  base_mouse           = 1.0,
})
