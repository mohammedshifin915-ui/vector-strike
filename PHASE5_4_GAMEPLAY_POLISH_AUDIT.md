# VECTOR STRIKE — Phase 5.4 Gameplay Polish Audit

**Audit Date:** 2026-12-23  
**Branch:** `main`  
**Latest Commit:** `abbb63d39e83a6288c30cecd5e6e8c4b9da28e45` (synced with `origin/main`; untracked local scratch artifacts `git`, `main`, `*.uid` present)  
**Scope:** Audit only — no implementation started.

---

## 1. Existing Implementation & Status of Phase 5.4 Gameplay Polish Items

| # | Feature | Current State | What Exists | What Is Incomplete / Missing |
|---|---|---|---|---|
| 1 | **Weapon Recoil** | **Missing** | `WeaponData` (`scripts/weapons/weapon_data.gd`) has `spread_deg`, `fire_rate`, `damage`, `pellet_count`; `ThirdPersonCamera` has `_pitch`, `_yaw`. | No recoil properties on `WeaponData` (`recoil_pitch`, `recoil_yaw`, `recoil_recovery`), no camera kick or recovery in `ThirdPersonCamera`, no visual weapon kickback on `weapon_socket`. |
| 2 | **Hit Feedback** | **Partial** | `TouchHUD._on_shot_fired(hit_actor)` shows a brief `0.14s` `"X"` `Hitmarker` label, adds `+10` local score, and plays `sfx_hitmarker.wav`. | No damage direction / incoming-hit screen vignette or indicator when the player takes damage; no distinction between body hit vs kill hit; no floating/visual impact spark at hit position (`CombatResolver` returns hit `position` but `WeaponController` discards it). |
| 3 | **Firing Animations** | **Partial** | `CharacterVisual` (`scripts/player/character_visual.gd`) uses an `AnimationNodeBlendTree` with `ShootOneShot` (`Pistol_Shoot`) and `AimBlend` (`Pistol_Aim_Neutral`) filtered to `UPPER_BODY_BONES`. | `ShootOneShot` always plays `Pistol_Shoot` regardless of weapon type (`ASSAULT_RIFLE`, `PISTOL`, `SHOTGUN`), and `WeaponController` has no procedural bolt/slide/kickback or muzzle-flash light/scale variation per weapon. |
| 4 | **Bot Difficulty Balancing** | **Partial** | `BotConfig` defines `Difficulty { EASY, MEDIUM, HARD }`, `patrol_speed_scale`, `detection_range`, `reaction_interval`, `retreat_health_ratio`; `weapon_bot_rifle.tres` exists (`damage=10`, `fire_rate=3.0`, `spread_deg=4.5`). | `ArenaMap._spawn_offline_bots()` spawns 12 bots without assigning varied `BotConfig` difficulty presets or exposing difficulty selection in `ConfigManager` / menus; `BotController` does not scale aim spread/reaction/burst cadence by `BotConfig.difficulty`. |
| 5 | **Kill Effects** | **Missing** | `HealthComponent.died(victim_id, attacker_id)` fires and `CharacterVisual.play_death()` plays `Death01`. | No kill-feed / elimination banner on HUD, no distinct kill confirmation marker/SFX, and no lightweight pooled 3D elimination burst/particle effect. |
| 6 | **Hit Markers** | **Partial** | `TouchHUD` has `Root/Crosshair/Hitmarker` (`Label` `"X"`, `Color(1, 0.35, 0.25)`) shown for `0.14s` on `shot_fired(true)`. | Text `"X"` label rather than crisp cross-tick hitmarker graphics, no scale/fade animation, and no distinct red/gold kill-confirm hitmarker state. |
| 7 | **Better Sound Effects** | **Partial** | `AudioManager` provides 8x 2D + 12x 3D pooled players; `assets/audio/` has `sfx_rifle.wav`, `sfx_pistol.wav`, `sfx_shotgun.wav`, `sfx_reload.wav`, `sfx_hitmarker.wav`. | Missing SFX for: kill confirm, incoming hit/damage impact, bullet-surface impact, footstep/landing, medkit start/complete, and UI click/match end; `AudioManager.play_sfx_3d()` lacks pitch randomization so rapid fire sounds robotic. |
| 8 | **Match-End Scoreboard** | **Missing** | `MatchManager` (`scripts/game_modes/match_manager.gd`) has `scores: Dictionary` and `POST_MATCH` phase, but is only in `arena_prototype.tscn` (not in `dustyard.tscn` or `ArenaMap`). | No kill/death/score tracking wired to `HealthComponent.died` in `ArenaMap`, no authoritative match-end trigger or RPC sync for scores, and no `ScoreboardOverlay` UI in `TouchHUD` with Play Again / Main Menu. |

---

## 2. Preservation Verification (Existing Systems Intact)

