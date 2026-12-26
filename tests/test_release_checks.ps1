<#
.SYNOPSIS
    Tries the checks of tools/release_checks.ps1 on good and bad input.
.DESCRIPTION
    Makes small git repositories in the temporary folder. Needs no key, Godot or network.
.EXAMPLE
    pwsh tests/test_release_checks.ps1
.NOTES
    Exit codes: 0 success | 3 a test failed
#>
$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../tools/release_checks.ps1"
$script:failed = 0

# $Expected is a part of the problem, or nothing when the check must pass.
function Test-Answer([string]$Name, [string]$Problem, [string]$Expected) {
    $ok = $Expected ? $Problem.Contains($Expected) : -not $Problem
    Write-Output "$($ok ? 'ok  ' : 'FAIL') release_checks: $Name"
    if (-not $ok) { Write-Output "     expected '$Expected', got '$Problem'"; $script:failed++ }
}

# ============ PHASE 1: CERTIFICATE ============
$line = 'V3.0 Signer: certificate SHA-256 digest: ' # Older build tools write "Signer #1 certificate ...".
Test-Answer 'the release key passes' (Get-CertificateProblem "$line$ReleaseCertificate")
Test-Answer 'it passes with older build tools' (Get-CertificateProblem "Signer #1 certificate SHA-256 digest: $ReleaseCertificate")
Test-Answer 'another key fails' (Get-CertificateProblem "$line$('ab' * 32)") 'wrong key'
Test-Answer 'a second signer fails' (Get-CertificateProblem "$line$ReleaseCertificate`n$line$('ab' * 32)") 'wrong key'
Test-Answer 'no certificate fails' (Get-CertificateProblem 'DOES NOT VERIFY') 'No certificate'

# ============ PHASE 2: OUTPUT OF GODOT ============
Test-Answer 'clean output passes' (Get-GodotProblem 'export' @('Godot Engine v4.8', 'WARNING: something', 'savepack: end') 0)
foreach ($bad in 'ERROR: Cannot open file.', 'SCRIPT ERROR: Parse Error', 'USER ERROR: x', 'SHADER ERROR: x') {
    Test-Answer "'$bad' fails" (Get-GodotProblem 'export' @('a', $bad, '   at: somewhere') 0) $bad
}
Test-Answer 'an error in colour fails' (Get-GodotProblem 'import' @("`e[1;31mERROR:`e[0;91m Red.`e[0m") 0) 'ERROR: Red.'
Test-Answer 'a bad exit code fails' (Get-GodotProblem 'import' @('last words') 1) 'last words'
$HarmlessErrors = @('ERROR: Known.')
Test-Answer 'a known harmless line passes' (Get-GodotProblem 'export' @('ERROR: Known.') 0)
Test-Answer 'a line that only starts like it fails' (Get-GodotProblem 'export' @('ERROR: Known. And more') 0) 'And more'

# ============ PHASE 3: VERSION CODE ============
$folder = Join-Path ([IO.Path]::GetTempPath()) "nearfire-checks-$PID"
$origin = "$folder/origin"
$logs = 'fastlane/metadata/android/en-US/changelogs'

function Set-Release([string]$Project, [int]$Code) {
    "[preset.0.options]`nversion/code=$Code`n[preset.1.options]`nversion/code=$Code" | Set-Content "$Project/export_presets.cfg"
}
function Add-Release([string]$Version, [int]$Code) {
    Set-Release $origin $Code
    'News' | Set-Content "$origin/$logs/$Code.txt"
    git -C $origin add .
    git -C $origin -c user.name=test -c user.email=test@example.com -c commit.gpgsign=false commit -qm $Version
    git -C $origin -c tag.gpgsign=false tag "v$Version"
}
try {
    New-Item -ItemType Directory -Force "$origin/$logs" | Out-Null
    git -C $folder init -q origin
    git -C $origin config core.autocrlf false
    Add-Release '0.9.0' 8
    git clone -q $origin "$folder/first" 2>&1 | Out-Null
    Test-Answer 'the first release passes' (Get-VersionCodeProblem "$folder/first" '0.9.0')
    Add-Release '0.10.0' 9
    git clone -q $origin "$folder/full" 2>&1 | Out-Null
    $full = "$folder/full"
    Test-Answer 'a higher code and the same tag again pass' (Get-VersionCodeProblem $full '0.10.0')
    Test-Answer 'the same code fails' (Get-VersionCodeProblem $full '0.10.1') 'not higher than 9 in v0.10.0'
    Set-Release $full 8
    Test-Answer 'a lower code fails' (Get-VersionCodeProblem $full '0.10.1') 'not higher than 9 in v0.10.0'
    Test-Answer 'an older tag built again passes' (Get-VersionCodeProblem $full '0.9.0')
    Set-Release $full 10
    Test-Answer 'a missing changelog fails' (Get-VersionCodeProblem $full '0.10.1') "write $logs/10.txt"
    '' | Set-Content "$full/$logs/10.txt"
    Test-Answer 'an empty changelog fails' (Get-VersionCodeProblem $full '0.10.1') "write $logs/10.txt"
    'News' | Set-Content "$full/$logs/10.txt"
    Test-Answer 'a new code with a changelog passes' (Get-VersionCodeProblem $full '0.10.1')
    "version/code=9`nversion/code=10" | Set-Content "$full/export_presets.cfg"
    Test-Answer 'different codes in the presets fail' (Get-VersionCodeProblem $full '0.10.1') 'one version code'

    # Like Actions: one commit, no other tags until the workflow fetches them.
    $shallow = "$folder/shallow"
    git clone -q --depth 1 --no-tags "file://$($origin.Replace('\', '/'))" $shallow 2>&1 | Out-Null
    Test-Answer 'a shallow checkout without tags fails' (Get-VersionCodeProblem $shallow '0.10.0') 'git fetch --tags'
    git -C $shallow fetch -q --depth=1 origin '+refs/tags/v*:refs/tags/v*' 2>&1 | Out-Null
    Test-Answer 'it passes after fetching them' (Get-VersionCodeProblem $shallow '0.10.0')
    git -C $shallow remote set-url origin "$folder/nowhere"
    Test-Answer 'unreadable tags fail' (Get-VersionCodeProblem $shallow '0.10.0') 'Cannot read the release tags'
} finally {
    if (Test-Path $folder) { Remove-Item -Recurse -Force $folder }
}
Write-Output "release_checks: $script:failed failed"
exit ($script:failed ? 3 : 0)
