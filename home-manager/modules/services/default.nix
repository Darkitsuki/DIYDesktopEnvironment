{ lib, config, ... }:

let
  cfg = config.diy.desktop;
in
{
  imports = [
    ./core.nix
    ./wallpaper.nix
    ./optional.nix
  ];

  options.diy.desktop = {
    services.enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Enable declarative DIYDesktopEnvironment systemd user services.";
    };

    runtime = lib.mkOption {
      type = lib.types.enum [
        "quickshell"
        "legacy-ags"
        "legacy-waybar"
      ];
      default = "quickshell";
      description = "Active desktop shell runtime. Exactly one runtime service is declared at a time.";
    };

    useSystemBinaries = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Resolve shell and daemon binaries from host PATH via Nix coreutils env (Arch Linux mode). Set false on NixOS to use diy.desktop.packages.*.";
    };

    packages = {
      quickshell = lib.mkOption {
        type = lib.types.nullOr lib.types.package;
        default = null;
        description = "Quickshell package used when useSystemBinaries = false and runtime = \"quickshell\".";
      };

      wallpaperDaemon = lib.mkOption {
        type = lib.types.nullOr lib.types.package;
        default = null;
        description = "Wallpaper daemon package providing awww-daemon when useSystemBinaries = false and wallpaper.enable = true.";
      };

      ags = lib.mkOption {
        type = lib.types.nullOr lib.types.package;
        default = null;
        description = "AGS package used when useSystemBinaries = false and runtime = \"legacy-ags\".";
      };

      waybar = lib.mkOption {
        type = lib.types.nullOr lib.types.package;
        default = null;
        description = "Waybar package used when useSystemBinaries = false and runtime = \"legacy-waybar\".";
      };
    };

    wallpaper = {
      enable = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = "Enable the Wayland wallpaper daemon (swww-daemon.service running awww-daemon).";
      };

      rotate = {
        enable = lib.mkOption {
          type = lib.types.bool;
          default = true;
          description = "Enable periodic wallpaper rotation via diy-wallpaper-rotate.{service,timer}.";
        };

        interval = lib.mkOption {
          type = lib.types.str;
          default = "30m";
          description = "Systemd timer interval for periodic wallpaper rotation (OnActiveSec / OnUnitActiveSec).";
        };
      };
    };

    optional.enable = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Enable optional non-host-specific user services.";
    };
  };

  config = lib.mkIf cfg.services.enable {
    assertions = [
      {
        assertion =
          cfg.useSystemBinaries || (cfg.runtime != "quickshell") || (cfg.packages.quickshell != null);
        message = "diy.desktop.packages.quickshell must be set when diy.desktop.runtime == \"quickshell\" and useSystemBinaries == false.";
      }
      {
        assertion =
          cfg.useSystemBinaries || (cfg.runtime != "legacy-ags") || (cfg.packages.ags != null);
        message = "diy.desktop.packages.ags must be set when diy.desktop.runtime == \"legacy-ags\" and useSystemBinaries == false.";
      }
      {
        assertion =
          cfg.useSystemBinaries || (cfg.runtime != "legacy-waybar") || (cfg.packages.waybar != null);
        message = "diy.desktop.packages.waybar must be set when diy.desktop.runtime == \"legacy-waybar\" and useSystemBinaries == false.";
      }
      {
        assertion =
          cfg.useSystemBinaries || (!cfg.wallpaper.enable) || (cfg.packages.wallpaperDaemon != null);
        message = "diy.desktop.packages.wallpaperDaemon must be set when diy.desktop.wallpaper.enable == true and useSystemBinaries == false.";
      }
    ];
  };
}
