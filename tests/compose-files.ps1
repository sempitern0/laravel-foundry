# compose.d/ extension contract on Windows PowerShell 5.1 (scripts/compose-files.ps1).
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest
. (Join-Path $PSScriptRoot '../scripts/compose-files.ps1')
$temp = Join-Path ([System.IO.Path]::GetTempPath()) ('foundry-compose-' + [Guid]::NewGuid().ToString('N'))
$savedFile = $env:COMPOSE_FILE
$savedOurs = $env:FOUNDRY_COMPOSE_FILE
try {
    [void](New-Item -ItemType Directory -Path $temp)
    Remove-Item Env:COMPOSE_FILE, Env:FOUNDRY_COMPOSE_FILE -ErrorAction SilentlyContinue
    Set-FoundryComposeFiles -Root $temp
    if ($env:COMPOSE_FILE) { throw 'Without compose.d the helper must not set COMPOSE_FILE' }

    [void](New-Item -ItemType Directory -Path (Join-Path $temp 'compose.d'))
    [System.IO.File]::WriteAllText((Join-Path $temp 'compose.override.yaml'), "services: {}`n")
    [System.IO.File]::WriteAllText((Join-Path $temp 'compose.d/20-b.yaml'), "services: {}`n")
    [System.IO.File]::WriteAllText((Join-Path $temp 'compose.d/10-a.yaml'), "services: {}`n")
    [System.IO.File]::WriteAllText((Join-Path $temp 'compose.d/README.md'), "notes`n")
    Set-FoundryComposeFiles -Root $temp
    $names = @($env:COMPOSE_FILE.Split([System.IO.Path]::PathSeparator) | ForEach-Object { Split-Path -Leaf $_ })
    if (($names -join ',') -ne 'compose.yaml,compose.override.yaml,10-a.yaml,20-b.yaml') { throw "Unexpected order: $($names -join ',')" }

    # A value this helper set earlier in the session is recomputed when extensions change.
    [System.IO.File]::WriteAllText((Join-Path $temp 'compose.d/30-c.yaml'), "services: {}`n")
    Set-FoundryComposeFiles -Root $temp
    if (-not $env:COMPOSE_FILE.EndsWith('30-c.yaml')) { throw 'Stale COMPOSE_FILE kept after adding an extension' }

    # A COMPOSE_FILE chosen by the caller wins.
    Remove-Item Env:FOUNDRY_COMPOSE_FILE
    $env:COMPOSE_FILE = 'custom.yaml'
    Set-FoundryComposeFiles -Root $temp
    if ($env:COMPOSE_FILE -ne 'custom.yaml') { throw 'Caller COMPOSE_FILE was replaced' }
    Write-Host 'PASS compose.d extensions on Windows: order, refresh and caller override'
} finally {
    $env:COMPOSE_FILE = $savedFile
    $env:FOUNDRY_COMPOSE_FILE = $savedOurs
    if (Test-Path -LiteralPath $temp) { Remove-Item -LiteralPath $temp -Recurse -Force }
}
