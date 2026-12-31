{
  lib,
  pkgs,
  config,
  ...
}:

let
  cfg = config.diy.desktop;
  envBin = lib.getExe' pkgs.coreutils "env";

  quickshellExec =
    if cfg.useSystemBinaries then
      "${envBin} quickshell"
    else
      "${cfg.packages.quickshell}/bin/quickshell";

  agsExec =
    if cfg.useSystemBinaries then
      "${envBin} ags run"
    else
      "${cfg.packages.ags}/bin/ags run";

  waybarExec =
    if cfg.useSystemBinaries then
      "${envBin} waybar"
    else
      "${cfg.packages.waybar}/bin/waybar";
in
{
  config = lib.mkIf cfg.services.enable {
    systemd.user.services = lib.mkMerge [
      (lib.mkIf (cfg.runtime == "quickshell") {
        quickshell = {
          Unit = {
            Description = "Quickshell Desktop Shell";
            PartOf = [ "graphical-session.target" ];
            After = [ "graphical-session.target" ];
          };
          Service = {
            Type = "simple";
            Environment = [
              "QT_QPA_PLATFORM=wayland"
              "QSG_RHI_BACKEND=opengl"
              "QT_QPA_PLATFORMTHEME=gtk3"
              "XDG_DATA_DIRS=%h/.nix-profile/share:/run/current-system/sw/share:/nix/var/nix/profiles/default/share:/usr/local/share:/usr/share"
            ];
            EnvironmentFile = "-%h/.config/machine-config.env";
            ExecStart = quickshellExec;
            Restart = "on-failure";
            RestartSec = "1s";
          };
          Install = {
            WantedBy = [ "graphical-session.target" ];
          };
        };
      })

      (lib.mkIf (cfg.runtime == "legacy-ags") {
        ags = {
          Unit = {
            Description = "Aylurs GTK Shell (AGS) Legacy Rollback Panel";
            PartOf = [ "graphical-session.target" ];
            After = [ "graphical-session.target" ];
          };
          Service = {
            Type = "simple";
            Environment = [
              "GSK_RENDERER=ngl"
              "__GLX_VENDOR_LIBRARY_NAME=mesa"
            ];
            EnvironmentFile = "-%h/.config/machine-config.env";
            ExecStart = agsExec;
            Restart = "on-failure";
            RestartSec = "1s";
          };
          Install = {
            WantedBy = [ "graphical-session.target" ];
          };
        };
      })

      (lib.mkIf (cfg.runtime == "legacy-waybar") {
        waybar = {
          Unit = {
            Description = "Waybar Status Bar (Legacy Rollback)";
            PartOf = [ "graphical-session.target" ];
            After = [ "graphical-session.target" ];
          };
          Service = {
            Type = "simple";
            Environment = [
              "__GLX_VENDOR_LIBRARY_NAME=mesa"
            ];
            EnvironmentFile = "-%h/.config/machine-config.env";
            ExecStart = waybarExec;
            Restart = "on-failure";
            RestartSec = "1s";
          };
          Install = {
            WantedBy = [ "graphical-session.target" ];
          };
        };
      })
    ];
  };
}
