# system-config

Maintain a single source of truth for my macOS, Linux, and WSL environments and network infrastructure: packages, applications, dotfiles, machine-specific settings, and Tailscale tailnet configuration. Make environments reproducible and straightforward to rebuild, share configuration where practical, and keep platform-specific exceptions explicit. Prefer declarative changes over undocumented manual setup; keep secrets outside the repository. Deployment automation remains planned work in [BACKLOG.md](BACKLOG.md).

WSL uses the Linux Home Manager configuration; Windows host settings are not managed here. Keep the checkout at `~/.config/nix`, independently of the repository name. The GitHub repository rename from `my-nix-config` to `system-config` is pending a separately authorized operation.

Prefer Homebrew for macOS applications and platform-specific packages. Use Nix for core CLI tools and services shared across macOS, Linux, and WSL; share package declarations while keeping platform-specific service management explicit.

- `nix/home/`: shared Home Manager configuration and packages.
- `nix/darwin/`, `nix/linux/`: independent platform flakes, shared platform configuration, and machine-specific `hosts/` modules.
- `dotfiles/`: managed configuration payloads; Nix declares their installation.
- `infra/`: independent provider-based infrastructure configurations.
- `infra/tailscale/`: existing Terraform-compatible tailnet configuration, executed with OpenTofu.
- `infra/github/`: GitHub repository rules managed separately from Nix, using Terraform.
- `scripts/check.sh`: shared local and CI Nix validation; subsystem tests live with their owning configuration.

## Setup

