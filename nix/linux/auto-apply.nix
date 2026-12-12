{ config, ... }:
{
  systemd.user.services.nix-auto-apply = {
    Unit.Description = "Apply validated Nix Home Manager configuration";
    Service = {
      Type = "oneshot";
      # Keep this path stable so updating the launcher does not restart the job.
      ExecStart = ''"${config.home.homeDirectory}/.local/bin/apply-nix"'';
      Environment = [ "NIX_CONFIG_AUTO_APPLY=1" ];
    };
  };

  systemd.user.timers.nix-auto-apply = {
    Unit.Description = "Check for validated Nix configuration updates daily";
    Timer = {
      OnCalendar = "*-*-* 04:00:00";
      Persistent = true;
    };
    Install.WantedBy = [ "timers.target" ];
  };
}
