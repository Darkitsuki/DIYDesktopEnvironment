{
  lib,
  pkgs,
  config,
  ...
}:

let
  cfg = config.diy.desktop;
  envBin = lib.getExe' pkgs.coreutils "env";
  bashBin = lib.getExe pkgs.bash;

  wallpaperDaemonExec =
    if cfg.useSystemBinaries then
      "${envBin} awww-daemon"
    else
      "${cfg.packages.wallpaperDaemon}/bin/awww-daemon";
in
{
  config = lib.mkIf (cfg.services.enable && cfg.wallpaper.enable) {
    systemd.user.services = lib.mkMerge [
      {
        swww-daemon = {
          Unit = {
            Description = "Wayland Wallpaper Daemon (awww/swww)";
            PartOf = [ "graphical-session.target" ];
            After = [ "graphical-session.target" ];
          };
          Service = {
            Type = "simple";
            # Mesa/iGPU isolation variables (MESA_VK_DEVICE_SELECT, __EGL_VENDOR_LIBRARY_FILENAMES)
            # are inherited from UWSM session env or optional machine-config.env.
            Environment = [
              "__GLX_VENDOR_LIBRARY_NAME=mesa"
            ];
            EnvironmentFile = "-%h/.config/machine-config.env";
            ExecStart = wallpaperDaemonExec;
            ExecStartPost = "${bashBin} -c 'sleep 0.5 && if [ -x \"%h/.config/hypr/scripts/diy-theme-apply.sh\" ]; then \"%h/.config/hypr/scripts/diy-theme-apply.sh\" --init; fi'";
            Restart = "on-failure";
            RestartSec = "1s";
          };
          Install = {
            WantedBy = [ "graphical-session.target" ];
          };
        };
      }

      (lib.mkIf cfg.wallpaper.rotate.enable {
        diy-wallpaper-rotate = {
          Unit = {
            Description = "DIYTheme Periodic Wallpaper Rotation";
            PartOf = [ "graphical-session.target" ];
            After = [
              "graphical-session.target"
              "swww-daemon.service"
            ];
            Requires = [ "swww-daemon.service" ];
            ConditionPathExists = "%h/.config/hypr/scripts/diy-theme-apply.sh";
          };
          Service = {
            Type = "oneshot";
            ExecStart = "%h/.config/hypr/scripts/diy-theme-apply.sh --next";
          };
        };
      })
    ];

    systemd.user.timers = lib.mkIf cfg.wallpaper.rotate.enable {
      diy-wallpaper-rotate = {
        Unit = {
          Description = "DIYTheme Periodic Wallpaper Rotation Timer";
          PartOf = [ "graphical-session.target" ];
          After = [ "graphical-session.target" ];
        };
        Timer = {
          Unit = "diy-wallpaper-rotate.service";
          AccuracySec = "1s";
          OnActiveSec = cfg.wallpaper.rotate.interval;
          OnUnitActiveSec = cfg.wallpaper.rotate.interval;
          Persistent = false;
        };
        Install = {
          WantedBy = [ "graphical-session.target" ];
        };
      };
    };
  };
}