- **Phase 5.5 (Medkit + Green DUSTYARD):** `MedkitButton`, `MedkitCountLabel`, `HealingOverlay`, `HudLayoutManager` `"medkit"` entry, `HealthComponent.heal()`, server-authoritative Medkit RPCs, green `tex_desert_sand_*` / `tex_desert_grass.png`, and `DustyardArtDressing` 240-tuft `MultiMeshInstance3D` (disabled on dedicated servers) are all intact and passing `phase5_5_medkit_green_test.tscn`.
- **Phase 5.4.1–5.4.4 Controls & Animation:** `FireJoystick`, `TouchJoystick`, `TouchLookArea`, `HudLayoutManager` saved layouts, `CharacterVisual` `Spine` reset + crouch/prone bone poses, `ThirdPersonCamera.apply_aim_assist()`, red crosshair enemy detection, and server-side LOS validation are all intact.
- **DUSTYARD Map:** 180×150 arena, 5 zones, 12 spawn points, `PerimeterBounds` 8m walls, `NavigationRegion3D`, and `DustyardArtDressing` LOD/MultiMesh batching are intact.
- **LAN Multiplayer & Supabase:** ENet authoritative server/client lifecycle, `NetworkManager`, and `SupabaseClient` (publishable key only, no `service_role` in client) are intact.

---

## 3. Bugs & Technical Risks Identified

1. **Scoreboard Authority Risk:** `TouchHUD._score` currently increments locally on `shot_fired(true)` (`+10` per hit, not per kill) and is not synced across peers. Kill/death/score tracking must be driven authoritatively on the server/host via `HealthComponent.died(victim_id, attacker_id)` and broadcast via RPC.
2. **Audio Pool Starvation on Mobile:** With 12 bots + players firing simultaneously, 12 `AudioStreamPlayer3D` nodes can saturate if distance culling or priority isn't checked (`play_sfx_3d` should skip sounds beyond `max_distance` from the active camera).
3. **Recoil vs Aim Assist Conflict:** Camera recoil kick must apply to `ThirdPersonCamera` pitch/yaw *additively* without fighting `apply_aim_assist()` or locking player drag input.
4. **Dedicated Server Guard:** Any new 3D impact sparks, kill effects, camera shake, or audio cues must be skipped when `GameStateManager.is_dedicated_server` is `true`.

---

## 4. Files & Systems Requiring Modification

- **Weapons & Recoil:** `scripts/weapons/weapon_data.gd`, `resources/weapons/weapon_*.tres`, `scripts/weapons/weapon_controller.gd`, `scripts/camera/third_person_camera.gd`, `scripts/player/player_controller.gd`
- **Combat & Hit/Kill Feedback:** `scripts/combat/combat_resolver.gd`, `scripts/player/character_visual.gd`, `scripts/ui/touch_hud.gd`, `scenes/ui/touch_hud.tscn`
- **Audio:** `autoload/audio_manager.gd`, `tools/` (procedural SFX generator for missing WAVs), `assets/audio/`
- **Bot Balancing:** `scripts/bots/bot_config.gd`, `scripts/bots/bot_controller.gd`, `scripts/maps/arena_map.gd`, `autoload/config_manager.gd`
- **Match Scoreboard & Kill Tracking:** `scripts/game_modes/match_manager.gd`, `scripts/maps/arena_map.gd`, `scripts/ui/touch_hud.gd`, `scenes/ui/touch_hud.tscn`

---

## 5. Recommended Implementation Sequence

1. **Weapon Recoil & Firing Polish:** Add recoil fields to `WeaponData`, camera recoil kick + smooth recovery in `ThirdPersonCamera`, and weapon-specific muzzle/kickback feel in `WeaponController` / `CharacterVisual`.
2. **Hit Feedback, Hit Markers & Kill Effects:** Upgrade `TouchHUD` hitmarker (hit vs kill-confirm), add incoming damage directional/vignette flash, lightweight pooled bullet-impact & kill-burst FX (client-only).
3. **Sound Effects Upgrade:** Add pitch variation + distance culling to `AudioManager`, generate and wire kill-confirm, damage-taken, surface-impact, footstep/land, and medkit SFX.
4. **Bot Difficulty Balancing:** Wire `EASY`/`MEDIUM`/`HARD` `BotConfig` profiles (spread, reaction interval, patrol/engagement pacing) into `ArenaMap` and `BotController`, configurable via `ConfigManager`.
5. **Authoritative Kill Tracking & Match-End Scoreboard:** Integrate `MatchManager` into `ArenaMap` (for offline and online matches), track `kills`/`deaths`/`score` on `HealthComponent.died`, sync via RPC, and display a clean `ScoreboardOverlay` at `POST_MATCH` with Restart / Main Menu.

---

## 6. Test Plan & Android Performance Considerations

- **New Regression Suite (`tests/phase5_4_polish_test.tscn`):**
  - Weapon recoil kick & recovery without breaking aim assist.
  - Hit marker normal vs kill-confirm states and incoming damage feedback.
  - Bot difficulty profiles (`EASY`/`MEDIUM`/`HARD`) altering reaction/spread parameters.
  - Authoritative kill/death/score tracking and `POST_MATCH` scoreboard population.
  - Dedicated server skips all visual/audio FX.
- **Full Verification:** Re-run `phase1_smoke_test`, `gameplay_regression_test`, `phase5_3_walls_bots_test`, `phase5_4_hud_posture_test`, `phase5_4_1`–`5_4_4`, `phase5_5_medkit_green_test`, `lifecycle_stress_test`, and 3-process ENet `mp_peer_driver`, followed by Android debug APK export.
- **Android Performance:** Use pooled/lightweight unshaded meshes for impact/kill FX (no heavy `GPUParticles3D` bursts), `AudioManager` distance culling (`<= 45m`), and zero per-frame allocations in HUD/scoreboard updates.
