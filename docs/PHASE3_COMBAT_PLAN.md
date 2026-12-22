# VECTOR STRIKE — Character, Weapons, Combat & Training Bots Implementation Plan

## 1. Asset Provenance & Quality Standard
- **Player Character (`assets/characters/swat_operator.glb`):** Quaternius *Ultimate Modular Men Pack* (`Swat.glb`, CC0-1.0) — full rigged humanoid skeleton with tactical vest, helmet/head, gloves, boots, belt, and surface variation.
- **Enemy Bot Character (`assets/characters/bot_trooper.glb`):** Quaternius *Ultimate Modular Men Pack* (`Spacesuit.glb`, CC0-1.0) — distinct armored silhouette for instant friend-or-foe readability in DUSTYARD.
- **Animations (`assets/animations/AnimationLibrary_Godot_Standard.gltf`):** Quaternius *Universal Animation Library* (CC0-1.0) exported for Godot's standard humanoid skeleton.
- **Weapons (`assets/weapons/`):** Quaternius *Sci-Fi Modular Gun Pack* (CC0-1.0) — Assault Rifle (`AR_1.glb`), Pistol (`Pistol_1.glb`), Shotgun (`AR_5.glb` heavy scattergun chassis).
- **Audio (`assets/audio/`):** Original synthesized procedural WAV SFX (rifle, pistol, shotgun, reload, hitmarker, footstep/jump) generated cleanly for mobile without external licensing issues.

## 2. Staged Architecture

1. **Character & Animation (`scenes/player/character_visual.gd`):**
   - `AnimationTree` (`AnimationNodeStateMachine` + `BlendSpace1D` for Idle/Walk/Run + Jump/Fall/Land + Upper-body/Shot/Reload/Death states) driving the rigged `Skeleton3D` cleanly.
   - `BoneAttachment3D` on the right hand bone (`RightHand` / `DEF-hand.R`) for exact weapon attachment.
2. **Modular Weapon System (`scripts/weapons/` & `resources/weapons/`):**
   - `WeaponData` (`Resource`): `weapon_id`, `display_name`, `weapon_type` (`RIFLE`, `PISTOL`, `SHOTGUN`), `damage`, `fire_rate`, `magazine_size`, `reserve_ammo`, `reload_time`, `range`, `pellet_count`, `spread_deg`, `scene`.
   - `WeaponController`: Handles ammo tracking, fire-rate cooldown, reload timer, weapon switching (Assault Rifle / Pistol / Shotgun), pooled/lightweight muzzle flash, and 3D SFX.
3. **Combat & Server-Authoritative Damage (`scripts/combat/`):**
   - `HealthComponent`: `max_health`, `current_health`, `is_dead`, `take_damage(amount, attacker_peer_id, hit_zone)`, `respawn()`.
   - `CombatManager` / `WeaponController`: Client requests shot with origin/direction; authoritative server/host validates line-of-sight & hit raycast on `PhysicsDirectSpaceState3D` (never trusting client-submitted damage values in multiplayer), applies damage, emits hit feedback, and triggers respawn at `ArenaMap` `SpawnPoint`.
4. **Mobile Shooter Touch HUD (`scenes/ui/touch_hud.tscn`):**
   - Left virtual joystick, right look region, dedicated **FIRE**, **AIM**, **RELOAD**, **JUMP**, **SWITCH WEAPON** (`1/2/3` cycle + weapon/ammo readout), **HP bar**, **Hitmarker**, and **Pause**.
## 3. Gameplay Controls, Pause & Respawn Polish
- **Touch Isolation (`autoload/input_manager.gd`, `scenes/ui/touch_hud.tscn`):** Synthetic touch-emulated mouse events (`DEVICE_ID_EMULATION`) and Android mouse events are ignored for firing/aiming; `TopLeftGuard`, `VirtualJoystick`, and `TouchLookArea` consume all non-button touches so only the dedicated `FIRE` button fires.
- **Pause & Main Menu (`scripts/ui/touch_hud.gd`, `scenes/ui/main_menu.tscn`):** `TouchHUD` runs with `PROCESS_MODE_ALWAYS` and presents a `PauseOverlay` (`RESUME`, `RESTART MATCH`, `MAIN MENU`).
- **Training Balance & Respawn (`resources/weapons/weapon_bot_rifle.tres`, `scripts/combat/health_component.gd`):** Bots use `weapon_bot_rifle.tres` (`10` dmg, `0.75s` burst cadence with aim jitter); players receive `2.5s` respawn protection, a `DeathOverlay` countdown, and `ThirdPersonCamera.snap_to_target()` on respawn.
- **Lifecycle & Bot State Machine Fixes:**
  - `PlayerManager.unregister_player(peer_id, expected_node)` prevents outgoing scene `_exit_tree()` from erasing a newly spawned player; `SceneManager` resets `InputManager` and `PlayerManager` on `scene_changing`.
  - `ArenaMap.spawn_player()` sets spawn transform before `add_child()` and snaps `ThirdPersonCamera` `_yaw` to match the `SpawnPoint` orientation; `TouchJoystick` resets on `_exit_tree()` and `scene_changing`.
  - `BotPerception` filters out `is_bot` and dead targets and checks chest + head LOS; `BotController` runs a 7-state machine (`IDLE`, `PATROL`, `DETECT_PLAYER`, `CHASE`, `ATTACK`, `RELOAD`, `RETURN_TO_PATROL`) with `infinite_reserve` and reload watchdog recovery.
