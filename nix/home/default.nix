{
  pkgs,
  config,
  lib,
  deploymentHomeProfile,
  deploymentRevision,
  ...
}:
let
  homePathString = config.home.homeDirectory;
  makeOutOfStore = config.lib.file.mkOutOfStoreSymlink;
  applyNixLinux = pkgs.writeShellApplication {
    name = "apply-nix-linux";
    runtimeInputs = [
      config.nix.package
      config.programs.git.package
      config.programs.home-manager.package
      pkgs.curl
      pkgs.jq
    ];
    text = ''
      export NIX_CONFIG_CHECKOUT=${lib.escapeShellArg "${homePathString}/.config/nix"}
      export NIX_CONFIG_HOME_PROFILE=${lib.escapeShellArg deploymentHomeProfile}
      export NIX_CONFIG_REVISION=${lib.escapeShellArg deploymentRevision}
      ${builtins.readFile ../../scripts/check-commit-ci.sh}
      ${builtins.readFile ../../scripts/apply-nix-linux.sh}
    '';
  };
  applyNix = pkgs.writeShellApplication {
    name = "apply-nix";
    runtimeInputs = [ pkgs.coreutils ];
    text = ''
      ${lib.optionalString pkgs.stdenv.hostPlatform.isLinux ''
        export APPLY_NIX_LINUX=${lib.escapeShellArg (lib.getExe' applyNixLinux "apply-nix-linux")}
      ''}
      ${builtins.readFile ../../scripts/apply-nix.sh}
    '';
  };
in
{
  home = {
    # Keep the original compatibility baseline when updating flake inputs.
    stateVersion = "24.11";
    username = lib.mkDefault "daehyun";
    homeDirectory = lib.mkDefault "/Users/daehyun";
    packages = import ./packages.nix pkgs;
    sessionPath = [
      "$HOME/.local/bin"
      "$HOME/.nix-profile/bin"
      "/etc/profiles/per-user/$USER/bin"
    ];
    sessionVariables = {
      EDITOR = "${pkgs.helix}/bin/hx";
    };
    file = {
      ".local/bin/apply-nix".source = lib.getExe' applyNix "apply-nix";
      ".config/conda".source = ../../dotfiles/conda;
      ".config/tmux".source = ../../dotfiles/tmux;
      ".config/wezterm".source = ../../dotfiles/wezterm;
      ".config/zed".source = makeOutOfStore "${homePathString}/.config/nix/dotfiles/zed";
      ".omp/agent/models.yml".source =
        makeOutOfStore "${homePathString}/.config/nix/dotfiles/omp/models.yml";
      ".ssh/config".source = makeOutOfStore "${homePathString}/.config/nix/dotfiles/ssh/config";
    };
  };

  programs.zsh.enable = true;
  programs.fish = {
    enable = true;
    interactiveShellInit = ''
      fnm env --use-on-cd --shell fish | source
    '';
  };
  programs.fzf = {
    enable = true;
    enableFishIntegration = true;
  };
  programs.zoxide = {
    enable = true;
    enableFishIntegration = true;
  };
  programs.git = {
    enable = true;
    lfs.enable = true;
    settings = {
      user.name = "Daehyun You";
      user.email = lib.mkDefault "daehyun.park.you@proton.me";
      branch.sort = "-committerdate";
      column.ui = "auto";
      diff = {
        algorithm = "histogram";
        colorMoved = "plain";
        mnemonicPrefix = "true";
        renames = "true";
      };
      fetch = {
        prune = "true";
        pruneTags = "true";
        all = "true";
      };
      init.defaultBranch = "main";
      merge.conflictstyle = "zdiff3";
      pull.rebase = "true";
      push.autoSetupRemote = "true";
      rebase = {
        autoSquash = "true";
        autoStash = "true";
        updateRefs = "true";
      };
      rerere = {
        enabled = "true";
        autoupdate = "true";
      };
      tag.sort = "version:refname";
    };
  };
  programs.direnv = {
    enable = true;
    enableFishIntegration = true;
    nix-direnv.enable = true;
    config.global.load_dotenv = true;
  };
  programs.home-manager.enable = true;
}
