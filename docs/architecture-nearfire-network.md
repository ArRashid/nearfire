---
title: architecture-nearfire-network
status: active
author: Game Team
lastupdate: 2026-12-25
reviewby: 2027-12-24
system: Nearfire
tags: [architecture, network, enet, godot, lan]
related: [strategy-nearfire-game-plan]
---

# 🗺️ Nearfire network and scenes

> How devices find each other, join and share a match. Read before changing anything in `network/`.

## 🎯 In one line

One device hosts over ENet (UDP); clients talk only to the host, and only the host changes the roster.

## 🗺️ Diagram

```mermaid
flowchart LR
    UI[ui screens] --> Flow[autoload Flow]
    Flow --> Net[autoload Net]
    Flow --> Responder[LanResponder]
    Join[Join screen] --> Scanner[LanScanner]
    Scanner -- UDP 24571 --> Responder
    Net -- ENet UDP 24570 --> Host[Net on the host]
    Net -- signals --> Arena[Arena]
    Arena --> Fighter[Fighter: local, bot or remote]
    Fighter -- publish_state --> Net
```

## 🧩 Components

| File | Job |
|---|---|
| `network/net.gd` | Session, roster, match start, snapshots. Knows no scenes |
| `network/lan_scanner.gd` | Finds hosts |
| `network/wifi_link.gd` | Android: ties the session to the Wi-Fi and keeps it awake |
| `network/lan_responder.gd` | Answers scanners while hosting |
| `network/join_link.gd` | Text inside the QR code; strict parser |
| `qr/qr_encoder.gd`, `qr_decoder.gd`, `qr_layout.gd` | QR codes in plain GDScript, versions 1 to 6, level M |
| `qr/qr_camera.gd` | Live camera view; decodes on a worker thread |
| `qr/qr_device.gd` | Gallery picker and Android share sheet, no plugin |
| `ui/invite_card.gd`, `ui/screen_scan.gd` | Host's QR card; scan screen |
| `network/net_config.gd` | Ports, limits, validation |
| `autoload/flow.gd` | Scene changes; opens and closes the responder |
| `match/arena.gd` | Spawns fighters, applies snapshots |
| `player/fighter.gd` | Movement for every kind of character |
| `match/referee.gd` | Host only: shots, damage, pickups, respawn, match end |
| `modes/game_mode.gd` | Rules of a match; base for every mode |
| `modes/game_modes.gd` | List of modes players can choose |
| `modes/free_for_all.gd` | First to 20 eliminations |
| `modes/battle_royale.gd` | One life; host picks each next circle, all devices compute the edge from the match time |
| `modes/air_drop.gd`, `modes/drop_land.gd`, `modes/drop_view.gd` | Plane, parachute, the landing and the view |
| `modes/team_mode.gd` | Teams: changing sides, points, colors |
| `modes/team_deathmatch.gd` | Teams, first to the limit of eliminations |
| `modes/domination.gd` | Teams, free points taken over and held |
| `modes/arms_race.gd` | Teams, guns climb in steps |
| `modes/bomb_mode.gd`, `bomb_host.gd`, `bomb_bots.gd`, `bomb_thing.gd`, `bomb_view.gd` | Teams, plant the bomb or stop it |
| `modes/point_flag.gd` | Free points: badge, colour, state |
| `modes/storm.gd` | Storm: when and where its parts show, fog, sun, sound; looks only |
| `modes/storm_parts.gd` | Shaders and meshes of the storm: front, clouds, rain, dust, lightning |
| `match/arena_map.gd` | Base of every map: start places, pads, doors, path grid |
| `maps/game_maps.gd` | List of maps, and which mode they do not fit |
| `maps/house_map.gd` | Base of maps with houses to walk through, drawn as text plans |
| `maps/hill_map.gd`, `terrain_shape.gd`, `terrain_style.gd` | Base of maps with hills: heights, collision and drawing from one file |
| `maps/valley_map.gd`, `valley_shape.res` | Iron Valley; its heights are baked by `tools/build_valley.gd` |
| `maps/dock_map.gd`, `village_map.gd`, `fort_map.gd`, `street_map.gd` | The maps |
| `player/player_look.gd` | Soldier, uniform, weapon paint and colour as four numbers; checks numbers from outside |
| `player/own_sounds.gd` | What only this player hears: heart, breath, gear, hit marks, radio, echo of rooms |
| `autoload/frame_guard.gd` | Lowers the 3D resolution while the device is too slow |
| `ui/status_panel.gd`, `compass.gd`, `vitals.gd`, `kill_feed.gd`, `score_panel.gd` | Parts of the match display; `ui/combat_hud.gd` places them |
| `player/soldier_model.gd` | One of eight soldiers; legs follow the movement, the upper body the view; far and hidden ones move less often |
| `player/soldier_rig.gd` | Puts both hands on the weapon or the wheel; reloading and throwing |
| `player/soldier_moves.gd`, `soldier_feet.gd` | Blend of recorded moves for every direction; feet stay where they stand, also on slopes |
| `player/player_camera.gd` | Third and first person; own arms, weight and sway of the weapon, looking through a scope |
| `match/world_style.gd` | Surfaces, sky, light, leaves; joins blocks into few meshes |
| `ui/scope_view.gd`, `ui/hit_marks.gd` | Lens and reticles; hit cross, damage numbers, where shots come from |
| `match/effects.gd`, `effect_parts.gd` | Flash, blood, wounds, dust, sparks, bullet holes, cases; reused parts; sound arrives later and duller from far away |
| `ui/zone_map.gd` | Small map: houses, shots, circles |
| `match/messages.gd` | Layout of actions and events |
| `match/weapon.gd` | Weapon table; mounts the scope on the model |
| `match/hit_zone.gd` | Body part hit by a shot, and its share of the damage |
| `match/weapon_state.gd` | Weapons, ammo, attachments and bag; runs on the host and on the player's device |
| `match/item.gd`, `loot_item.gd`, `pickup_pad.gd` | Item list; things on the ground |
| `match/door.gd`, `vehicle.gd` | Doors; jeep that follows its driver |
| `player/local_controller.gd` | Every button, key and tilt; aiming, recoil, instant shot feedback |
| `ui/touch_controls.gd` | Gives each finger to the joystick, a button or the view |
| `controls/control_catalog.gd`, `control_layout.gd`, `control_item.gd` | Touch controls, presets, positions |
| `controls/control_store.gd` | Three saved layouts, import and export (`user://settings_controls.json`) |
| `controls/layout_editor.gd`, `editor_canvas.gd`, `control_inspector.gd`, `editor_history.gd` | Customize controls |
| `player/bot_levels.gd` | How good each bot level is |
| `player/bot_brain.gd` | Bot AI, host only; paths come from the grid in `match/arena_map.gd` |

