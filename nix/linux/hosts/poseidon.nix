{ config, lib, ... }:
{
  home.homeDirectory = "/home/daehyun";
  programs.git.settings.user.email = "dyou@goremutual.ca";

  services.homeBackup.repository = "rclone:backups:poseidon";

  systemd.user.services.home-backup = lib.mkIf (config.services.homeBackup.repository != null) {
    Service.EnvironmentFile = "%h/.config/nix/.env";
  };

  nixpkgs.overlays = [
    (_final: prev: {
      # Fedora's SSH supports the extensions in its system crypto policy.
      mosh = prev.mosh.override { openssh = "/usr"; };
    })
  ];
}
