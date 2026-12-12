{
  config,
  lib,
  pkgs,
  ...
}:
let
  tailscaleSocket = "/var/run/tailscaled.socket";
  tailscale = lib.escapeShellArgs [
    (lib.getExe' config.services.tailscale.package "tailscale")
    "--socket=${tailscaleSocket}"
  ];
in
{
  system.primaryUser = "daehyun";
  nix-homebrew.user = "daehyun";

  users.users.daehyun = {
    home = "/Users/daehyun";
    shell = pkgs.fish;
  };

  services.tailscale.enable = true;

  launchd.daemons.tailscaled = {
    # Retain the former Homebrew daemon's default state and socket.
    command = lib.mkForce (
      lib.escapeShellArgs [
        (lib.getExe' config.services.tailscale.package "tailscaled")
        "--state=/Library/Tailscale/tailscaled.state"
        "--socket=${tailscaleSocket}"
      ]
    );
    serviceConfig.KeepAlive = true;
  };

  launchd.daemons.tailscale-routes = {
    # Edit only the routing preferences once the headless node is online.
    script = ''
      ${tailscale} wait &&
        exec ${tailscale} set --advertise-routes=192.168.2.0/24 --advertise-exit-node
    '';
    serviceConfig = {
      RunAtLoad = true;
      StandardErrorPath = "/var/log/tailscale-routes.log";
    };
  };

  homebrew.casks = [
    "plex-media-server"
    "orbstack"
  ];
}
