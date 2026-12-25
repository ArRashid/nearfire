# 🧩 Contributing to Nearfire

> Everybody can help: code, maps, models, sounds, tests on phones, or a clear bug report.

## 🗺️ From idea to release

```mermaid
flowchart LR
    A[Issue: say what you plan] --> B[Fork and branch]
    B --> C[Change and test]
    C --> D[Pull request]
    D --> E{Checks green and reviewed?}
    E -->|No| C
    E -->|Yes| F[Merged into main]
    F --> G[Next release]
```

Small fixes need no issue. For a new map, mode or weapon, open one first, so that nobody works for nothing.

## 📋 Before you open a pull request

| Check | How |
|---|---|
| All tests pass | `pwsh tools/run_checks.ps1` |
| Network changes work with two players | Run `godot --path . --script tools/play_session.gd -- host` and the same with `join`, together |
| Pictures of what changed | `tools/show_screens.gd` and `tools/show_royale.gd` |
| Tried on a phone, if it is about touch or speed | Name the phone in the pull request |

## 🔧 Rules for code

| Rule | Reason |
|---|---|
| Type every variable | Errors show before the game runs |
| The host decides damage, items and score | Nobody can cheat the others |
| Check everything that comes from the network | Any device on the Wi-Fi can send packets |
| Raise `NetConfig.PROTOCOL` when messages change | Old versions get a clear answer |
| No `if mode ==` outside `modes/` | A new mode cannot break the others |

How to add a map or a mode: [docs/architecture-nearfire-network.md](docs/architecture-nearfire-network.md).

## 🎨 Rules for models, pictures and sounds

| Licence | Welcome? |
|---|---|
| CC0, public domain | ✅ Best |
| CC BY, MIT, OFL | ✅ With the author's name in `assets/CREDITS.md` and in Settings, Credits |
| CC BY-SA, GPL | ⚠️ Ask in an issue first |
| Any "NC" or "ND", ripped from other games, or no licence | ❌ Never |

The look is realistic: photographed surfaces and real recordings, no cartoon and no neon.

## ⚖️ Licence of your work

By opening a pull request you agree that your code is published under GPL-3.0-or-later. Models, pictures and sounds keep the licence you name in `assets/CREDITS.md`.
