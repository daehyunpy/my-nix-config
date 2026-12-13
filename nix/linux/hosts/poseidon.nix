{ config, ... }:
{
  home.homeDirectory = "/home/daehyun";
  programs.git.settings.user.email = "dyou@goremutual.ca";

  services.homeBackup.repository = "rclone:backups:poseidon";
  services.homeBackup.paths = [ config.home.homeDirectory ];

  nixpkgs.overlays = [
    (_final: prev: {
      # Fedora's SSH supports the extensions in its system crypto policy.
      mosh = prev.mosh.override { openssh = "/usr"; };
    })
  ];
}
