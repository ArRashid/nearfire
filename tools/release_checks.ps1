<#
.SYNOPSIS
    The checks that stop a bad release. build_release.ps1 loads this file.
.DESCRIPTION
    Every Get-...Problem answers with a text that says what is wrong, or with nothing when all is well.
    tests/test_release_checks.ps1 tries them on good and bad input.
#>

# The certificate of the release key. Phones refuse an update signed with any other one, so this
# never changes. The same value stands in games.json of https://gitlab.com/ArRashid/fdroid
$ReleaseCertificate = 'e9fbe6fa6999fb8c8c7bf5cf0195eeb700a1d0d48d5a51de899bcfe2e25c4913'

# Whole lines that Godot prints although nothing is wrong. Add one only after a real run
# showed it, with the reason. None is known: clean imports and exports print no error.
$HarmlessErrors = @()

<# Takes the text of "apksigner verify --print-certs". #>
function Get-CertificateProblem([string]$Signature) {
    $found = @([regex]::Matches($Signature, 'certificate SHA-256 digest: ([0-9a-f]{64})') |
        ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique)
    if (-not $found) { return "No certificate found in:`n$Signature" }
    if ($found.Count -gt 1 -or $found[0] -ne $ReleaseCertificate) {
        "Signed with the wrong key.`n  expected $ReleaseCertificate`n  found    $($found -join ', ')"
    }
}

<# The version code must be higher than in the release before this version, and have a changelog. #>
function Get-VersionCodeProblem([string]$Project, [string]$Version) {
    $pattern = '(?m)^version/code=(\d+)'
    $codes = @([regex]::Matches((Get-Content "$Project/export_presets.cfg" -Raw), $pattern) |
        ForEach-Object { [int]$_.Groups[1].Value } | Sort-Object -Unique)
    if ($codes.Count -ne 1) { return "export_presets.cfg needs one version code for all presets, found: $($codes -join ', ')" }
    $code = $codes[0]
    $changelog = "fastlane/metadata/android/en-US/changelogs/$code.txt"
    if (-not (Test-Path "$Project/$changelog") -or [string]::IsNullOrWhiteSpace((Get-Content "$Project/$changelog" -Raw))) {
        return "Version code $code has no changelog: write $changelog"
    }

    # GitHub knows all tags; a shallow checkout does not, and would look like a first release.
    $answer = git -C $Project ls-remote --tags origin 2>&1 | ForEach-Object { "$_" }
    if ($LASTEXITCODE -ne 0) { return "Cannot read the release tags of origin, so the version code is unchecked:`n$($answer -join "`n")" }
    # Only older versions count, so the same tag can be built again.
    $previous = $answer | Select-String '^([0-9a-f]+)\s+refs/tags/v(\d+\.\d+\.\d+)$' |
        ForEach-Object { [pscustomobject]@{ Commit = $_.Matches[0].Groups[1].Value; Version = [version]$_.Matches[0].Groups[2].Value } } |
        Where-Object Version -lt ([version]$Version) | Sort-Object Version | Select-Object -Last 1
    if (-not $previous) { return } # The first release.
    $old = git -C $Project show "$($previous.Commit):export_presets.cfg" 2>&1 | Out-String
    if ($LASTEXITCODE -ne 0 -or $old -notmatch $pattern) {
        return "Cannot read the version code of v$($previous.Version). Run: git fetch --tags`n$old"
    }
    if ($code -le [int]$Matches[1]) {
        "Version code $code is not higher than $($Matches[1]) in v$($previous.Version): raise version/code in both presets"
    }
}

<# Godot can exit 0 after an error, so this reads its text as well as its exit code. #>
function Get-GodotProblem([string]$Step, [string[]]$Log, [int]$ExitCode) {
    $Log = $Log -replace '\e\[[\d;]*m' # Colours, which Godot writes even into a pipe.
    $errors = @($Log | Select-String -CaseSensitive 'ERROR:' -Context 0, 3 |
        Where-Object { $_.Line.Trim() -cnotin $HarmlessErrors })
    if ($errors) { return "Godot reported errors ($Step, exit code $ExitCode):`n$(($errors | Out-String).Trim())" }
    if ($ExitCode -ne 0) { "Godot failed ($Step, exit code $ExitCode):`n$(($Log | Select-Object -Last 40) -join "`n")" }
}
