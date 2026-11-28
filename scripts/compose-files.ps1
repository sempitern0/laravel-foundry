# Dot-sourced by PowerShell scripts that call `docker compose`, and used by scripts/compose.ps1.
# POSIX twin and contract: scripts/compose-files.sh (docs/EXTENSIONS.md). Without
# compose.d/*.yaml nothing changes; with extensions COMPOSE_FILE lists compose.yaml, the host's
# compose.override.yaml when present and compose.d/*.yaml in name order. A COMPOSE_FILE already
# set by the caller wins; one this function set earlier in the same session (scripts run with
# `& script.ps1` share the process environment) is recomputed, so it never goes stale.
function Set-FoundryComposeFiles {
    param([Parameter(Mandatory = $true)][string]$Root)
    $ours = $env:FOUNDRY_COMPOSE_FILE
    if (-not [string]::IsNullOrEmpty($env:COMPOSE_FILE) -and $env:COMPOSE_FILE -ne $ours) { return }
    if (-not [string]::IsNullOrEmpty($ours)) { Remove-Item Env:COMPOSE_FILE, Env:FOUNDRY_COMPOSE_FILE -ErrorAction SilentlyContinue }
    $extensionDir = Join-Path $Root 'compose.d'
    if (-not (Test-Path -LiteralPath $extensionDir -PathType Container)) { return }
    $extensions = @(Get-ChildItem -LiteralPath $extensionDir -File | Where-Object { $_.Extension -eq '.yaml' } | Sort-Object -Property Name)
    if ($extensions.Count -eq 0) { return }
    $files = @(Join-Path $Root 'compose.yaml')
    $override = Join-Path $Root 'compose.override.yaml'
    if (Test-Path -LiteralPath $override -PathType Leaf) { $files += $override }
    $files += @($extensions | ForEach-Object { $_.FullName })
    $env:COMPOSE_FILE = $files -join [System.IO.Path]::PathSeparator
    $env:FOUNDRY_COMPOSE_FILE = $env:COMPOSE_FILE
}
