{
  config,
  lib,
  pkgs,
  deploymentTailscaleSocket,
  ...
}:
let
  openHidden = bundleId: [
    "/usr/bin/open"
    "-g"
    "-j"
    "-b"
    bundleId
  ];

  tailscale = lib.escapeShellArgs [
    (lib.getExe' config.services.tailscale.package "tailscale")
    "--socket=${deploymentTailscaleSocket}"
  ];
in
{
  system.primaryUser = "daehyun";
  nix-homebrew.user = "daehyun";

  users.users.daehyun = {
    home = "/Users/daehyun";
    shell = pkgs.fish;
  };

  home-manager.users.daehyun.launchd.agents =
    lib.mapAttrs
      (_: args: {
        enable = true;
        config = {
          LimitLoadToSessionType = "Aqua";
          ProgramArguments = args;
          RunAtLoad = true;
        };
      })
      {
        login-google-drive = openHidden "com.google.drivefs";
        login-muse = openHidden "com.meta.endo";
        login-orbstack = [
          "${config.homebrew.prefix}/bin/orb"
          "start"
        ];
        login-plex-media-server = openHidden "com.plexapp.plexmediaserver";
        login-proton-mail-bridge = [
          "/Applications/Proton Mail Bridge.app/Contents/MacOS/Proton Mail Bridge"
          "--no-window"
        ];
      };

  services.tailscale.enable = true;

  launchd.daemons.tailscaled = {
    # Retain the former Homebrew daemon's default state and socket.
    command = lib.mkForce (
      lib.escapeShellArgs [
        (lib.getExe' config.services.tailscale.package "tailscaled")
        "--state=/Library/Tailscale/tailscaled.state"
        "--socket=${deploymentTailscaleSocket}"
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
