#!/usr/bin/env bash
set -euo pipefail

if (($# > 1)) || [[ $# == 1 && ! ${1-} =~ ^[a-zA-Z0-9][a-zA-Z0-9-]*$ ]]; then
  printf 'Usage: apply-nix [hostname]\n' >&2
  exit 2
fi

platform=$(uname -s)
case "$platform" in
  Darwin)
    runner=/run/current-system/sw/bin/deploy-darwin
    if [[ ! -x "$runner" ]]; then
      printf 'Bootstrap the macOS unattended generation first (see README.md).\n' >&2
      exit 1
    fi
    exec /usr/bin/sudo -- "$runner" "$@"
    ;;
  Linux)
    exec "${APPLY_NIX_LINUX:?Use the Home Manager-installed apply-nix command}" "$@"
    ;;
  *)
    printf 'Unsupported platform: %s\n' "$platform" >&2
    exit 1
    ;;
esac
