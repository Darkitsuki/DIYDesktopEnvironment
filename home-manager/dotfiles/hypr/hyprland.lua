-- Hyprland 0.57.2 modular Lua entrypoint
-- Core configuration lives in modules/*.lua; scroll-sync.lua, steam-ws-follow.lua,
-- hyprland-gui.lua, and gitignored machine-local.lua remain at the top level of hypr/.

require("modules.env")
require("modules.monitors")
require("modules.autostart")
require("modules.appearance")
require("modules.input")
require("modules.keybinds")
require("modules.rules")

-- Optional local per-machine Lua overrides (gitignored)
pcall(require, "machine-local")

-- Enable auto hardware cursor fallback + CPU-mapped buffer for cross-GPU outputs (external dGPU outputs)
hl.config({
  cursor = {
    no_hardware_cursors = 2,
    use_cpu_buffer = 1,
  },
})

-- HyprMod managed settings (optional)
pcall(require, "hyprland-gui")
