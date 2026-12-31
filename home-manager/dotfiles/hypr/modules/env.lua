-- Session, cursor, Electron Wayland, and input-method environment variables
-- Loaded before autostart so launched processes inherit these values.

hl.env("XDG_SESSION_TYPE", "wayland")
hl.env("XDG_CURRENT_DESKTOP", "Hyprland")
hl.env("XDG_SESSION_DESKTOP", "Hyprland")

-- Desktop apps default to the iGPU (Mesa EGL / VA-API) for zero-copy Wayland
-- compositing and D3cold dGPU sleep; games use prime-run / offload vars.
-- local gpu_vendor = env_nonempty("DIY_GPU_VENDOR", "auto")
-- if gpu_vendor == "nvidia" then
--   hl.env("LIBVA_DRIVER_NAME", "nvidia")
--   hl.env("__GLX_VENDOR_LIBRARY_NAME", "nvidia")
-- end

hl.env("ELECTRON_OZONE_PLATFORM_HINT", "auto")

-- Cursor theme and size
hl.env("XCURSOR_THEME", "Moga-Black")
hl.env("XCURSOR_SIZE", "24")
hl.env("HYPRCURSOR_THEME", "Moga-Black")
hl.env("HYPRCURSOR_SIZE", "24")

-- Fcitx5 input method
hl.env("XMODIFIERS", "@im=fcitx")
hl.env("QT_IM_MODULE", "fcitx")
hl.env("GTK_IM_MODULE", "fcitx")
