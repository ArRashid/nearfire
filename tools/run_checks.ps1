<#
.SYNOPSIS
    Imports the project and runs every test file, in parallel.
.DESCRIPTION
    Each tests/test_*.gd runs in its own headless Godot process on its own ports.
    Without -Only it also tries the checks of the release build.
.PARAMETER Only
    Run one test file, for example test_net.
.EXAMPLE
    pwsh tools/run_checks.ps1
.EXAMPLE
    pwsh tools/run_checks.ps1 -Only test_net
.NOTES
    Needs godot 4.8 on PATH. Exit codes: 0 success | 2 godot missing | 3 a check failed
#>
[CmdletBinding()]
param([string]$Only)

$project = Split-Path $PSScriptRoot -Parent
if (-not (Get-Command godot -ErrorAction SilentlyContinue)) { Write-Error 'godot is not on PATH'; exit 2 }

# ============ PHASE 1: IMPORT ============
# New assets can only be preloaded after their first import, so scripts using them
# fail once. Import again before calling it an error.
foreach ($try in 1..2) {
    $import = godot --headless --path $project --import 2>&1 | Out-String
    # Godot can exit 0 after a script error, so read the text as well.
    $bad = $import -match 'SCRIPT ERROR|(?m)^ERROR:'
    if (-not $bad) { break }
}
if ($bad) { $import -split "`n" | Select-String 'ERROR|^\s+at:'; exit 3 }

# ============ PHASE 2: TESTS ============
$files = Get-ChildItem "$project/tests/test_*.gd" | Where-Object BaseName -ne 'test_case' | ForEach-Object BaseName
if ($Only) { $files = $files | Where-Object { $_ -eq $Only } }
if (-not $files) { Write-Error "No test file named '$Only'"; exit 3 }
$results = $files | ForEach-Object -ThrottleLimit 6 -Parallel {
    $text = godot --headless --path $using:project --script tests/run_tests.gd -- $_ 2>&1 | Out-String
    [pscustomobject]@{ Name = $_; Ok = $LASTEXITCODE -eq 0; Text = $text }
}
$results | ForEach-Object { $_.Text }
$releaseOk = $true
if (-not $Only) { pwsh -NoProfile -File "$project/tests/test_release_checks.ps1"; $releaseOk = $LASTEXITCODE -eq 0 }
exit (($results | Where-Object { -not $_.Ok }) -or -not $releaseOk ? 3 : 0)
