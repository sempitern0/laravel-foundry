# Sourced (not executed) from the project root by scripts that call `docker compose`, and by
# scripts/compose.sh, which `make` uses when the project has extensions. PowerShell twin:
# scripts/compose-files.ps1.
#
# Contract (docs/EXTENSIONS.md):
# - Without compose.d/*.yaml nothing changes: Compose loads compose.yaml and the host's
#   compose.override.yaml by itself.
# - With extensions, COMPOSE_FILE lists compose.yaml, compose.override.yaml when present and then
#   compose.d/*.yaml in name order, so the host override still applies alongside them.
# - A COMPOSE_FILE already set by the caller wins and is left untouched. One this helper set
#   itself (FOUNDRY_COMPOSE_FILE) is recomputed, so sourcing it again after `environment.sh apply`
#   picks up a host override created in the meantime.
foundry_compose_files() {
  if [ -n "${COMPOSE_FILE:-}" ] && [ "$COMPOSE_FILE" != "${FOUNDRY_COMPOSE_FILE:-}" ]; then return 0; fi
  unset COMPOSE_FILE FOUNDRY_COMPOSE_FILE
  set -- compose.d/*.yaml
  [ -e "$1" ] || return 0
  files="$PWD/compose.yaml"
  if [ -f compose.override.yaml ]; then files="$files:$PWD/compose.override.yaml"; fi
  for file in "$@"; do files="$files:$PWD/$file"; done
  COMPOSE_FILE=$files
  FOUNDRY_COMPOSE_FILE=$files
  export COMPOSE_FILE FOUNDRY_COMPOSE_FILE
}
foundry_compose_files
