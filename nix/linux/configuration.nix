{
  config,
  lib,
  pkgs,
  nixpkgs-unstable,
  ...
}:
let
  backup = config.services.homeBackup;
  backupScript = pkgs.writeShellScript "run-home-backup" ''
    export HOME=${lib.escapeShellArg config.home.homeDirectory}
    export PATH=${
      lib.makeBinPath [
        pkgs.rclone
        pkgs.restic
      ]
    }:$PATH
    exec ${lib.getExe pkgs.bash} ${../../scripts/backup.sh} --repo ${lib.escapeShellArg backup.repository} -- ${lib.escapeShellArgs backup.paths}
  '';
in
{
  options.services.homeBackup = {
    repository = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = "Existing password-protected Restic repository for hourly backups. Null disables backups.";
    };

    paths = lib.mkOption {
      type = lib.types.listOf (lib.types.addCheck lib.types.str (lib.hasPrefix "/"));
      default = [ ];
      description = "Absolute paths selected for backup. An empty list disables the timer.";
    };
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

    systemd.user = lib.mkIf (backup.repository != null && backup.paths != [ ]) {
      services.home-backup = {
        Unit.Description = "Back up selected home files with Restic";
        Service = {
          Type = "oneshot";
          ExecStart = "${backupScript}";
          EnvironmentFile = "%h/.config/nix/.env";
          UnsetEnvironment = [ "RESTIC_REPOSITORY_FILE" ];
        };
      };

      timers.home-backup = {
        Unit.Description = "Back up selected home files hourly";
        Timer.OnCalendar = "hourly";
        Install.WantedBy = [ "timers.target" ];
      };
    };
  };
}
