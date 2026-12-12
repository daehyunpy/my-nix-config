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

  # Local LLM: Ollama serves Gemma 4 12B on Thales only. Weights live in
  # ~/.ollama on the internal disk, not in git or the Nix store.
  ollamaModels = [ "gemma4:12b" ];
  ollamaBin = "${config.homebrew.prefix}/bin/ollama";
  ollamaUser = config.system.primaryUser;
  ollamaHome = config.users.users.${ollamaUser}.home;
  ollamaEnvironment = {
    HOME = ollamaHome;
    OLLAMA_HOST = "127.0.0.1:11434";
  };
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

  launchd.daemons.tailscale-ollama = {
    # Expose Ollama to the tailnet only. It stays bound to localhost, and
    # clients such as Enchanted reach it at the Tailscale IP on port 11434.
    script = ''
      ${tailscale} wait &&
        exec ${tailscale} serve --bg --tcp 11434 tcp://127.0.0.1:11434
    '';
    serviceConfig = {
      RunAtLoad = true;
      StandardErrorPath = "/var/log/tailscale-ollama.log";
      StandardOutPath = "/var/log/tailscale-ollama.log";
    };
  };

  # Use system jobs to start at boot without a login, but run as the model owner.
  launchd.daemons.ollama = {
    command = lib.escapeShellArgs [
      ollamaBin
      "serve"
    ];
    environment = ollamaEnvironment // {
      OLLAMA_CONTEXT_LENGTH = "8192";
    };
    serviceConfig = {
      KeepAlive = true;
      StandardErrorPath = "${ollamaHome}/Library/Logs/ollama.log";
      StandardOutPath = "${ollamaHome}/Library/Logs/ollama.log";
      UserName = ollamaUser;
    };
  };

  launchd.daemons.ollama-pull = {
    environment = ollamaEnvironment;
    script = ''
      set -e
      ollama_bin=${lib.escapeShellArg ollamaBin}
      # Launchd loads new jobs before Homebrew runs on the first activation.
      if [[ ! -x "$ollama_bin" ]]; then
        echo "Ollama is not installed yet; skipping model check"
        exit 0
      fi

      attempts_left=30
      until tags=$(/usr/bin/curl -fs --noproxy '*' --max-time 2 "http://$OLLAMA_HOST/api/tags"); do
        if ((--attempts_left == 0)); then
          echo "Timed out waiting for the Ollama model list at $OLLAMA_HOST" >&2
          exit 1
        fi
        /bin/sleep 2
      done

      models=$(${lib.getExe pkgs.jq} -er '[.models[].name] | join("\n")' <<< "$tags")
      for model in ${lib.escapeShellArgs ollamaModels}; do
        if /usr/bin/grep -Fxq -- "$model" <<< "$models"; then
          echo "$model is already present"
        else
          "$ollama_bin" pull "$model"
        fi
      done
    '';
    serviceConfig = {
      RunAtLoad = true;
      StandardErrorPath = "${ollamaHome}/Library/Logs/ollama-pull.log";
      StandardOutPath = "${ollamaHome}/Library/Logs/ollama-pull.log";
      UserName = ollamaUser;
    };
  };

  system.activationScripts.postActivation.text = lib.mkAfter ''
    ollama_bin=${lib.escapeShellArg ollamaBin}
    ollama_job=${lib.escapeShellArg "system/${config.launchd.daemons.ollama.serviceConfig.Label}"}
    ollama_pull_job=${lib.escapeShellArg "system/${config.launchd.daemons.ollama-pull.serviceConfig.Label}"}
    if [[ ! -x "$ollama_bin" ]]; then
      echo "Homebrew did not install an executable at $ollama_bin" >&2
      exit 1
    fi

    ollama_pid=$(/bin/launchctl kickstart -p "$ollama_job")
    ollama_restart=()
    # A newly started job may still be in its shell wrapper. Once it execs
    # Ollama, match its mapped executable against Homebrew's current file.
    if read -r ollama_comm < <(/bin/ps -p "$ollama_pid" -o ucomm=) &&
      [[ "$ollama_comm" == "''${ollama_bin##*/}" ]] &&
      ! /usr/sbin/lsof -nP -a -p "$ollama_pid" -d txt -t -- "$ollama_bin" >/dev/null; then
      /bin/launchctl kickstart -k "$ollama_job"
      ollama_restart=(-k)
    fi
    /bin/launchctl kickstart "''${ollama_restart[@]}" "$ollama_pull_job"
  '';

  homebrew.brews = [ "ollama" ];

  homebrew.casks = [
    "plex-media-server"
    "orbstack"
  ];
}
