# Nearfire

LAN arena shooter for Android, with bots. Godot 4.8, typed GDScript, mobile renderer.

| Need | File |
|---|---|
| Design, roadmap and build order | `docs/strategy-nearfire-game-plan.md` |
| Network, scenes, ports, invariants | `docs/architecture-nearfire-network.md` |
| Asset sources | `assets/CREDITS.md` |

## Structure

| Folder | Holds |
|---|---|
| `autoload/` | Settings, Sfx, Flow (changes scenes, loading screen), frame guard |
| `update/` | Looks for releases on GitHub; not in the F-Droid version |
| `network/` | Session, discovery (`Net` autoload) |
| `qr/` | QR encoder, decoder, camera, gallery and share |
| `controls/` | Touch layout: catalog, storage, button drawing, editor |
| `player/` | Fighter, player look, own sounds, camera with first-person arms, local input, bot, soldier model and its hand rig |
| `modes/` | Game modes: base rules, list, Free for All, Battle Royale with its storm |
| `maps/` | List of maps, base for houses, base for hills, Iron Valley, Dock 7, Last Village, Old Fort, Brick Street |
| `match/` | Arena, map base, referee, weapons and bag, items, doors, vehicles |
| `ui/` | Theme, loading screen, menu screens, HUD, bag, touch input |
| `website/` | The page https://arrashid.github.io/nearfire/; a push to main publishes it |
| `tests/`, `tools/` | Tests; checks and session script |

## Commands

| Task | Command |
|---|---|
| All checks | `pwsh tools/run_checks.ps1` |
| Play | `godot --path .` |
| Two devices on one PC | Run `godot --path . --script tools/play_session.gd -- host` and the same with `join`, together |
| Pictures of all screens | `godot --path . --resolution 1600x720 --script tools/show_screens.gd -- wide` |
| Pictures of Battle Royale | The same with `tools/show_royale.gd` |
| Rebuild soldiers, guns, props, sounds | `tools/blender/*.py` in Blender, `tools/build_sounds.py`, `tools/build_more_sounds.py`, `tools/build_gun_sounds.py`, `tools/build_storm_sounds.py`; then `python tools/set_imports.py` and import |
| Rebuild the hills after moving things in `maps/valley_map.gd` | `godot --headless --path . --script tools/build_valley.gd` |
| Rebuild logo, icons, start picture | `python tools/build_brand.py <Barlow-ExtraBold.ttf>`; loading picture: `godot --path . --script tools/make_key_art.gd` |
| After a map got new models or pictures | `godot --headless --path . --script tools/list_map_files.gd` |
| Signed release | `pwsh tools/build_release.ps1` |
| Install on a phone | `adb install -r build/Nearfire-<version>.apk`, always the signed release |

## Conventions

- The look is realistic (user rule): photographed surfaces, real recordings, no neon or cartoon effects.
- Look for a free CC0 download before making an asset (user rule). Record it in `assets/CREDITS.md`.
- The game was called LAN Strike until 0.11.
- The version stands in `project.godot` and in both presets of `export_presets.cfg`; `test_update` compares them.
- Type every variable. Movement in `_physics_process`; visuals and UI in `_process`.
- Colours and lighting live in `ui/ui_theme.gd` and `match/world_style.gd` only.
- New touch control: add it to `controls/control_catalog.gd`, handle its id in `LocalController.press`.
- New map: see "Add a map" in the architecture doc.
- New game mode: see "Add a game mode" in the architecture doc. No `if mode ==` outside `modes/`.
- Small, well-defined tasks go to the hub's local roles (`scout`, `worker`); check their result (user rule).
- Touch targets are at least `UiTheme.TOUCH_HEIGHT` high.

## Never do

- Never trust a player id or value sent by a client without the checks in `net.gd`.
- Never put RPCs on scene nodes.
- Never let clients decide damage, items or score.
- Never export without `assets/soldiers/LICENSE.txt`: the MIT licence of the soldiers demands it.
- Never export without `assets/fonts/OFL.txt`: the licence of the letters demands it.
- Never add the feature `updater` or the permission to install apps to the preset "F-Droid".
- Never change the app id or the release key: phones refuse updates after that.
- Never add an asset that forbids commercial use or changes: F-Droid marks such apps.
- Never give anybody a debug build: it has another key, and the phone then refuses every release.
- Never publish an app that did not come from `tools/build_release.ps1`: Godot alone gives two providers one address.
- Never commit signing keys or `export_credentials.cfg`.
- Never trust exit code 0 from Godot alone: `ERROR:` in the output is a failure.
