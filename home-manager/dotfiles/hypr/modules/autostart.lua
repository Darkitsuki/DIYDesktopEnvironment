-- Session autostart processes (desktop shell, wallpaper daemon, and polkit
-- agent are managed as systemd user services under graphical-session.target).

hl.on("hyprland.start", function()
  hl.exec_cmd("xsettingsd")
  hl.exec_cmd("hyprctl setcursor Moga-Black 24")

  hl.exec_cmd("fcitx5 -d")

  -- Idempotent clipboard history watchers (text and image)
  hl.exec_cmd('sh -c \'pgrep -fx "wl-paste --type text --watch cliphist store" >/dev/null || exec wl-paste --type text --watch cliphist store\'')
  hl.exec_cmd('sh -c \'pgrep -fx "wl-paste --type image --watch cliphist store" >/dev/null || exec wl-paste --type image --watch cliphist store\'')
end)
