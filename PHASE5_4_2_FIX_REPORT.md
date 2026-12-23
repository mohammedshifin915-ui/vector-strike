# VECTOR STRIKE — Phase 5.4.2 Fix Report
## Targeted Animation, Skeleton Alignment & Free Fire-Style Fire Joystick

## 1. Root Causes & Fixes Implemented

### 1.1 Skeleton Alignment & Clock-Like Rotation Bug (`scripts/player/character_visual.gd`)
- **Root Cause 1 (Un-tracked `Spine` Bone Accumulation):** `humanoid_combat_anims.res` (`Idle`, `Walk`, `Jog_Fwd`, `Sprint`, `Jump*`, `Pistol_*`) animates all major bones **except `Spine`**. When `_apply_posture_to_skeleton()` applied `q * Quaternion(Vector3.RIGHT, angle)` to `Spine` on every `AnimationTree.mixer_applied` signal, `AnimationTree` never reset `Spine` on the next frame, causing `Spine` rotation to accumulate continuously like a clock hand and persist after returning to Standing.
- **Root Cause 2 (Local vs Skeleton-Space Bone Axes):** Quaternius GLB bones have distinct local rest orientations (`LeftUpperLeg`/`RightUpperLeg` have `global_x = (-1,0,0)`, `LeftLowerLeg`/`RightLowerLeg` have `global_x = (+1,0,0)`, and `LeftUpperArm`/`RightUpperArm` have opposite `global_x = (0,0,∓1)`). Rotating around raw local `Vector3.RIGHT` bent shins upward into the hips in Crouch (`LeftFoot world_y = 0.481m`) and rotated the two arms in opposite directions in Prone.
- **Root Cause 3 (Prone Tilt & Posture Elevation):** `_model_root.rotation.x = 1.46` with `position.y = 0.22` and `Idle`'s forward `UpperChest` pitch left the prone body elevated (`Head world_y = 0.639m`, `Hips world_y = 0.404m`) and tilted.
- **Fixes:**
  - Reset `Spine` to `Quaternion.IDENTITY` at the start of `_apply_posture_to_skeleton()` and in `reset_alive()` before applying any posture offsets.
  - Replaced `_rotate_bone_x()` with `_rotate_bone_skel_axis(bname, skel_axis, angle)`, transforming the `Skeleton3D`-space axis into each bone's local basis (`gp.basis.inverse() * skel_axis`) so limbs bend symmetrically and predictably.
  - Calibrated Crouch (`Hips.y -= 0.33`, `UpperLeg -0.90`, `LowerLeg +1.55`, `Foot -0.65`, `Spine +0.20`) so knees bend forward and feet stay planted near ground (`RightFoot world_y ≈ 0.03m`, `LeftFoot world_y ≈ 0.12m`).
  - Calibrated Prone (`_model_root.position.y = 0.14`, `_model_root.rotation.x = 1.54`, `UpperChest -0.35`, `Head -0.65`, symmetrical `LeftUpperArm`/`RightUpperArm -0.80`) so the character lies flat face-down (`Head/Chest/Hips world_y ≈ 0.25–0.31m`).

### 1.2 Free Fire-Style Directional Fire Joystick (`scripts/ui/fire_joystick.gd`, `scripts/ui/touch_hud.gd`, `scenes/ui/touch_hud.tscn`)
- **Root Cause:** `FireButton` was still a `Button` with a simple drag-delta forwarder rather than a true circular directional joystick with base, movable thumb indicator, deadzone, and continuous 360-degree aim steering.
- **Fixes:**
  - Created `FireJoystick` (`scripts/ui/fire_joystick.gd`) and replaced `FireButton`'s script/node type in `scenes/ui/touch_hud.tscn` while preserving the `"fire"` ID in `HudLayoutManager` so saved HUD layouts and the HUD Layout Editor remain compatible.
  - Implemented circular base + 4-way directional ticks + movable thumb indicator with fire icon in `_draw()`.
  - Touching/holding starts firing immediately (`InputManager.set_touch_fire(true)`); dragging in 360 degrees steers camera aim smoothly (`InputManager.add_touch_look_delta(_aim_vector * aim_turn_speed * delta)`) after configurable `deadzone` (`controls/fire_joystick_deadzone`, default `0.14`); releasing stops firing immediately (`InputManager.set_touch_fire(false)`).
  - Multi-touch `_touch_index` isolation ensures `VirtualJoystick` (movement) and `FireJoystick` (aim + fire) operate simultaneously without cancelling each other, and movement joystick input never triggers firing.

## 2. Modified & Created Files
- **Created:** `scripts/ui/fire_joystick.gd`, `tests/phase5_4_2_fixes_test.gd`, `tests/phase5_4_2_fixes_test.tscn`, `PHASE5_4_2_FIX_REPORT.md`
- **Modified:** `scripts/player/character_visual.gd`, `scripts/ui/touch_hud.gd`, `scenes/ui/touch_hud.tscn`, `tests/phase5_4_1_fixes_test.gd`

## 3. Verification & Test Results
- `res://tests/phase5_4_2_fixes_test.tscn`: `passed=30 failed=0` (`EXIT=0`) — Idle/Crouch/Prone/Standing skeleton alignment & `Spine` non-accumulation, `FireJoystick` center/deadzone/360° directional aim/release, and simultaneous multi-touch with `VirtualJoystick`.
- `res://tests/phase1_smoke_test.tscn`: `EXIT=0`
- `res://tests/gameplay_regression_test.tscn`: `EXIT=0`
- `res://tests/phase5_4_hud_posture_test.tscn`: `EXIT=0`
- `res://tests/phase5_4_1_fixes_test.tscn`: `EXIT=0`
- `res://tests/phase5_3_walls_bots_test.tscn`: `EXIT=0`
- `res://tests/phase4_7b_disconnect_test.tscn`: `EXIT=0`
- `res://tests/lifecycle_stress_test.tscn`: `EXIT=0`
- Visual inspection of `1280×720` `gl_compatibility` renders (`p542_idle.png`, `p542_crouch.png`, `p542_prone.png`) confirmed upright Idle, grounded Crouch, and flat face-down Prone.

## 4. Remaining Limitations
- Physical Android device verification on touchscreen hardware remains pending on-device APK installation (no ADB device connected in this session).
