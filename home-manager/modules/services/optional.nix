{ lib, config, ... }:

let
  cfg = config.diy.desktop;
in
{
  # Opt-in non-host-specific user services belong here (gated by diy.desktop.optional.enable).
  # Keep host-local backup, cloud sync (rclone-*), and hardware-specific units out of this
  # module; define them in a private local host module modeled after home-manager/hosts/example/.
  config = lib.mkIf (cfg.services.enable && cfg.optional.enable) {
    systemd.user.services = { };
    systemd.user.timers = { };
  };
}