## 🔄 Key flows

```mermaid
sequenceDiagram
    participant C as Client
    participant H as Host
    C->>H: discovery query (broadcast and every /24 address)
    H-->>C: name, players, open, protocol, mode
    C->>H: connect, _register(protocol, name, look)
    H-->>C: roster, mode, map and length, or rejection reason
    C->>H: ready
    H->>C: load match
    C->>H: loaded
    H->>C: begin (when everyone loaded; 60 s limit)
    loop 30 times a second
        H->>C: snapshot of all fighters
    end
    loop every physics frame
        C->>H: own state
    end
```

Joining by QR code skips the search:

```mermaid
flowchart LR
    Lobby[Host lobby] --> Card[QR card]
    Card -- shown on screen --> Camera[Camera]
    Card -- Share QR --> App[Any app] --> Gallery[Gallery picture]
    Camera --> Decoder[QrDecoder]
    Gallery --> Decoder
    Decoder --> Link[JoinLink.parse] --> Join[Net.join_any]
```

Flash and sound of a shot appear at once on the shooter's device. Only the host decides what it hit,
so blood, marks and tracers wait for its answer:

```mermaid
sequenceDiagram
    participant S as Shooter
    participant R as Referee on the host
    participant A as All devices
    S->>R: FIRE weapon, origin, direction, last snapshot tick
    R->>R: check alive, weapon, ammo, rate, origin, walls
    R->>R: test hits where the shooter saw the others (0.4 s at most)
    R->>A: SHOT, HEALTH, DIED
    R->>A: SPAWN after 3 s, if the mode has respawns
```

