# Backlog

IDs are stable: do not renumber entries when reordering them.
Remove completed items from this document; use Git history and linked pull requests for completion records. Never reuse their IDs.

## INFRA-2 — Automate Tailscale deployments

**Status:** Backlog
**Outcome:** Reviewed Tailscale settings managed by OpenTofu can be deployed through CI/CD.

**Done when:**
- Pull requests produce plans for review.
- A protected deployment workflow applies reviewed changes.
- Credentials, shared state with locking, and deployment concurrency are defined securely.
- `README.md` documents deployment, verification, and recovery.

## INFRA-3 — Automate Nix server deployments

**Status:** Backlog
**Outcome:** Reviewed Nix configurations can be deployed to always-on servers such as Thales.

**Done when:**
- Each target configuration is validated and built before deployment.
- Secure remote access and a protected workflow support activation of reviewed configurations.
- Server health and connectivity are verified after activation, with a recovery path if deployment fails.
- `README.md` documents supported servers, deployment, and rollback.

## INFRA-5 — Manage Tailscale clients and services through Nix

**Status:** Pending host cutover and live verification
**Outcome:** Thales and Poseidon use Nix-managed Tailscale daemons without replacing existing device identities or weakening Apollo's encrypted-state protection.
**References:** [Host cutover guide](README.md#host-cutover)

**Done when:**
- On Thales, recover or verify the former daemon's private state and cut over to nix-darwin without creating a second daemon or node.
- On Poseidon, verify the active Fedora unit and version match the drop-in's assumptions, build the drop-in on Linux, and preserve existing exit-node preferences during cutover.
- On Apollo, retain the App Store client unless an equivalent state-protection mechanism is verified and migration is separately authorized.
- After separately authorized activation, verify peer connectivity, SSH, DNS, subnet and exit routing, and behavior after restart. Keep OpenTofu settings and deployment CI/CD independent of host activation.

## INFRA-8 — Rename the GitHub repository through Terraform

**Status:** Backlog
**Outcome:** The existing `daehyunpy/my-nix-config` repository is renamed to `system-config` without replacing the repository or weakening its protections.
**Reference:** Remaining rename gate in the [repository structure spec](docs/superpowers/specs/2026-11-08-repository-structure-design.md#authorized-operational-completion).

**Done when:**
- Set `github_repository.config.name` to `system-config` in `infra/github/main.tf`, preserving the resource address, `prevent_destroy`, and the ruleset's repository reference.
- Privately back up the existing authoritative state and review a saved plan containing only the intended in-place rename and dependent reference updates, with no resource creation, destruction, replacement, or unrelated setting changes.
- Apply only the exact reviewed plan after explicit user approval. Verify the repository's immutable identity, history, access, and existing ruleset identity/protections are preserved; require a fresh refreshed plan with exit 0 and no changes.
- Update Git remotes and current documentation, operational links, and import examples to the new name. Keep the checkout at `~/.config/nix` and preserve the authoritative backend and private backups; do not rewrite historical evidence indiscriminately.

## INFRA-9 — Verify Linux Home Manager configuration builds

**Status:** Backlog
**Outcome:** The declared Linux Home Manager activation package is successfully built with the committed flake inputs, without activating it.
**Reference:** Outstanding Linux build verification in the [repository structure plan](docs/superpowers/plans/2026-11-08-repository-structure.md#task-5-integrate-review-and-prove-behavior).

**Done when:**
- Select a suitable `x86_64-linux` host or CI runner. A remote builder configured on the Mac is not required.
- Successfully run `nix build --no-link --no-update-lock-file './nix/linux#homeConfigurations."daehyun@poseidon".activationPackage'` on the selected Linux builder, using the committed lockfile.
- Record the tested revision, build platform, and resulting activation-package output. Evaluation or obtaining a derivation path alone does not count as build verification.
- Diagnose any build failure and review necessary configuration or dependency fixes explicitly; do not silently remove packages or update inputs to force success. Do not run Home Manager activation or change host services as part of this verification.

## INFRA-10 — Manage Plex Media Server on Thales

**Status:** Backlog
**Outcome:** Plex starts reliably on Thales after a rebuild without losing its library or settings.

**Done when:**
- Declare and verify the supported startup mechanism, including whether Plex requires a macOS login session.
- Preserve the existing library, media paths, and account state; keep these and credentials outside Git.
- Verify startup and library access after a reboot.

## INFRA-11 — Manage Kubernetes workloads on Thales

**Status:** Backlog
**Outcome:** Kubernetes workloads chosen for Thales can be deployed and recovered from versioned configuration.

**Done when:**
- Choose and document the cluster runtime and the workloads to host.
- Version workload configuration; keep credentials and persistent data outside Git.
- Verify deployment, restart, and recovery for the workloads.

## INFRA-12 — Keep credentials out of home backups

**Status:** Backlog
**Outcome:** Passwordless Restic snapshots contain the intended home files without exposing credentials.
**Reference:** [Home backups](README.md#home-backups)

**Done when:**
- Define which home paths are backed up. Keep credential files, including the checkout's `.env`, private rclone configs, and SSH private keys, out of snapshots.
- Verify with synthetic credentials that intended files can be restored and credential files are absent.
- Review existing snapshots for exposure without displaying credentials, and document any required rotation or snapshot remediation.
