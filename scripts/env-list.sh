#!/usr/bin/env sh
# Index of environment files (`make env-list`, README § Environment files). Each template starts
# with "# <file> — <purpose>": this prints that line and whether the real file exists. Values are
# never read. PowerShell twin: scripts/env-list.ps1.
set -eu
cd "$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)"
printf '%-24s %-9s %s\n' 'FILE' 'STATE' 'PURPOSE'
for template in .env.example app/.env.example *.env.example; do
  [ -f "$template" ] || continue
  file=${template%.example}
  state=missing
  [ -f "$file" ] && state=present
  if [ "$template" = app/.env.example ]; then purpose='Laravel application settings (from the starter)'
  else purpose=$(sed -n '1s/^# [^ ]* — //p' "$template"); fi
  printf '%-24s %-9s %s\n' "$file" "$state" "${purpose:-(no description: add a \"# file — purpose\" first line)}"
done
printf '\nCreate one with: cp FILE.example FILE. Each template explains when it is needed.\n'
