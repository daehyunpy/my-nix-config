{
  config,
  lib,
  pkgs,
  nixpkgs-unstable,
  ...
}:
let
  backupScript = pkgs.writeShellScript "run-home-backup" ''
    export HOME=${lib.escapeShellArg config.home.homeDirectory}
    export PATH=${
      lib.makeBinPath [
        pkgs.rclone
        pkgs.restic
      ]
    }:$PATH
    exec ${lib.getExe pkgs.bash} ${../../scripts/backup.sh} --repo ${lib.escapeShellArg config.services.homeBackup.repository}
  '';
in
{
  options.services.homeBackup.repository = lib.mkOption {
    type = lib.types.nullOr lib.types.str;
    default = null;
    description = "Existing passwordless Restic repository for hourly backups. Null disables backups.";
  };

  config = {
    nix.settings.experimental-features = "nix-command flakes";
    nix.package = pkgs.nix;

    nixpkgs.config.allowUnfree = true;
    nixpkgs.overlays = [
      (final: prev: {
        unstable = import nixpkgs-unstable {
          system = prev.system;
          config.allowUnfree = true;
        };
      })
    ];

    systemd.user = lib.mkIf (config.services.homeBackup.repository != null) {
      services.home-backup = {
        Unit.Description = "Back up the home directory with Restic";
        Service = {
          Type = "oneshot";
          ExecStart = "${backupScript}";
          UnsetEnvironment = [ "RESTIC_REPOSITORY_FILE" ];
        };
      };

      timers.home-backup = {
        Unit.Description = "Back up the home directory hourly";
        Timer.OnCalendar = "hourly";
        Install.WantedBy = [ "timers.target" ];
      };
    };
  };
}
