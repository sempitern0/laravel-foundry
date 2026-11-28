# Index of environment files (`make env-list`). POSIX twin: scripts/env-list.sh.
# Prints each template's first line ("# file - purpose") and whether the real file exists; values are never read.
$ErrorActionPreference = 'Stop'
Set-Location (Split-Path -Parent $PSScriptRoot)
$templates = @('.env.example', 'app/.env.example') + @(Get-ChildItem -File -Filter '*.env.example' | Sort-Object Name | ForEach-Object { $_.Name })
'{0,-24} {1,-9} {2}' -f 'FILE', 'STATE', 'PURPOSE'
foreach ($template in $templates) {
    if (-not (Test-Path -LiteralPath $template)) { continue }
    $file = $template.Substring(0, $template.Length - '.example'.Length)
    $state = if (Test-Path -LiteralPath $file) { 'present' } else { 'missing' }
    if ($template -eq 'app/.env.example') { $purpose = 'Laravel application settings (from the starter)' }
    else {
        # Get-Content closes the file; ReadLines | Select-Object -First 1 would keep it locked on Windows.
        $first = Get-Content -LiteralPath $template -TotalCount 1 -Encoding UTF8
        $purpose = if ($first -match '^# \S+ \S (.+)$') { $Matches[1] } else { '(no description: add a "# file - purpose" first line)' }
    }
    '{0,-24} {1,-9} {2}' -f $file, $state, $purpose
}
''
'Create one with: cp FILE.example FILE. Each template explains when it is needed.'
