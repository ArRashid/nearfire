---
title: strategy-nearfire-game-plan
status: active
author: Game Team
lastupdate: 2026-12-25
reviewby: 2027-12-24
system: Nearfire
tags: [strategy, game-design, roadmap, android, lan]
related: [architecture-nearfire-network]
---

# 🎯 Nearfire game plan

> What the game is, what has been built and what comes next. No server, account or internet is needed.

## 🎯 Objective

| Topic | Decision |
|---|---|
| Game | Arena shooter for 2 to 8 players on one Wi-Fi or phone hotspot |
| Solo | Same matches against 1 to 7 bots |
| View | First or third person, switchable at any time |
| Look | Realistic military: photographed surfaces, scanned models, motion capture |
| Platform | Android 7+ (arm64), landscape or portrait; also runs on Windows for testing |
| Assets | Free CC0 downloads first; make our own only when nothing fits |

## 📋 Current state

| Milestone | Content | State |
|---|---|---|
| M1 | Menu, settings, LAN search, lobby, match start, movement, both cameras, touch controls | ✅ Built |
| M2 | Shooting, four weapons, health, pickups, respawn, score, match end | ✅ Built |
| M3 | Bot AI with five levels | ✅ Built |
| M3.5 | Join by QR code: camera, gallery and share | ✅ Built; camera and share not yet tried on a phone |
| M3.6 | Customizable touch controls, portrait mode | ✅ Built; not yet tried on a phone |
| M3.7 | Stances, sprint, aim and scope, headshots, recoil, bag and attachments, grenades, healing, doors, barrels, vehicles, gyroscope | ✅ Built; not yet tried on a phone |
| M3.8 | Game mode framework; Free for All is the first mode | ✅ Built |
| M3.9 | Battle Royale: village with rooms, storm, new people and guns | ✅ Built; not yet tried on a phone |
| M3.10 | Player customization, map choice with Old Fort and Brick Street, new match display, more sounds and moves, performance | ✅ Built; not yet tried on a phone |
| M3.11 | Iron Valley with hills and a railway, new scopes and sights, clear hits, new soldier moves, better models | ✅ Built; not yet tried on a phone |
| M4 | Team modes (Team Deathmatch, Domination, Arms Race, Bomb), music, release build | Team modes built; music and release build left |

## ⚖️ Options considered

| Choice | Picked | Rejected | Why |
|---|---|---|---|
| Engine | Godot 4.8 | Unity, Unreal | Already installed with Android tools; small APK; free |
| Style | Realistic military (since 0.8.0) | Low-poly | Low-poly looked like a cartoon; free scanned models and motion capture exist. Needs a stronger phone |
| Topology | One phone hosts | Dedicated server | Nothing to install or pay for |
| Discovery | Ask every address in the /24 | Broadcast only | Many phones and routers drop broadcast |
| Movement | Each phone moves its own player | Host simulates all | No input delay; cheating is a small risk among friends |
| Damage | Host decides | Shooter decides | One referee, so everybody sees the same score |

## ✅ Chosen approach

### M2 weapons

Values live in `match/weapon.gd`; tune them by playing. Players have 100 health; in Free for All they respawn after 3 s.

| Weapon | Model | Fires | Damage | Head | Shots/s | Magazine | Reload | Range | Hip / aimed spread |
|---|---|---|---|---|---|---|---|---|---|
| Rifle (at start in Free for All) | `rifle` | While held | 14 | x2 | 6 | 30 | 1.6 s | 120 m | 0.8° / 0.2° |
| Pistol (always carried, endless ammo) | `pistol` | Per tap | 15 | x2 | 5 | 12 | 1.1 s | 60 m | 0.6° / 0.2° |
| Shotgun | `shotgun` | Per tap | 8 x 8 | x1.3 | 1.1 | 6 | 2.2 s | 35 m | 3.5° / 2.8° |
| Sniper | `sniper` | Per tap | 60 | x2 | 0.8 | 5 | 2.4 s | 160 m | 2.5° / 0.05° |

| Attachment | Effect |
|---|---|
| 2x scope | Lens with a red ring, 2.5x |
| 4x scope | Lens with a red arrow, 4x; on the sniper 8x |
| Muzzle brake | 35% less recoil |
| Grip | 25% less spread |
| Long magazine | 50% more rounds |

| Body part hit | Damage | Rifle | Pistol | Shotgun, all pellets | Sniper |
|---|---|---|---|---|---|
| Head | See "Head" above | 28 | 30 | 83 | 120 |
| Chest | 100% | 14 | 15 | 64 | 60 |
| Stomach | 85% | 12 | 13 | 54 | 51 |
| Arm | 60% | 8 | 9 | 38 | 36 |
| Leg | 50% | 7 | 8 | 32 | 30 |

| Aim button | What happens |
|---|---|
| Gun without a scope | Looks over the iron sights, 1.5x |
| Gun with a scope, or the sniper (4x) | Gun rises to the eye in 0.16 s, then the lens fills the view |
| Aim wanders | Standing most, crouching x0.55, lying x0.25, walking more; the shot goes where the reticle is |
| Hold breath (button, or Shift) | Nearly still for 4 s, then 6 s until the breath is full again |

