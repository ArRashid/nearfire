---
title: runbook-nearfire-release
status: draft
author: Game Team
lastupdate: 2026-12-26
reviewby: 2027-06-25
system: Nearfire
tags: [runbook, release, github, f-droid, signing]
related: [architecture-nearfire-network, strategy-nearfire-game-plan]
---

# 🔧 Publish a Nearfire version

> Puts a signed app on GitHub. Every installed GitHub version offers it to its player within a day.

## 🎯 Purpose & scope

| Item | Value |
|---|---|
| Result | Release `v<version>` with `Nearfire-<version>.apk` |
| Who sees it | Players of the GitHub version at once, F-Droid some days later |

## 🗺️ Flow diagram

```mermaid
flowchart LR
    A[Raise the version] --> B[Tag v0.12.1]
    B --> C[GitHub: tests]
    C --> D[GitHub: build and sign]
    D --> E[Release page]
    E --> F[Game: update offer]
    B --> G[F-Droid builds it itself]
```

## 🚨 Impact & approval

| Risk | Effect |
|---|---|
| Release key or password lost | No phone can update ever again; everybody has to install anew |
| Release key stolen | Others can publish fake updates |
| App ID changed | Phones treat it as another app |

🔐 Keep two copies of the key folder outside this computer. Never put it into the repository.

## 📋 Prerequisites

| Once | How | Check |
|---|---|---|
| Release key | `nearfire-release.keystore` and `nearfire-release.password.txt` in `~/Android/keys` | Both files are there |
| Secret `NEARFIRE_KEYSTORE_BASE64` | `[Convert]::ToBase64String([IO.File]::ReadAllBytes("$HOME/Android/keys/nearfire-release.keystore")) \| gh secret set NEARFIRE_KEYSTORE_BASE64` | `gh secret list` shows it |
| Secret `NEARFIRE_KEYSTORE_PASSWORD` | `(Get-Content "$HOME/Android/keys/nearfire-release.password.txt" -Raw).Trim() \| gh secret set NEARFIRE_KEYSTORE_PASSWORD` | The same |
| Private reports | GitHub: Settings, Security, private vulnerability reporting | The link in `SECURITY.md` works |

## 🔧 Procedure

| # | Step | Result |
|---|---|---|
| 1 | Raise `config/version` in `project.godot`, and `version/name` and `version/code` in **both** presets of `export_presets.cfg` | `test_update` passes |
| 2 | Write `fastlane/metadata/android/en-US/changelogs/<code>.txt`, at most 500 characters, and a row in `CHANGELOG.md` | Players read it in the update screen |
| 3 | `pwsh tools/run_checks.ps1` | `0 failed` everywhere |
| 4 | `git fetch --tags`, `pwsh tools/build_release.ps1` (needs the internet), then try the app on a phone | `Built .../Nearfire-<version>.apk` |
| 5 | Commit, then `git tag v<version>` and `git push origin main v<version>` | The workflow "Release" starts |

The build stops before anything is published when:

| Check | Stops when |
|---|---|
| Key | The certificate is not the one in `tools/release_checks.ps1` (the same as in `games.json` of our F-Droid repo) |
| Version code | It is not higher than in the release before, it has no changelog, or the tags cannot be read |
| Output of Godot | An import or the export says `ERROR:` or ends with a bad exit code |

Without the workflow, the file of step 4 can be published by hand, but only if step 4 ended with `Built`:

```powershell
gh release create v<version> build/Nearfire-<version>.apk --notes-file fastlane/metadata/android/en-US/changelogs/<code>.txt
```

## 🧪 Verification

| Check | Expected |
|---|---|
| `gh release view v<version> --json assets` | One file `Nearfire-<version>.apk` with a `digest` |
| Older version on a phone: Settings, or wait for the menu | "Update to `<version>`" |
| Install it | Settings and name are still there |

## 🔄 Rollback

1. Run `gh release delete v<version> --cleanup-tag`. The game offers the release before it again, and only to older versions.
2. Phones that already updated cannot go back. Publish the repaired game with a **higher** version.

## 🐛 Troubleshooting

| Problem | Reason and fix |
|---|---|
| Android: "App not installed" | Signed with another key, or a debug build is installed: remove it first |
| "Invalid package" on ColorOS after an update inside the game | Seen with 0.12.0 on ColorOS 16, cause not proven; the same file installs on plain Android 16. Install it with the browser from the release page |
| The game finds no update | The tag must be `v1.2.3`, the file `Nearfire-1.2.3.apk`, and the release no draft or pre-release |
| Workflow: key or password missing | The two secrets are not set |
| "Signed with the wrong key" | Use the real release key. Never change the expected certificate to make this pass |
| "Version code ... is not higher" | Step 1 was forgotten: raise `version/code` in both presets, write its changelog, commit, delete the tag and set it again |
| "Cannot read the release tags" or "Cannot read the version code" | No connection to GitHub, or old tags: run `git fetch --tags` and try again |
| "Godot reported errors" | Repair the cause. Only a line proven harmless by a real run goes into `$HarmlessErrors` in `tools/release_checks.ps1` |

### Our own F-Droid repo

| What | Where |
|---|---|
| Address for players | https://arrashid.gitlab.io/fdroid/repo |
| Source, list of games, how to add one | https://gitlab.com/ArRashid/fdroid |
| Update | By itself once a day; at once: run the pipeline there by hand |
| Key of the repo | `fdroid-repo.keystore` beside the release key; copies are in the protected CI variables |

### Bring it to the main catalogue of F-Droid

⚠️ F-Droid asks for 6 months of public development (from 2026-12-25) or proof that the app has users.

| # | Step | Result |
|---|---|---|
| 1 | The first release is public on GitHub, with its tag | F-Droid can read the source |
| 2 | Fork https://gitlab.com/fdroid/fdroiddata, copy `docs/f-droid/io.github.arrashid.nearfire.yml` to `metadata/`, set version and `commit` to the newest release | |
| 3 | Run `fdroid lint` and `fdroid build` for the app, or let the pipeline of the merge request do it | Pipeline is green |
| 4 | Open the merge request and answer the questions of the reviewers | The game appears some days after the merge |

New versions need no more work: F-Droid sees the tags. It uses the preset "F-Droid", which has no updater, and signs with its own key.

## 📎 Related

- `architecture-nearfire-network.md`: how the updater works
- `strategy-nearfire-game-plan.md`: what comes next
