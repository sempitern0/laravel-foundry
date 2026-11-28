# `docker compose` with the project's compose.d/ extensions. POSIX twin: scripts/compose.sh.
# The Makefile uses this wrapper on Windows only when compose.d/*.yaml exists.
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
. (Join-Path $PSScriptRoot 'compose-files.ps1')
Set-FoundryComposeFiles -Root $root
Push-Location -LiteralPath $root
try { & docker compose @args } finally { Pop-Location }
exit $LASTEXITCODE
