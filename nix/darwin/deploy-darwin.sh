#!/usr/bin/env bash
set -euo pipefail

repository=daehyunpy/my-nix-config
origin=https://github.com/$repository.git
profile=/nix/var/nix/profiles/system
current=/run/current-system
state=/var/db/nix-deploy

fail() {
  printf 'macOS deployment: %s\n' "$*" >&2
  exit 1
}

checkout_git() {
  /usr/bin/sudo -n -H -u "$DEPLOY_USER" -- "$(command -v git)" \
    --no-replace-objects -C "$DEPLOY_CHECKOUT" "$@"
}

check_checkout() {
  [[ $(checkout_git symbolic-ref -q HEAD) == refs/heads/main ]] || fail 'checkout is not on main'
  local status
  status=$(checkout_git status --porcelain) || fail 'cannot inspect checkout'
  [[ -z $status ]] || fail 'checkout is dirty; leaving it untouched'
  checkout_git merge-base --is-ancestor HEAD "$1" || fail 'checkout cannot fast-forward to the validated commit'
}

ci_passed() {
  local sha=$1
  curl --fail --silent --show-error --max-time 20 \
    --header 'Accept: application/vnd.github+json' \
    "https://api.github.com/repos/$repository/actions/workflows/validate.yml/runs?branch=main&event=push&head_sha=$sha&per_page=1" |
    jq -e --arg sha "$sha" --arg repo "$repository" '
      .workflow_runs[0] |
      .head_sha == $sha and .head_repository.full_name == $repo and
      .head_branch == "main" and .event == "push" and
      .status == "completed" and .conclusion == "success"
    ' >/dev/null
}

ssh_ready() {
  /usr/bin/ssh-keyscan -T 5 -t ed25519 127.0.0.1 2>/dev/null |
    awk '$2 == "ssh-ed25519" { found=1 } END { exit !found }'
}

tailscale_node() {
  timeout 30 "$DEPLOY_TAILSCALE" "--socket=$DEPLOY_TAILSCALE_SOCKET" wait >/dev/null &&
    timeout 5 "$DEPLOY_TAILSCALE" "--socket=$DEPLOY_TAILSCALE_SOCKET" status --json |
    jq -er 'select(.BackendState == "Running" and .Self.Online == true) | .Self.ID | strings | select(length > 0)'
}

health_matches() {
  ssh_ready && { [[ -z $1 ]] || [[ $(tailscale_node) == "$1" ]]; }
}

unattended_for_host() {
  local marker=$1/etc/nix-deploy-unattended
  [[ -f $marker && $(<"$marker") == "$DEPLOY_HOST" ]]
}

profile_matches() {
  [[ $(readlink "$current") == "$1" && $(cat "$profile/systemConfig") == "$1" ]]
}

activate() {
  "$1/sw/bin/darwin-rebuild" activate
}

switch_system() {
  local next=$1 previous=$2 generation=$3 node=$4 sha=$5 current_target
  profile_matches "$previous" || fail 'system changed while preparing deployment'
  nix-env --profile "$profile" --set "$next" || fail 'could not set the new generation'

  if activate "$next" && profile_matches "$next" && health_matches "$node"; then
    printf 'Activated %s at %s; health checks passed.\n' "$DEPLOY_HOST" "$sha"
    return
  fi

  printf '%s\n' "$sha" > "$state/rejected"
  current_target=$(readlink "$current")
  [[ $(cat "$profile/systemConfig") == "$next" && ( $current_target == "$previous" || $current_target == "$next" ) ]] ||
    fail 'deployment failed and another switch changed the system; refusing to overwrite it'
  printf 'Deployment failed; restoring generation %s.\n' "$generation" >&2
  if nix-env --profile "$profile" --switch-generation "$generation" && activate "$previous" &&
    profile_matches "$previous" && health_matches "$node"; then
    fail "rolled back successfully; $sha will not be retried automatically"
  fi
  fail 'rollback or recovery checks failed; inspect the Mac from the console'
}

deploy() {
  [[ $(id -u) -eq 0 && $(hostname -s) == "$DEPLOY_HOST" ]] ||
    fail "run as root on $DEPLOY_HOST only"
  local previous generation revision remote sha node="" next
  previous=$(readlink "$current")
  profile_matches "$previous" || fail 'active system and profile do not agree'
  unattended_for_host "$previous" || fail "bootstrap the $DEPLOY_HOST unattended generation before deploying"
  generation=$(readlink "$profile")
  [[ $generation =~ ^system-([0-9]+)-link$ ]] || fail 'cannot identify rollback generation'
  generation=${BASH_REMATCH[1]}
  revision=$(jq -er '.configurationRevision | select(test("^[0-9a-f]{40}$"))' "$previous/darwin-version.json") ||
    fail 'active system is not pinned to a Git commit'

  remote=$(git ls-remote --exit-code "$origin" refs/heads/main) || fail 'cannot read upstream main'
  read -r sha _ <<< "$remote"
  [[ $sha =~ ^[0-9a-f]{40}$ ]] || fail 'invalid upstream commit'
  if [[ $sha == "$revision" ]]; then
    printf '%s already runs %s.\n' "$DEPLOY_HOST" "$sha"
    return
  fi
  install -d -m 0700 "$state"
  if [[ -f $state/rejected && $(<"$state/rejected") == "$sha" ]]; then
    fail "$sha previously failed activation; not retrying"
  fi
  if ! ci_passed "$sha"; then
    printf 'Waiting for successful Validate configuration CI on %s.\n' "$sha"
    return
  fi

  checkout_git fetch --no-tags "$origin" refs/heads/main || fail 'could not fetch upstream into the checkout'
  checkout_git merge-base --is-ancestor "$revision" "$sha" || fail 'upstream would replace deployed history'
  check_checkout "$sha"
  nix build --no-update-lock-file --no-write-lock-file --out-link "$state/candidate" \
    "github:$repository/$sha?dir=nix/darwin#${DEPLOY_HOST}-unattended" || fail 'candidate build failed'
  next=$(readlink "$state/candidate")
  unattended_for_host "$next" || fail "candidate does not support unattended activation on $DEPLOY_HOST"
  [[ $(jq -er '.configurationRevision' "$next/darwin-version.json") == "$sha" ]] || fail 'built revision does not match CI'
  # Reloading this job would kill the process before it could finish or roll back.
  cmp -s /Library/LaunchDaemons/org.nixos.nix-deploy.plist \
    "$next/Library/LaunchDaemons/org.nixos.nix-deploy.plist" ||
    fail 'candidate changes the deployment timer; apply it manually'

  ssh_ready || fail 'SSH is already unhealthy; no switch attempted'
  if [[ -n ${DEPLOY_TAILSCALE_SOCKET:-} ]]; then
    node=$(tailscale_node) || fail 'Tailscale is already unhealthy; no switch attempted'
  fi
  profile_matches "$previous" || fail 'system changed while building'
  check_checkout "$sha"
  checkout_git merge --ff-only "$sha" || fail 'could not update the live dotfile checkout'
  # Do not rewind the user checkout if the system generation rolls back.
  switch_system "$next" "$previous" "$generation" "$node" "$sha"
}

if [[ ${BASH_SOURCE[0]} == "$0" ]]; then
  deploy
fi
