# VECTOR STRIKE — Phase 5.4.1 Fix Report
## HUD, Player Controls, Posture & Animation Fixes

## 1. Root Causes & Fixes Implemented
1. **Crouch Sinking Into Ground (`scripts/player/character_visual.gd`):**
   - **Root Cause:** Phase 5.4 shifted `_model_root.position.y = -0.42`, pushing the legs below `y = 0.0`.
   - **Fix:** Kept `_model_root.position.y = 0.0` in crouch and applied procedural `Skeleton3D` leg-bend poses via `AnimationTree.mixer_applied` (`Hips` lowered `-0.36`, `LeftUpperLeg`/`RightUpperLeg` `-0.85`, `LeftLowerLeg`/`RightLowerLeg` `+1.45`, `LeftFoot`/`RightFoot` `-0.60`, `Spine` `-0.22`) so knees bend naturally with feet planted on the ground. Visually verified in `preview_crouch.png`.
2. **Prone Facing Upward (`scripts/player/character_visual.gd`):**
   - **Root Cause:** `_model_root` has `rotation.y = PI` (Quaternius GLBs face `+Z`), so `-1.38` rad around local X tilted the character backward onto its back (face-up).
   - **Fix:** Changed prone tilt to `+1.46` rad (`position.y = 0.22`) with `Head` (`-0.70`) and `UpperArm` (`-0.50`) adjustments so the character lies **face-down** along its horizontal facing direction. Visually verified in `preview_prone.png`.
3. **Jump Landing Movement Delay (`scripts/player/character_visual.gd`, `scripts/player/player_controller.gd`):**
   - **Root Cause:** `Land -> Locomotion` used `ADVANCE_MODE_AUTO` + `SWITCH_MODE_AT_END`, locking the visual state machine in `Jump_Land` after touching down even when moving.
   - **Fix:** Replaced with a non-auto transition (`_xfade(0.08)`), immediately traveling to `Locomotion` when `on_floor` and `horiz_speed > 0.6`, and raised `PlayerController.air_control` from `0.45` to `0.72`.
4. **Running + Firing Lower-Body Freeze (`scripts/player/character_visual.gd`):**
   - **Root Cause:** `Shoot` and `Locomotion` were mutually exclusive states in a single `AnimationNodeStateMachine`, so `play_shoot()` stopped leg locomotion.
   - **Fix:** Rebuilt `AnimationTree` as an `AnimationNodeBlendTree` (`BaseSM -> AimBlend -> ShootOneShot -> ReloadOneShot -> output`) with `filter_enabled = true` targeting ONLY upper-body bones (`RootNode/CharacterArmature/GeneralSkeleton:Spine` through `RightHand`), keeping `BaseSM` `Locomotion` active on the legs while firing, aiming, or reloading.
5. **Free Fire-Inspired Fire Control (`scripts/ui/touch_hud.gd`):**
   - **Fix:** Added `_on_fire_button_gui_input()` tracking `_fire_touch_index` so pressing and dragging on `FireButton` fires continuously while forwarding drag deltas to `InputManager.add_touch_look_delta(delta)`, keeping `VirtualJoystick` and `TouchLookArea` independent.

## 2. Modified & Created Files
- **Modified:** `scripts/player/character_visual.gd`, `scripts/player/player_controller.gd`, `scripts/ui/touch_hud.gd`
- **Created:** `tests/phase5_4_1_fixes_test.gd`, `tests/phase5_4_1_fixes_test.tscn`, `PHASE5_4_1_FIX_REPORT.md`

## 3. Verification Status
- Verified `P541`, `P54`, `SMOKE`, `REG`, `LIFE`, `P45`, `P46`, `P47A`, `P47B`, `P48`, `P49`, `P410`, `P53`, and 3-process ENet integration.
- Visually inspected rendered `1280×720` `gl_compatibility` captures for both crouch (`preview_crouch.png`) and prone (`preview_prone.png`).
- Physical Android device verification on touchscreen hardware remains pending on-device installation.
