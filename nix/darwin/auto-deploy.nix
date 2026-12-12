{
  config,
  lib,
  pkgs,
  deploymentHost,
  deploymentTailscaleSocket,
  ...
}:
let
  deployUser = config.system.primaryUser;
  deployDarwin = pkgs.writeShellApplication {
    name = "deploy-darwin";
    runtimeInputs = [
      config.nix.package
      pkgs.coreutils
      pkgs.curl
      pkgs.gawk
      pkgs.git
      pkgs.jq
    ];
    text = ''
      export DEPLOY_HOST=${lib.escapeShellArg deploymentHost}
      export DEPLOY_USER=${lib.escapeShellArg deployUser}
      export DEPLOY_CHECKOUT=${lib.escapeShellArg "${config.users.users.${deployUser}.home}/.config/nix"}
      export GIT_TERMINAL_PROMPT=0
      ${lib.optionalString (deploymentTailscaleSocket != null) ''
        export DEPLOY_TAILSCALE=${lib.escapeShellArg (lib.getExe' config.services.tailscale.package "tailscale")}
        export DEPLOY_TAILSCALE_SOCKET=${lib.escapeShellArg deploymentTailscaleSocket}
      ''}
      ${builtins.readFile ./deploy-darwin.sh}
    '';
  };
in
{
  environment.systemPackages = [ deployDarwin ];

  launchd.daemons.nix-deploy = {
    # A store path here would cause launchd to unload the running deployment on update.
    command = "/run/current-system/sw/bin/deploy-darwin";
    serviceConfig = {
      StartCalendarInterval = [
        {
          Hour = 4;
          Minute = 0;
        }
      ];
      StandardOutPath = "/var/log/nix-deploy.log";
      StandardErrorPath = "/var/log/nix-deploy.log";
    };
  };
}