Items work the same way for a tap in the match and a drag in the bag:

```mermaid
sequenceDiagram
    participant P as Player
    participant R as Referee on the host
    participant A as All devices
    P->>R: PICK, ARRANGE, USE_SLOT, HEAL, DOOR or VEHICLE
    R->>R: check distance, room in the bag, free vehicle
    R->>P: BAG with the whole inventory
    R->>A: WEAPON, LOOT, DOOR, VEHICLE
```

How a soldier is drawn on every device, without sending animation over the network:

```mermaid
flowchart LR
    Move[Velocity, stance, view] --> Tree[AnimationTree: motion capture for the legs]
    Tree --> Torso[SoldierModel: torso and head turn to the view]
    Torso --> Rig[SoldierRig: both hands reach the weapon]
```

### Add a game mode

```mermaid
flowchart LR
    Pick[Host picks a mode] --> Net[Net.mode_id] -- with the roster --> Copy[Each device: GameModes.create]
    Copy --> Referee[Referee: tick, is_over, are_enemies]
    Copy --> Screens[HUD, result, menus: status, news_line, ranking, description]
    Referee -- tell --> Told[on_told on every device]
```

| Step | Do |
|---|---|
| 1 | Add `modes/<name>.gd`, extending `GameMode`; override only what differs |
| 2 | List it in `GameModes._modes` with a permanent id; the menus then show the choice |
| 3 | Add its rules to `tests/test_modes.gd` |

| Need | Use |
|---|---|
| No respawn, other times | `respawns`, `respawn_time`, `match_time`, `pad_time` |
| Length the host chose | `set_minutes()`; adapt what depends on it |
| Hiding matters | `reveals_others = false`: no names, no shots on the small map |
| Teams | `are_enemies()`; damage, bots and aim help follow it |
| When it ends, who wins | `is_over()`, `ranking()`; `ScoreBoard.fallen` has the order of elimination |
| Danger zone or other events | `tick()` on the host, `referee.hurt(id, 0, amount, -1)`, `referee.tell()` to `on_told()` |
| Map offered first | `home_map` |
| Other start weapons | `equip()` |
| Things to look at | `set_up()` on every device |
| Bots that avoid places | `is_danger()`, `refuge()` |
| Bots that aim worse, retreat and heal | `bots_careful` |
| Bot pace | `bot_sight()`, `bot_roam()`, `bot_rest()` |

`modes/battle_royale.gd` uses all of these; `tests/last_one_standing.gd` is a minimal example.

### Add a map

| Step | Do |
|---|---|
| 1 | Add `maps/<name>.gd`, extending `ArenaMap`, or `HouseMap` for houses to enter |
| 2 | In `_init`: `half`, `pads`, `bot_pads`, `mood`, `air`; above 24 m also `circles` (storm), `view_distance`, `far_haze`, `bot_reach`, `bot_notice`, `patch`, `places` |
| 3 | In `_build`: ground, `_add_bounds`, things with `_stack`, houses with `_build_house`, eight `spawns` |
| 4 | List it in `GameMaps._maps` with a permanent id and the modes it does not fit |
| 5 | Hills: extend `HillMap`, never assume y = 0: `soil_at()` is the bare ground, `floor_at()` what one stands on (bridges too); collision layer 4 stops people but not shots; after moving anything in `valley_map.gd` run `godot --headless --path . --script tools/build_valley.gd` |
| 6 | `test_game` and `test_terrain` then checks that nothing stands on a pad and that bots reach every pad |

Parts of a building set are named `file#Part`, for example `fort#Gate`; `@` behind it makes a group of its own.

## 📚 Interfaces & config

| Item | Value |
|---|---|
| Game port | UDP 24570 |
| Discovery port | UDP 24571 |
| QR text | `nearfire://join/<protocol>/<port>/<ip>,<ip>`; at most 3 private addresses |
| State layout | `x, y, z, yaw, pitch, grounded, posture` (7 floats); posture is the stance, +4 aiming, +8 driving |
| Player row | `id, name, slot, ready, look`; look is `soldier, uniform, weapon paint, colour` |
| Player ids | Host 1, clients above 1, bots below 0 |
| Android permissions | `INTERNET`, `ACCESS_NETWORK_STATE`, `ACCESS_WIFI_STATE`, `CAMERA` (asked on first scan), `VIBRATE`, `WAKE_LOCK` (keeps the Wi-Fi awake); only the GitHub version also has `REQUEST_INSTALL_PACKAGES` |
| Updates | `https://api.github.com/repos/<ReleaseInfo.REPOSITORY>/releases/latest`, at most once a day, file `Nearfire-<version>.apk` with its SHA-256 |

