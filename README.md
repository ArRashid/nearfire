<p align="center"><img src="fastlane/metadata/android/en-US/images/featureGraphic.png" alt="Nearfire: no internet, no mercy" width="820"></p>

# Nearfire: offline LAN multiplayer shooter for Android

> Free, open source FPS and third person shooter for friends on the same Wi-Fi or hotspot. Battle Royale, bots, no internet, no ads. Made with Godot 4. **[Website](https://arrashid.github.io/nearfire/)** · **[Download the APK](https://github.com/ArRashid/nearfire/releases/latest)**

| Menu | Match | Loading |
|---|---|---|
| ![Main menu with a soldier in front of a train](fastlane/metadata/android/en-US/images/phoneScreenshots/1.jpg) | ![Battle Royale match in Iron Valley with touch buttons](fastlane/metadata/android/en-US/images/phoneScreenshots/2.jpg) | ![Loading screen of Iron Valley](fastlane/metadata/android/en-US/images/phoneScreenshots/3.jpg) |

## ⚡ Get it

| Source | Updates | Needs |
|---|---|---|
| [GitHub releases](https://github.com/ArRashid/nearfire/releases/latest) | The game tells you and installs after you agree | Android 7 or newer, 64 bit |
| [Our repo for the F-Droid app](https://arrashid.gitlab.io/fdroid/repo?fingerprint=42C225A5E328D3C0A3BC96B7F3B6A9546F1EDDA52587545A4E62D2B981C6D92C) | The F-Droid app updates it, within about a day | The same, and the F-Droid app |
| Main catalogue of F-Droid | Planned | The same |

The first two are the same file, so you can change between them freely. ⚠️ The main catalogue will use its own key: to change to it, remove the game first. All can play together if the versions fit.

## 🎯 What is in it

| Part | Content |
|---|---|
| Players | Up to 8, people and bots |
| Modes | Free for All, Battle Royale with a storm |
| Maps | Iron Valley, Dock 7, Last Village, Old Fort, Brick Street |
| Joining | Scan a QR code, search the Wi-Fi, or type the address |
| Controls | Every touch button can be moved and resized; gyroscope |

## 🔧 Run it from source

| Step | Command | Result |
|---|---|---|
| 1. Get [Godot 4.8](https://godotengine.org/download) | `godot --version` | `4.8.stable` |
| 2. Import | `godot --headless --path . --import` | Takes some minutes the first time |
| 3. Play | `godot --path .` | The menu opens |
| 4. Test | `pwsh tools/run_checks.ps1` | `0 failed` in every line |

## 🧩 Help to make it better

| You want to | Read |
|---|---|
| Report a bug or an idea | [Issues](https://github.com/ArRashid/nearfire/issues) |
| Change code, maps or sounds | [CONTRIBUTING.md](CONTRIBUTING.md) |
| Understand how it works | [docs/architecture-nearfire-network.md](docs/architecture-nearfire-network.md) |
| See the plan | [docs/strategy-nearfire-game-plan.md](docs/strategy-nearfire-game-plan.md) |
| Publish a version | [docs/runbook-nearfire-release.md](docs/runbook-nearfire-release.md) |
| Report a security problem | [SECURITY.md](SECURITY.md) |

## ⚖️ Licence

| Part | Licence |
|---|---|
| Code | [GPL-3.0-or-later](LICENSE) |
| Models, pictures, sounds, letters | CC0, CC BY, MIT and OFL: [assets/CREDITS.md](assets/CREDITS.md) |