| Rule | Value |
|---|---|
| Hit test | Instant ray from the camera, then from the muzzle, so cover works in third person |
| Aim help on touch | Slower turning when the crosshair is over an enemy |
| Distance | Less damage beyond half range, except the sniper |
| Spread | Crouching x0.8, lying x0.6, running up to x1.7, in the air x1.8; the crosshair shows it |
| Speed | Run 4.7 m/s; sprint x1.4, sideways x0.88, backwards x0.75, half speed just after landing; aiming x0.6, crouched x0.5, lying x0.25 |
| Healing | Medkit +50 after 2.5 s; firing or switching stops it |
| Grenades | 2 per life, 2 s fuse, 5.5 m; barrels explode the same way |
| Pickups on Dock 7 | Sniper in the middle, two Shotguns, two health pads (+50), attachments, ammo, medkits, grenades; back after 12 s |
| Dropped things | Weapon and ammo of the eliminated; gone after 40 s |
| Match end | Set by the mode; Free for All: 20 eliminations or 8 minutes; the host can choose 5 to 30 minutes, with 2.5 eliminations a minute |
| Protection | 1.5 s after respawn, ends on first shot |

### Game modes

| Mode | State | Still needed |
|---|---|---|
| Free for All | ✅ Built | - |
| Battle Royale | ✅ Built | Trying with people; more than 8 players if wanted |
| Team Deathmatch | ✅ Built | - |
| Domination | ✅ Built | - |
| Arms Race | ✅ Built | - |
| Bomb | ✅ Built | - |

### Maps

| Map | Size | Free for All | Battle Royale | Character |
|---|---|---|---|---|
| Iron Valley | 160 m | - | ✅ first choice | Hills, village, station with freight train, fort, works, farm, quarry, four jeeps |
| Dock 7 | 40 m | ✅ | too small | Container yard, two jeeps |
| Old Fort | 46 m | ✅ | ✅ | Desert fortress, walled square, huts |
| Brick Street | 48 m | ✅ | ✅ | Crossroads, two factory halls, two jeeps |
| Last Village | 44 m | ✅ | ✅ | Five houses with rooms |

### Battle Royale

One life, 8 fighters at most, pistol at the start, weapons in the houses. Last one alive wins.
Nobody can be hurt in the first 15 s. It is played on Iron Valley; the smaller maps can be chosen too. The table is for the small maps, the valley has its own radii.

| Circle | Waits | Closes in | Radius after | Storm damage per second |
|---|---|---|---|---|
| 1 | 120 s | 45 s | 17 m | 2 |
| 2 | 90 s | 40 s | 11 m | 4 |
| 3 | 75 s | 40 s | 6.5 m | 6 |
| 4 | 60 s | 40 s | 3 m | 9 |
| 5 | 45 s | 45 s | 0 m | 14 |

The circles add up to 10 minutes; another length stretches or shrinks them. Names and shots of others are not shown. Bot-only matches on Iron Valley ended after 217 to 362 s (16 simulated); the storm got to stage 3 of 5.

### Modes built

| Mode | Built in | Notes |
|---|---|---|
| Team Deathmatch | `test_teams` | Two sides, own ends, first to the limit |
| Domination | `test_teams` | Free points in the middle; holding scores |
| Arms Race | `test_arms_race` | Guns climb per step; later steps need more eliminations |
| Bomb | `test_bomb` | Plant or stop it; sides change with time |

### M3 bots

```mermaid
stateDiagram-v2
    [*] --> Patrol
    Patrol --> Chase: sees enemy
    Patrol --> Search: takes damage
    Chase --> Attack: in range and in view
    Attack --> Chase: enemy leaves view
    Attack --> Retreat: health below 30
    Chase --> Search: lost for 3 s
    Search --> Patrol: nothing for 6 s
    Retreat --> Patrol: safe for 4 s
```

| Level | Reaction | Aim error | Fire bursts | Hears shots | Extra |
|---|---|---|---|---|---|
| Beginner | 1.2 s | 9° | 1 shot | - | Hardly moves in a fight |
| Easy | 0.9 s | 7° | 2 shots | 12 m | - |
| Normal | 0.5 s | 3.5° | 4 shots | 22 m | Some grenades |
| Hard | 0.25 s | 1.5° | 6 shots | 34 m | Cover, healing, guesses the way, weak enemies first |
| Expert | 0.15 s | 0.8° | 8 shots | 48 m | The same, more often at the head |

Mixed gives every bot another level. The values are in `player/bot_levels.gd`.

Checked in simulation for 0.13.0, 3 bots on Dock 7 for 120 s: Beginner 4, Easy 10, Normal 23, Hard 30, Expert 39 eliminations.
Bots run only on the host and use the same `Fighter` controls as people, so they cannot cheat.

## 🔧 Implementation & ownership

| # | Task | Done when |
|---|---|---|
| 1 | Try on two real phones: joining, touch layout, gyroscope direction, vibration, portrait | Everything works by hand |
| 2 | Tune weapons, touch aim and bot levels with real players | Easy loses to a new player; Hard does not |
| 3 | Team modes (Team Deathmatch, Domination, Arms Race, Bomb) | Rules covered in `test_teams`, `test_arms_race` and `test_bomb`; same result on all devices |
| 4 | Music and performance pass | 60 fps on a mid-range phone |
| 5 | Release key, store icon, signed build | Installs without the debug key |

## 🧪 Validation/review cadence

| When | Check |
|---|---|
| Every change | `pwsh tools/run_checks.ps1` |
| Every network change | Two copies with `tools/play_session.gd` |
| End of each milestone | Two or more real phones, 10 minute match |

## 📎 Related

- `architecture-nearfire-network.md`: how the network and scenes work
- `../assets/CREDITS.md`: asset sources
