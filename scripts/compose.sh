#!/usr/bin/env sh
# `docker compose` with the project's compose.d/ extensions (scripts/compose-files.sh). The
# Makefile routes $(DC) through this wrapper only when compose.d/*.yaml exists, so the file list
# is computed when each command runs, after `make up` may have regenerated compose.override.yaml.
set -eu
cd "$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
. ./scripts/compose-files.sh
exec docker compose "$@"
