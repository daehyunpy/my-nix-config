{
  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-26.05-darwin";
    nixpkgs-unstable.url = "github:NixOS/nixpkgs/nixpkgs-unstable";
    nix-darwin.url = "github:LnL7/nix-darwin/nix-darwin-26.05";
    nix-darwin.inputs.nixpkgs.follows = "nixpkgs";
    nix-homebrew.url = "github:zhaofengli-wip/nix-homebrew";
    home-manager.url = "github:nix-community/home-manager/release-26.05";
    home-manager.inputs.nixpkgs.follows = "nixpkgs";
  };

  outputs =
    {
      self,
      nixpkgs, # Expected warning
      nixpkgs-unstable,
      nix-darwin,
      nix-homebrew,
      home-manager,
    }:
    {
      darwinConfigurations.apollo = nix-darwin.lib.darwinSystem {
        system = "aarch64-darwin";
        modules = [
          nix-homebrew.darwinModules.nix-homebrew
          home-manager.darwinModules.home-manager
          ./configuration.nix
          ./hosts/apollo.nix
        ];
        specialArgs = {
          inherit self nixpkgs-unstable;
          deploymentHost = "apollo";
          deploymentTailscaleSocket = null;
        };
      };

      darwinConfigurations.thales = nix-darwin.lib.darwinSystem {
        system = "aarch64-darwin";
        modules = [
          nix-homebrew.darwinModules.nix-homebrew
          home-manager.darwinModules.home-manager
          ./configuration.nix
          ./hosts/thales.nix
        ];
        specialArgs = {
          inherit self nixpkgs-unstable;
          deploymentHost = "thales";
          deploymentTailscaleSocket = "/var/run/tailscaled.socket";
        };
      };

      packages.aarch64-darwin = nixpkgs.lib.mapAttrs' (
        host: system:
        nixpkgs.lib.nameValuePair "${host}-unattended"
          (system.extendModules {
            modules = [
              (
                { lib, ... }:
                {
                  environment.etc."nix-deploy-unattended".text = "${host}\n";
                  system.activationScripts.homebrew.text = lib.mkForce "";
                }
              )
            ];
          }).config.system.build.toplevel
      ) self.darwinConfigurations;
    };
}
