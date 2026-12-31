-- Keybindings (apps, Quickshell IPC, window management, workspaces, media, overlays)

local terminal    = "kitty"
local fileManager = "nautilus"
local mainMod     = "SUPER"

-- Core applications, shell popups, and window actions
hl.bind(mainMod .. " + Q",         hl.dsp.exec_cmd(terminal),                                                                       { description = "Open terminal" })
hl.bind(mainMod .. " + C",         hl.dsp.window.close(),                                                                           { description = "Close active window" })
hl.bind(mainMod .. " + M",         hl.dsp.exec_cmd("command -v hyprshutdown >/dev/null 2>&1 && hyprshutdown || hyprctl dispatch exit"), { description = "Exit Hyprland session" })
hl.bind(mainMod .. " + E",         hl.dsp.exec_cmd(fileManager),                                                                    { description = "Open file manager" })
hl.bind(mainMod .. " + V",         hl.dsp.window.float({ action = "toggle" }),                                                      { description = "Window: Toggle floating" })
hl.bind(mainMod .. " + SHIFT + V", hl.dsp.exec_cmd("quickshell ipc call launcher openClipboard"),                                   { description = "Quickshell: Clipboard history palette" })
hl.bind(mainMod .. " + period",    hl.dsp.exec_cmd("quickshell ipc call clipboard openEmoji"),                                      { description = "Quickshell: Emoji & symbols picker" })
hl.bind(mainMod .. " + F",         hl.dsp.window.fullscreen("0"),                                                                   { description = "Window: Toggle fullscreen" })
hl.bind(mainMod .. " + R",         hl.dsp.exec_cmd("quickshell ipc call launcher openApps"),                                        { description = "Quickshell: App & command palette" })
hl.bind(mainMod .. " + W",         hl.dsp.exec_cmd("quickshell ipc call wallpaper toggle"),                                         { description = "Quickshell: Wallpaper & Theme picker" })
hl.bind(mainMod .. " + I",         hl.dsp.exec_cmd("quickshell ipc call settings toggle"),                                          { description = "Quickshell: Toggle Control Center" })
hl.bind(mainMod .. " + P",         hl.dsp.window.pseudo(),                                                                          { description = "Window: Toggle pseudotile" })
hl.bind(mainMod .. " + J",         hl.dsp.layout("togglesplit"),                                                                    { description = "Window: Toggle split layout" }) -- dwindle only

-- Lock screen with hyprlock
hl.bind(mainMod .. " + L", hl.dsp.exec_cmd("~/.config/hypr/scripts/hyprlock-smart.sh"), { description = "Lock screen" })

-- Move focus with mainMod + arrow keys
hl.bind(mainMod .. " + left",  hl.dsp.focus({ direction = "left" }),  { description = "Focus window left" })
hl.bind(mainMod .. " + right", hl.dsp.focus({ direction = "right" }), { description = "Focus window right" })
hl.bind(mainMod .. " + up",    hl.dsp.focus({ direction = "up" }),    { description = "Focus window up" })
hl.bind(mainMod .. " + down",  hl.dsp.focus({ direction = "down" }),  { description = "Focus window down" })

-- Move active window with mainMod + SHIFT + arrow keys
hl.bind(mainMod .. " + SHIFT + left",  hl.dsp.window.move({ direction = "left" }),  { description = "Move window left" })
hl.bind(mainMod .. " + SHIFT + right", hl.dsp.window.move({ direction = "right" }), { description = "Move window right" })
hl.bind(mainMod .. " + SHIFT + up",    hl.dsp.window.move({ direction = "up" }),    { description = "Move window up" })
hl.bind(mainMod .. " + SHIFT + down",  hl.dsp.window.move({ direction = "down" }),  { description = "Move window down" })

-- Move active window with mainMod + SHIFT + HJKL
hl.bind(mainMod .. " + SHIFT + H", hl.dsp.window.move({ direction = "left" }),  { description = "Move window left" })
hl.bind(mainMod .. " + SHIFT + L", hl.dsp.window.move({ direction = "right" }), { description = "Move window right" })
hl.bind(mainMod .. " + SHIFT + K", hl.dsp.window.move({ direction = "up" }),    { description = "Move window up" })
hl.bind(mainMod .. " + SHIFT + J", hl.dsp.window.move({ direction = "down" }),  { description = "Move window down" })

