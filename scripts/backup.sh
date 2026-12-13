#!/usr/bin/env bash
exec restic backup --insecure-no-password "$@" -- "${HOME:?HOME must be set}"
