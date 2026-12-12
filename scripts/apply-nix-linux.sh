#!/usr/bin/env bash
set -euo pipefail

checkout=${NIX_CONFIG_CHECKOUT:?Missing the Nix configuration checkout}
profile=${NIX_CONFIG_HOME_PROFILE:?No Linux Home Manager profile configured}
if (($# == 1)); then
  profile="${profile%@*}@$1"
fi

fail() {
  printf 'Linux apply-nix: %s\n' "$*" >&2
  exit 1
}

checkout_git() {
  git --no-replace-objects -C "$checkout" "$@"
}

check_checkout() {
  [[ $(checkout_git symbolic-ref -q HEAD) == refs/heads/main ]] || fail 'checkout must be on main'
  local status
  status=$(checkout_git status --porcelain)
  [[ -z "$status" ]] || fail 'checkout is dirty; leaving it untouched'
}

check_fast_forward() {
  checkout_git merge-base --is-ancestor HEAD "$1" || fail 'checkout cannot fast-forward to the validated commit'
}

auto_apply() {
  local sha target
  export GIT_TERMINAL_PROMPT=0
  checkout_git fetch --no-tags "$origin" refs/heads/main
  sha=$(checkout_git rev-parse --verify FETCH_HEAD)
  [[ $sha =~ ^[0-9a-f]{40}$ ]] || fail 'invalid upstream commit'
  if [[ $sha == "$NIX_CONFIG_REVISION" ]]; then
    printf 'Already running %s.\n' "$sha"
    return
  fi
  check_fast_forward "$sha"
  if ! ci_passed "$sha"; then
    printf 'Waiting for successful Validate configuration CI on %s.\n' "$sha"
    return
  fi

  target="github:$repository/$sha?dir=nix/linux"
  nix build --no-link --no-update-lock-file --no-write-lock-file \
    "$target#homeConfigurations.\"$profile\".activationPackage"
  check_checkout
  check_fast_forward "$sha"
  checkout_git merge --ff-only "$sha"
  printf 'Applying %s at %s.\n' "$profile" "$sha"
  exec home-manager switch --no-update-lock-file --no-write-lock-file --flake "$target#$profile"
}

check_checkout
if [[ ${NIX_CONFIG_AUTO_APPLY:-0} == 1 ]]; then
  auto_apply
else
  exec home-manager switch --no-update-lock-file --no-write-lock-file --flake "$checkout/nix/linux#$profile"
fi
