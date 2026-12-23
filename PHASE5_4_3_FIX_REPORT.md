# VECTOR STRIKE — Phase 5.4.3 Fix Report
## Fire Joystick Aim-to-Shoot Synchronization Fix

## 1. Root Causes Identified
1. **Camera Ray Starting Behind Muzzle (`scripts/player/player_controller.gd`):** `fire_from_camera()` cast the crosshair aim ray from `cam.global_position` (mounted `4.2m` behind the player on `SpringArm3D`). Any obstacle between the camera and the muzzle caused the aim point to fall behind the muzzle, inverting or skewing the shot direction.
2. **Movement Overwriting Firing Orientation (`scripts/player/player_controller.gd`):** `_process_movement()` oriented `visual_root.rotation.y` toward `wish_dir` whenever `AimButton` was not held—even while firing with `FireJoystick`—causing the character body and weapon muzzle to turn away from the crosshair between shots.
3. **Aggressive Vertical FireJoystick Turn Rate (`scripts/ui/fire_joystick.gd`):** Uniform `aim_turn_speed = 420.0` produced ~`84°/s` pitch speed, whipping the camera straight into the sky on brief upward drags.
4. **Static Horizontal Weapon Socket & World-Axis Spread (`scripts/player/character_visual.gd`, `scripts/combat/combat_resolver.gd`):** `weapon_socket.rotation` stayed `Vector3.ZERO` regardless of camera pitch, and `CombatResolver` applied spread in world `X/Y` rather than perpendicular to `base_dir`.

## 2. Fixes Implemented
1. **Authoritative Camera-to-Muzzle Aim Synchronization (`scripts/player/player_controller.gd`):**
   - Added `compute_aim_shot_ray()` starting the camera center ray at `cam_origin + cam_dir * maxf(0.0, (ray_origin - cam_origin).dot(cam_dir))` (at or ahead of the muzzle plane) so obstacles behind the player never hijack the crosshair ray.
   - Computes `ray_dir = (aim_point - ray_origin).normalized()` from the weapon muzzle directly to the crosshair world target (falling back to `cam_dir` only at point-blank `< 0.6m`).
   - Synchronized `visual_root.rotation.y` with `reference_yaw` while aiming or firing (`InputManager.is_fire_held()`), and passed `ray_dir` pitch to `visual_root.set_aim_pitch(...)`.
2. **Balanced 360° FireJoystick Turn Rates (`scripts/ui/fire_joystick.gd`):**
   - Split turn speed into `aim_turn_speed_x = 220.0` and `aim_turn_speed_y = 115.0` for responsive horizontal tracking and controlled vertical aiming.
3. **Visual Weapon Pitch & Basis-Aligned Spread (`scripts/player/character_visual.gd`, `scripts/combat/combat_resolver.gd`):**
   - Added `CharacterVisual.set_aim_pitch()` so `weapon_socket.rotation.x` visually tracks the firing elevation.
   - Updated `CombatResolver.resolve_shot()` to apply spread using `Basis.looking_at(base_dir, up_ref)` perpendicular to the shot direction in all 360° orientations.

## 3. Verification & Test Results
- `res://tests/phase5_4_3_aim_sync_test.tscn`: `passed=10 failed=0` (`EXIT=0`) — upward/downward/left/right `FireJoystick` aim, camera-to-muzzle convergence, obstacle-behind-player rejection, and authoritative enemy hit/damage.
- `res://tests/phase5_4_2_fixes_test.tscn`: `EXIT=0`
- `res://tests/phase5_4_1_fixes_test.tscn`: `EXIT=0`
- `res://tests/phase5_4_hud_posture_test.tscn`: `EXIT=0`
- `res://tests/phase1_smoke_test.tscn`: `EXIT=0`
- `res://tests/gameplay_regression_test.tscn`: `EXIT=0`
- `res://tests/lifecycle_stress_test.tscn`: `EXIT=0`
- 3-process ENet multiplayer (`mp_peer_driver.tscn`): `[MPServer] PASS`, `[MPClient1] PASS`, `[MPClient2] PASS`

## 4. Remaining Limitations
- Physical Android device verification on touchscreen hardware remains pending on-device APK installation (no ADB device connected in this session).