-- Switch workspaces with mainMod + [0-9] / move active window with mainMod + SHIFT + [0-9]
for i = 1, 10 do
  local key = i % 10 -- 10 maps to key 0
  hl.bind(mainMod .. " + " .. key,         hl.dsp.exec_cmd("~/.config/hypr/scripts/ws-glide.sh " .. i), { description = "Workspace: Switch to " .. i })
  hl.bind(mainMod .. " + SHIFT + " .. key, hl.dsp.window.move({ workspace = i }),                       { description = "Workspace: Move window to " .. i })
end

-- Special workspace (scratchpad) & smart workspace navigation
hl.bind(mainMod .. " + grave",         hl.dsp.workspace.toggle_special("magic"),                       { description = "Scratchpad: Toggle special:magic" })
hl.bind(mainMod .. " + SHIFT + grave", hl.dsp.window.move({ workspace = "special:magic", silent = true }), { description = "Scratchpad: Move window to special:magic" })
hl.bind(mainMod .. " + Tab",           hl.dsp.focus({ workspace = "previous" }),                       { description = "Workspace: Focus previous" })
hl.bind(mainMod .. " + N",             hl.dsp.focus({ workspace = "empty" }),                          { description = "Workspace: Focus first empty" })

-- Scroll through existing workspaces with mainMod + scroll
hl.bind(mainMod .. " + mouse_down", hl.dsp.focus({ workspace = "e+1" }), { description = "Workspace: Focus next existing" })
hl.bind(mainMod .. " + mouse_up",   hl.dsp.focus({ workspace = "e-1" }), { description = "Workspace: Focus previous existing" })

-- Move/resize windows with mainMod + LMB/RMB and dragging
hl.bind(mainMod .. " + mouse:272", hl.dsp.window.drag(),   { mouse = true, description = "Window: Drag to move" })
hl.bind(mainMod .. " + mouse:273", hl.dsp.window.resize(), { mouse = true, description = "Window: Drag to resize" })

-- Laptop multimedia keys for volume and LCD brightness
hl.bind("XF86AudioRaiseVolume",  hl.dsp.exec_cmd("wpctl set-volume -l 1 @DEFAULT_AUDIO_SINK@ 5%+ && quickshell ipc call popups showVolume"), { locked = true, repeating = true, description = "Audio: Volume up" })
hl.bind("XF86AudioLowerVolume",  hl.dsp.exec_cmd("wpctl set-volume @DEFAULT_AUDIO_SINK@ 5%- && quickshell ipc call popups showVolume"),      { locked = true, repeating = true, description = "Audio: Volume down" })
hl.bind("XF86AudioMute",         hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SINK@ toggle && quickshell ipc call popups showVolume"),     { locked = true, repeating = true, description = "Audio: Toggle mute" })
hl.bind("XF86AudioMicMute",      hl.dsp.exec_cmd("wpctl set-mute @DEFAULT_AUDIO_SOURCE@ toggle && quickshell ipc call popups showMic"),      { locked = true, repeating = true, description = "Audio: Toggle microphone mute" })
hl.bind("XF86MonBrightnessUp",   hl.dsp.exec_cmd("brightnessctl -e4 -n2 set 5%+ && quickshell ipc call popups showBrightness"),              { locked = true, repeating = true, description = "Display: Brightness up" })
hl.bind("XF86MonBrightnessDown", hl.dsp.exec_cmd("brightnessctl -e4 -n2 set 5%- && quickshell ipc call popups showBrightness"),              { locked = true, repeating = true, description = "Display: Brightness down" })

-- Media playback (playerctl)
hl.bind("XF86AudioNext",  hl.dsp.exec_cmd("playerctl next"),       { locked = true, description = "Media: Next track" })
hl.bind("XF86AudioPause", hl.dsp.exec_cmd("playerctl play-pause"), { locked = true, description = "Media: Play / pause" })
hl.bind("XF86AudioPlay",  hl.dsp.exec_cmd("playerctl play-pause"), { locked = true, description = "Media: Play / pause" })
hl.bind("XF86AudioPrev",  hl.dsp.exec_cmd("playerctl previous"),   { locked = true, description = "Media: Previous track" })

-- Snipping tool & performance overlay (Quickshell)
hl.bind(mainMod .. " + SHIFT + S", hl.dsp.exec_cmd("quickshell ipc call snipping toggle"),         { description = "Snipping Tool: Toggle screenshot bar" })
hl.bind("ALT + R",                 hl.dsp.exec_cmd("quickshell ipc call popups togglePerfOverlay"), { description = "Quickshell: Toggle performance overlay" })