### Loading a match

```mermaid
sequenceDiagram
    Net->>Flow: match_loading
    Flow->>LoadingScreen: open(mode, map)
    Flow->>Flow: free the old scene, read MapFiles in the background
    Flow->>Arena: change scene, the map is built
    Arena->>Net: notify_loaded
    Net->>Flow: match_started, when everybody is ready
    Flow->>LoadingScreen: close after 8 frames
```

`Flow.quick` skips the screen; it is on in headless tests.

### Updating the app

```mermaid
stateDiagram-v2
    [*] --> CHECKING: once a day or by hand
    CHECKING --> CURRENT
    CHECKING --> AVAILABLE: newer release
    AVAILABLE --> DOWNLOADING: player taps Download
    DOWNLOADING --> TESTING
    TESTING --> READY: size and SHA-256 fit
    TESTING --> FAILED
    READY --> [*]: Android asks and installs
```

A downloaded file stays in `user://update` until its version is installed: Android reads it late, and may restart the game before that.

### A device goes silent

A call, another app or a gap in the Wi-Fi stops one device for a while.

| Silent for | What happens |
|---|---|
| 1 s | "Weak connection..." |
| 3 s (`Arena.SILENCE`) | "Waiting for the host...", own player stands still |
| It comes back | Positions at once; the snapshot tells the number of the newest event, and the client asks for what it missed (`_confirm_events`), sent on the other lane because ENet repeats old messages too rarely; `CLOCK` sets the match time |
| 60 s (`NetConfig.PATIENCE`) | Out of the match. Both sides count for themselves |

## ⚖️ Trade-offs & constraints

| Limit | Effect |
|---|---|
| Own device picks the spot when leaving a jeep | The host checks only the distance |
| Control layout format 2 | Older games refuse layouts exported from this one |
| App of a player is killed | Their soldier stands still for 60 s before it goes |
| Host leaves | Match ends for everyone; no host migration |
| Guest Wi-Fi with client isolation | Devices cannot connect; use a phone hotspot |
| Networks larger than /24 | Search may miss the host; join by IP |
| Movement reported by clients | The host refuses jumps faster than 14 m/s; smaller cheats are possible, acceptable among friends |
| Body parts follow the stance, not the animation | A raised arm or a leg in mid-step is not hit separately |
| Stance is not rewound for hit tests | Somebody who ducks within the last 0.1 s counts as ducked |
| QR holds the address of the moment | An old shared picture stops working when the host's IP changes |
| Only level M codes are read | Codes from other apps are ignored |
| One floor per place | Bot paths use a 2D grid with heights; upper floors would need a navigation mesh |
| Android target above 36 | Newer Android versions restrict local network access; check permissions before raising it |

## ❌ Invariants

| Rule | Reason |
|---|---|
| Bump `PROTOCOL` when an RPC or the state layout changes | Old versions get a clear message instead of errors |
| Host takes the player id from the sender, never from the packet | Nobody can control another player |
| A finger keeps what it first touched until it is lifted | Moving, turning and shooting never disturb each other |
| Events are numbered; the client takes only the next one | A repeat never counts twice |
| Keep RPCs in `net.gd` | It exists on all devices at all times; scene nodes do not |
| Only `Referee` changes health, items, ammo that counts, or score | All devices show the same match |
| A scanned code may only lead to a private address | A stranger's code cannot connect players to the internet |
| Rules that differ between modes live in `modes/` only | A new mode cannot break the others |
| The F-Droid version never looks for updates itself | F-Droid does it, and its rules forbid a silent check |
| Validate everything from the network | Any device on the Wi-Fi can send packets |

## 📎 Related

- `strategy-nearfire-game-plan.md`: roadmap
