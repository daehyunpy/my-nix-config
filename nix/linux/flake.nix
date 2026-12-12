{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/release-26.05";
    nixpkgs-unstable.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    home-manager.url = "github:nix-community/home-manager/release-26.05";
    home-manager.inputs.nixpkgs.follows = "nixpkgs";
  };

  outputs =
    {
      self,
      nixpkgs,
      nixpkgs-unstable,
      home-manager,
    }:
    let
      homeProfile = "daehyun@poseidon";
    in
    {
      homeConfigurations.${homeProfile} = home-manager.lib.homeManagerConfiguration {
        pkgs = import nixpkgs { system = "x86_64-linux"; };
        modules = [
          ./configuration.nix
          ./auto-apply.nix
          ../home
          ./home.nix
          ./hosts/poseidon.nix
        ];
        extraSpecialArgs = {
          inherit nixpkgs-unstable;
          deploymentHomeProfile = homeProfile;
          deploymentRevision = self.rev or "";
        };
      };

      packages.x86_64-linux.tailscale-systemd =
        let
          inherit (self.homeConfigurations.${homeProfile}) pkgs;
          tailscaled = pkgs.lib.getExe' pkgs.tailscale "tailscaled";
        in
        pkgs.writeTextDir "etc/systemd/system/tailscaled.service.d/10-nix.conf" ''
          [Service]
          ExecStart=
          ExecStart=${tailscaled} --state=/var/lib/tailscale/tailscaled.state --socket=/run/tailscale/tailscaled.sock --port=''${PORT} $FLAGS
          ExecStopPost=
          ExecStopPost=${tailscaled} --cleanup
        '';
    };
}