Install [Nix](https://nixos.org/download/), then enable flakes:

```sh
mkdir -p ~/.config/nix
printf '%s\n' 'experimental-features = nix-command flakes' >> ~/.config/nix/nix.conf
```

### macOS

```sh
# Bootstrap nix-darwin
nix run nix-darwin -- switch --flake ~/.config/nix/nix/darwin

# Apply changes
darwin-rebuild switch --flake ~/.config/nix/nix/darwin
```

Homebrew formulae, casks, and App Store apps are declared in `nix/darwin/`. Unrestricted passwordless sudo for the admin group is intentional.

Each managed Mac enables macOS Remote Login and runs `brew upgrade` daily at 02:00 local time, with output in `/var/log/homebrew-upgrade.log`. Before first activating the schedule, remove any equivalent cron job to avoid running both jobs.

The Dock pins `/System/Applications/Siri AI.app` for browsing Siri conversations, not the CoreServices Siri assistant.

Thales launches Google Drive, Muse, and Plex Media Server hidden at graphical login. It also starts Proton Mail Bridge without opening its window and runs OrbStack without its GUI using `orb start`. [OrbStack does not auto-update without its GUI](https://docs.orbstack.dev/headless); update it with `brew upgrade --greedy orbstack`. The Jump Desktop viewer does not auto-start; Jump Desktop Connect is unchanged. Muse must still be installed separately.

Before the first activation with this configuration, remove any existing entries for these apps from **System Settings → General → Login Items & Extensions → Open at Login** and turn off Proton Mail Bridge’s [Open on startup](https://proton.me/support/automatically-start-bridge) setting so only the repo starts them.

### Linux

Poseidon (Fedora/WSL) uses the `daehyun@poseidon` configuration from `nix/linux/flake.nix`. Its Nix-managed Mosh uses Fedora's `/usr/bin/ssh` for compatibility with Fedora's system crypto policy:

```sh
# Bootstrap Home Manager
nix run home-manager -- switch --flake ~/.config/nix/nix/linux#daehyun@poseidon

# Apply changes
home-manager switch --flake ~/.config/nix/nix/linux#daehyun@poseidon
```

To use the Nix-managed Fish as your login shell:

```sh
fish_path="$HOME/.nix-profile/bin/fish"
if ! grep -Fxq "$fish_path" /etc/shells; then
  printf '%s\n' "$fish_path" | sudo tee -a /etc/shells
fi
sudo chsh -s "$fish_path" "$USER"
```

Start a new login session after activation; reconnect remote editors to reload the shell.

## Home backups

`scripts/backup.sh` backs up explicit paths with Restic on macOS and Linux. Run it from the checkout with Restic and rclone on `PATH`. The script adds no exclusions; backing up the entire home directory includes hidden files and credential files. Use a password-protected repository for whole-home backups.

Use the non-secret Drive settings from [`.env.example`](.env.example) in the checkout's private `.env` (mode `0600`). Fill in these secrets without an `export` prefix:

```dotenv
RCLONE_CONFIG_BACKUPS_CLIENT_SECRET='<OAuth client secret>'
RCLONE_CONFIG_BACKUPS_TOKEN='<full OAuth JSON>'
RESTIC_PASSWORD='<strong random password>'
```

Use the token issued for the OAuth client ID and secret configured in `.env`.

Generate the Restic password with `openssl rand -hex 32` in a private terminal and keep a recovery copy in your password manager.

```sh
direnv exec . ./scripts/backup.sh --repo rclone:backups:my-host -- "$HOME/Documents"
```

rclone can refresh an access token in memory, but it cannot save refreshed credentials back to `.env`.

The script has no default destination. Pass `--repo` as shown above, or set `RESTIC_REPOSITORY`. macOS may require Full Disk Access for the app launching the command to read protected directories. No macOS schedule is installed.

Linux hosts must set both `services.homeBackup.repository` and a nonempty `services.homeBackup.paths` list to schedule hourly backups. Poseidon's timer reads `~/.config/nix/.env` and backs up the configured home directory to `rclone:backups:poseidon`.

To replace an empty passwordless `poseidon` repository, verify it has no snapshots and rename it to `poseidon-passwordless` before initializing a fresh `poseidon` with `RESTIC_PASSWORD` set. Leave `charon` unchanged for historical restores. With `drive.file`, initialize and use the new repository with the same OAuth client:

```sh
direnv exec "$HOME/.config/nix" \
  restic --repo rclone:backups:poseidon init
```

Confirm the new repository is readable with `restic --no-lock --repo rclone:backups:poseidon snapshots` in the same environment. Once the backup paths and new job are verified, remove the hourly `~/.local/bin/backup` cron entry and wait for any running backup to finish before activating the timer.

The timer is a systemd user unit; enable user lingering if backups must run while logged out.

```sh
systemctl --user list-timers home-backup.timer
journalctl --user -u home-backup.service
```

## Tailscale tailnet management

`infra/tailscale/` declaratively manages the existing tailnet's policy, DNS, device key-expiry settings, and route approvals. CI validates configuration without applying it.

Live tailnet DNS is Cloudflare-only. Tailscale commands, credentials, adoption, and provider-specific verification live in the [module guide](infra/tailscale/CLAUDE.md). Common planning, approval, state, and recovery rules live in the [shared Terraform workflow](infra/CLAUDE.md). The source relocation does not move ignored operator state: complete the documented state handoff before authenticated use of a relocated root.

### Host-side clients

Home Manager installs the Nix Tailscale CLI on all configured hosts. The shared macOS configuration also installs the App Store app on both Macs. Neither package declaration starts a second daemon.

| Host | Active client/service | Host-side role |
| --- | --- | --- |
| Apollo | Existing Mac App Store client | Preserve encrypted node state; no second daemon |
| Thales | nix-darwin system daemon | Advertise `192.168.2.0/24` and offer IPv4/IPv6 exit routing |
| Poseidon | Fedora vendor unit with a Nix drop-in | Preserve existing daemon settings and exit-node role |

### Host cutover

Nix does not enroll devices, approve routes, or enable Tailscale SSH, Serve, or Funnel. Before changing a client, confirm its version, account, device ID, and route preferences; back up private state and the old service definition outside Git, and have console or LAN access independent of Tailscale. If the managed daemon is older than the previous one, confirm it can read the existing state before switching. Stop rather than reenroll if you cannot recover an existing identity. Muse and the Windows host are outside this host configuration.

- **Thales:** Verify the former daemon's state at `/Library/Tailscale/tailscaled.state` and make sure no Homebrew daemon is still running. Keep the App Store client disconnected and VPN On Demand off while the headless daemon owns networking. Build with `darwin-rebuild build --flake nix/darwin#thales` before switching. The daemon reuses that state and `/var/run/tailscaled.socket`. A launchd job waits for the headless node to come online, then sets only the subnet and exit-route advertisements. Keep those routes aligned with OpenTofu approvals. If the job fails, check `/var/log/tailscale-routes.log` before rerunning it with `sudo launchctl kickstart system/org.nixos.tailscale-routes`.
- **Poseidon:** Build `nix build ./nix/linux#tailscale-systemd` on `x86_64-linux`. Compare the generated `etc/systemd/system/tailscaled.service.d/10-nix.conf` with `systemctl cat tailscaled` before installing it. It replaces only the start and cleanup commands; the vendor package, state, socket, and service environment stay in place. Keep the output in a root-owned Nix GC root before linking the drop-in under `/etc/systemd/system/tailscaled.service.d/`. Then reload systemd and restart the existing unit. To roll back, remove only this drop-in, reload systemd, and restart the vendor unit. Under WSL the service runs only while Fedora is running.

After cutover, compare `tailscale status` with the prior device identity. On Thales, use `tailscale --socket=/var/run/tailscaled.socket status` to query the headless daemon rather than the App Store backend. From another device, verify peer connectivity, MagicDNS, the advertised subnet and exit routing, then check again after restart. Roll back if the identity changes or routing fails.

## Automatic Nix deployment on macOS

Each managed Mac checks upstream `main` daily at 04:00 local time. It switches only to an exact commit with passing `Validate configuration` CI and a successful local build. It fast-forwards the clean `~/.config/nix` checkout as its owner so live-linked dotfiles follow the deployed source; it does not touch other worktrees.

The job checks local SSH before and after switching. On Thales it also checks that the headless Tailscale daemon is online with the same node identity. Apollo's App Store Tailscale client is not part of the system health gate. If validation after the switch fails, the job restores the previous system generation and does not retry that commit. Rollback does not rewind the checkout or live-linked dotfiles. Unattended activation skips Homebrew and App Store reconciliation; the separate Homebrew upgrade schedule is unaffected. Logs go to `/var/log/nix-deploy.log`.

Bootstrap each Mac from a clean, validated `main`. Run from the repository root on the Mac itself; its short hostname must match `apollo` or `thales`:

```sh
host=$(hostname -s)
system=$(nix build --no-link --print-out-paths --no-update-lock-file "./nix/darwin#${host}-unattended") &&
  sudo nix-env -p /nix/var/nix/profiles/system --set "$system" &&
  sudo "$system/sw/bin/darwin-rebuild" activate
```

Use the same target for later manual switches if unattended deployments should continue. Manual activation is required for changes to the deployment timer itself: reloading that launchd job would interrupt the running deployment. The job refuses to switch from a generation that might reconcile Homebrew and App Store packages during rollback.

## Automatic Nix apply on Linux

The `nix-auto-apply.timer` systemd user timer runs at 04:00 local time and catches up when the user manager starts. It does not enable user lingering or start WSL. The job requires a clean `main`, validates the upstream commit’s CI, builds the pinned Home Manager profile, then fast-forwards the checkout and switches without `sudo`. View logs with `journalctl --user -u nix-auto-apply.service`.

## Maintenance

- Apply with `apply-nix [hostname]` from `~/.local/bin`. On macOS, first [bootstrap the unattended generation](#automatic-nix-deployment-on-macos); the command then uses the same guarded deployment as the scheduled job. An explicit short hostname replaces `hostname -s` but must match the installed Darwin profile. On Linux and WSL, sync local `main` first; the command switches the configured Home Manager profile from that clean checkout, or selects `user@hostname` when a hostname is given.
- Validate without activation: `bash scripts/check.sh` checks formatting and discovers every declared Home Manager and Darwin configuration; empty configuration sets or failed evaluations fail validation.
- Update inputs: `nix flake update --flake nix/darwin` or `nix flake update --flake nix/linux`, then apply.
- Garbage collection runs weekly and removes unreferenced generations older than 30 days, making them unavailable for rollback.
- Approve trusted direnv configurations with `direnv allow`. `.env` is gitignored; see `.env.example`.
- Before updating an existing live checkout to this layout, review the [dotfile cutover and recovery requirements](docs/superpowers/specs/2026-11-08-repository-structure-design.md#live-link-cutover-and-recovery). Moving `home-files/` to `dotfiles/` requires coordinated, authorized activation to repair existing live-link targets.

## Agent Workflows

Repository-wide coding policy and agent/editor setup instructions live in [CLAUDE.md](CLAUDE.md). Nix conventions and workflows live in [nix/CLAUDE.md](nix/CLAUDE.md); infrastructure workflows live in [infra/CLAUDE.md](infra/CLAUDE.md) and its module guides. Agents perform repository changes and checks; system activation and other protected host changes require explicit user authorization.

The repository's OMP configuration includes shared model-role defaults for coding, planning, and background work; provider credentials stay in the user's OMP profile.
