<#
.SYNOPSIS
    Builds the signed app for a GitHub release: build/Nearfire-<version>.apk.
.DESCRIPTION
    Checks that the version is the same everywhere, exports the preset "GitHub", repairs the
    package (see fix_package.py), signs it with the release key, and checks the result.
    Does not publish anything.
.PARAMETER Tag
    The git tag of the release, for example v0.12.0. Must fit the version in project.godot.
.EXAMPLE
    pwsh tools/build_release.ps1
.NOTES
    Needs godot 4.8 with export templates, the Android SDK, Java 17 and Python 3.
    Reads NEARFIRE_KEYSTORE (path) and NEARFIRE_KEYSTORE_PASSWORD, or else the files
    nearfire-release.keystore and nearfire-release.password.txt in ~/Android/keys.
    Exit codes: 0 success | 2 something is missing | 3 a check failed
#>
[CmdletBinding()]
param([string]$Tag)

$ErrorActionPreference = 'Stop'
$project = Split-Path $PSScriptRoot -Parent
# Fingerprint of the release key. Phones refuse an update signed with any other key.
$certificate = 'e9fbe6fa6999fb8c8c7bf5cf0195eeb700a1d0d48d5a51de899bcfe2e25c4913'

# ============ PHASE 1: VERSION AND KEY ============
$version = (Select-String -Path "$project/project.godot" -Pattern '^config/version="([\d.]+)"').Matches[0].Groups[1].Value
$names = (Select-String -Path "$project/export_presets.cfg" -Pattern '^version/name="([\d.]+)"').Matches | ForEach-Object { $_.Groups[1].Value }
if ($names | Where-Object { $_ -ne $version }) { Write-Output "export_presets.cfg does not say $version"; exit 3 }
if ($Tag -and $Tag -ne "v$version") { Write-Output "Tag $Tag does not fit version $version"; exit 3 }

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
$python = Get-Command python3, python -ErrorAction SilentlyContinue |
    Where-Object { & $_.Source --version 2>$null } | Select-Object -First 1
if (-not $python) { Write-Output 'Python 3 is missing'; exit 2 }
$tools = Get-ChildItem "$sdk/build-tools" | Sort-Object { [version]($_.Name -replace '-.*') } | Select-Object -Last 1
$signer = "$($tools.FullName)/lib/apksigner.jar"
$zipalign = Join-Path $tools.FullName ($IsWindows ? 'zipalign.exe' : 'zipalign')

# ============ PHASE 2: EXPORT ============
New-Item -ItemType Directory -Force "$project/build" | Out-Null
$apk = "$project/build/Nearfire-$version.apk"
$raw = "$project/build/Nearfire-raw.apk"
$plain = "$project/build/Nearfire-plain.apk"
Remove-Item $apk, "$apk.idsig", $raw, "$raw.idsig", $plain -ErrorAction Ignore
$env:GODOT_ANDROID_KEYSTORE_RELEASE_PATH = $store
$env:GODOT_ANDROID_KEYSTORE_RELEASE_USER = 'nearfire'
$env:GODOT_ANDROID_KEYSTORE_RELEASE_PASSWORD = $password
foreach ($try in 1..2) { godot --headless --path $project --import *> $null } # The second one sees all new files.
$log = godot --headless --path $project --export-release GitHub $raw 2>&1 | Out-String
if (-not (Test-Path $raw) -or $log -match 'SCRIPT ERROR') { Write-Output $log; exit 3 }

# ============ PHASE 3: REPAIR AND SIGN ============
& $python.Source "$PSScriptRoot/fix_package.py" $raw $plain
if ($LASTEXITCODE -ne 0) { exit 3 }
& $zipalign -P 16 4 $plain $apk
if ($LASTEXITCODE -ne 0) { Write-Output 'zipalign failed'; exit 3 }
$env:NEARFIRE_SIGN_PASSWORD = $password
& "$java/bin/java" -jar $signer sign --ks $store --ks-key-alias nearfire --ks-pass env:NEARFIRE_SIGN_PASSWORD `
    --v1-signing-enabled true --v2-signing-enabled true --v3-signing-enabled true --v4-signing-enabled false $apk
$signed = $LASTEXITCODE
Remove-Item Env:NEARFIRE_SIGN_PASSWORD, $raw, "$raw.idsig", $plain -ErrorAction Ignore
if ($signed -ne 0) { Write-Output 'Signing failed'; exit 3 }

# ============ PHASE 4: CHECKS ============
$signature = & "$java/bin/java" -jar $signer verify --print-certs $apk 2>&1 | Out-String
if ($LASTEXITCODE -ne 0 -or $signature -notmatch "certificate SHA-256 digest: $certificate") {
    Write-Output 'Not signed with the release key:' $signature; exit 3
}
& $zipalign -c -P 16 4 $apk
if ($LASTEXITCODE -ne 0) { Write-Output 'The app is not aligned'; exit 3 }
& $python.Source "$PSScriptRoot/fix_package.py" --check $apk
if ($LASTEXITCODE -ne 0) { exit 3 }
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
