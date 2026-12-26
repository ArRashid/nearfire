<#
.SYNOPSIS
    Builds the signed app for a GitHub release: build/Nearfire-<version>.apk.
.DESCRIPTION
    Checks that the version is the same everywhere and its code went up, exports the preset
    "GitHub", and checks the output of Godot, the key and the content of the result.
    The checks themselves are in release_checks.ps1. Does not publish anything.
.PARAMETER Tag
    The git tag of the release, for example v0.12.0. Must fit the version in project.godot.
.EXAMPLE
    pwsh tools/build_release.ps1
.NOTES
    Needs godot 4.8 with export templates, the Android SDK, Java 17, and git with the release tags.
    Reads NEARFIRE_KEYSTORE (path) and NEARFIRE_KEYSTORE_PASSWORD, or else the files
    nearfire-release.keystore and nearfire-release.password.txt in ~/Android/keys.
    Exit codes: 0 success | 2 something is missing | 3 a check failed
#>
[CmdletBinding()]
param([string]$Tag)

$ErrorActionPreference = 'Stop'
$project = Split-Path $PSScriptRoot -Parent
. "$PSScriptRoot/release_checks.ps1"

# ============ PHASE 1: VERSION AND KEY ============
$version = (Select-String -Path "$project/project.godot" -Pattern '^config/version="([\d.]+)"').Matches[0].Groups[1].Value
$names = (Select-String -Path "$project/export_presets.cfg" -Pattern '^version/name="([\d.]+)"').Matches | ForEach-Object { $_.Groups[1].Value }
if ($names | Where-Object { $_ -ne $version }) { Write-Output "export_presets.cfg does not say $version"; exit 3 }
if ($Tag -and $Tag -ne "v$version") { Write-Output "Tag $Tag does not fit version $version"; exit 3 }
$problem = Get-VersionCodeProblem $project $version
if ($problem) { Write-Output $problem; exit 3 }

$keys = Join-Path $HOME 'Android/keys'
$store = $env:NEARFIRE_KEYSTORE ? $env:NEARFIRE_KEYSTORE : "$keys/nearfire-release.keystore"
$password = $env:NEARFIRE_KEYSTORE_PASSWORD
if (-not $password -and (Test-Path "$keys/nearfire-release.password.txt")) {
    $password = (Get-Content "$keys/nearfire-release.password.txt" -Raw).Trim()
}
if (-not (Test-Path $store) -or -not $password) { Write-Output 'The release key or its password is missing'; exit 2 }
$sdk = @($env:ANDROID_HOME, "$HOME/Android/sdk") | Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1
$java = @($env:JAVA_HOME, "$HOME/Android/jdk-17") | Where-Object { $_ -and (Test-Path $_) } | Select-Object -First 1
if (-not $sdk -or -not $java) { Write-Output 'The Android SDK or Java is missing'; exit 2 }

# ============ PHASE 2: EXPORT ============
New-Item -ItemType Directory -Force "$project/build" | Out-Null
$apk = "$project/build/Nearfire-$version.apk"
if (Test-Path $apk) { Remove-Item $apk }
$env:GODOT_ANDROID_KEYSTORE_RELEASE_PATH = $store
$env:GODOT_ANDROID_KEYSTORE_RELEASE_USER = 'nearfire'
$env:GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD = $password
foreach ($try in 1..2) { # The second one sees all new files. Only the first one reports a damaged asset.
    $log = godot --headless --path $project --import 2>&1 | ForEach-Object { "$_" }
    $problem = Get-GodotProblem "import $try" $log $LASTEXITCODE
    if ($problem) { Write-Output $problem; exit 3 }
}
$log = godot --headless --path $project --export-release GitHub $apk 2>&1 | ForEach-Object { "$_" }
$problem = Get-GodotProblem 'export' $log $LASTEXITCODE
if ($problem) { Write-Output $problem; exit 3 }
if (-not (Test-Path $apk)) { Write-Output $log 'Godot made no app'; exit 3 }

# ============ PHASE 3: CHECKS ============
$tools = Get-ChildItem "$sdk/build-tools" | Sort-Object { [version]($_.Name -replace '-.*') } | Select-Object -Last 1
$signature = & "$java/bin/java" -jar "$($tools.FullName)/lib/apksigner.jar" verify --print-certs $apk 2>&1 | Out-String
if ($LASTEXITCODE -ne 0) { Write-Output $signature; exit 3 }
$problem = Get-CertificateProblem $signature
if ($problem) { Write-Output $problem; exit 3 }
$aapt = Join-Path $tools.FullName ($IsWindows ? 'aapt.exe' : 'aapt')
if ((& $aapt dump permissions $apk 2>$null | Out-String) -notmatch 'REQUEST_INSTALL_PACKAGES') {
    Write-Output 'The app may not install updates: the permission is missing'; exit 3
}
Add-Type -AssemblyName System.IO.Compression.FileSystem
$zip = [IO.Compression.ZipFile]::OpenRead($apk)
$content = $zip.Entries.FullName
$zip.Dispose()
foreach ($needed in 'assets/assets/soldiers/LICENSE.txt', 'assets/assets/fonts/OFL.txt', 'assets/assets/CREDITS.md') {
    if ($content -notcontains $needed) { Write-Output "$needed is missing in the app"; exit 3 }
}
if ($content -match '^assets/(tests|tools|docs)/') { Write-Output 'Tests or tools are in the app'; exit 3 }

($signature -split "`n" | Select-String 'SHA-256 digest').Line
"SHA-256 of the file: $((Get-FileHash $apk).Hash.ToLower())"
"Built $apk"
