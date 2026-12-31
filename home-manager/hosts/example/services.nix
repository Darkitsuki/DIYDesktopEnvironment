{ pkgs, ... }:

let
  bashBin = "${pkgs.bash}/bin/bash";
  envBin = "${pkgs.coreutils}/bin/env";
in
{
  # Example host-local Home Manager module (NOT imported by home.nix).
  # Copy to a private local file outside Git (or a gitignored path) and import it
  # from your local flake. Keep secrets such as ~/.config/rclone/rclone.conf outside
  # /nix/store with `chmod 600` permissions.

  systemd.user.services = {
    rclone-config-sync = {
      Unit = {
        Description = "1-Way Config Backup to Cloud Storage (optional)";
        ConditionPathExists = [
          "%h/.local/bin/sync-config-gdrive.sh"
          "%h/.config/rclone/rclone.conf"
        ];
      };
      Service = {
        Type = "oneshot";
        EnvironmentFile = "-%h/.config/machine-config.env";
        ExecStart = "%h/.local/bin/sync-config-gdrive.sh";
      };
    };

    sd-card-automount = {
      Unit = {
        Description = "Auto-mount configured removable storage via udisks2 (optional)";
        ConditionPathExists = "%h/.config/machine-config.env";
        PartOf = [ "graphical-session.target" ];
        After = [
          "graphical-session.target"
          "hyprpolkitagent.service"
        ];
      };
      Service = {
        Type = "oneshot";
        RemainAfterExit = true;
        EnvironmentFile = "-%h/.config/machine-config.env";
        ExecStart = "${bashBin} -c 'if [ -z \"\${DIY_SD_CARD_UUID:-}\" ]; then exit 0; fi; dev=\"/dev/disk/by-uuid/$DIY_SD_CARD_UUID\"; [ -e \"$dev\" ] || exit 0; ${envBin} findmnt -rn \"$dev\" >/dev/null || ${envBin} udisksctl mount --no-user-interaction -b \"$dev\"'";
      };
      Install = {
        WantedBy = [ "graphical-session.target" ];
      };
    };
  };

  systemd.user.timers = {
    rclone-config-sync = {
      Unit = {
        Description = "Periodic 1-Way Config Backup Timer (optional)";
      };
      Timer = {
        OnBootSec = "3min";
        OnUnitActiveSec = "6h";
        Persistent = true;
      };
      Install = {
        WantedBy = [ "timers.target" ];
      };
    };
  };
}
