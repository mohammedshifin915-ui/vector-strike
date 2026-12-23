# VECTOR STRIKE — Phase 5.5 Map Selection Fix Report

## 1. Root Causes Identified
1. **Main Menu Button Label (`scenes/ui/main_menu.tscn`):**
   - `CenterBox/PlayButton` still had `text = "PLAY DUSTYARD (OFFLINE)"` hardcoded in `main_menu.tscn` even though `main_menu.gd` navigated to `map_select_menu.tscn`.
2. **Missing Gameplay HUD on SNOW BASE (`scenes/maps/snow_base/snow_base.tscn`, `tools/build_snow_base_scene.gd`, `scripts/ui/touch_hud.gd`):**
   - When `tools/build_snow_base_scene.gd` ran in `--headless` mode (`GameStateManager.is_dedicated_server == true`), `TouchHUD._ready()` executed `visible = false` before `PackedScene.pack(map_root)` serialized `snow_base.tscn`.
   - As a result, `snow_base.tscn` saved `visible = false` directly on the `TouchHUD` instance node, and `TouchHUD._ready()` did not restore `visible = true` for non-dedicated clients on Android.

## 2. Fixes Implemented
1. **`scenes/ui/main_menu.tscn`:** Updated `CenterBox/PlayButton` text to `"PLAY"` while preserving all styling, layout, and navigation to `map_select_menu.tscn`.
2. **`scenes/maps/snow_base/snow_base.tscn`:** Removed the serialized `visible = false` override on `TouchHUD` so it matches `dustyard.tscn` (`[node name="TouchHUD" parent="." instance=ExtResource("16_ycjcf")]`).
3. **`tools/build_snow_base_scene.gd`:** Explicitly resets `TouchHUD.visible = true` before `PackedScene.pack(map_root)` so future headless rebuilds never serialize `visible = false`.
4. **`scripts/ui/touch_hud.gd`:** Explicitly sets `visible = true` in `_ready()` when `not GameStateManager.is_dedicated_server`.

## 3. Verification
- `res://tests/phase5_5_map_selection_test.tscn`: `passed=30 failed=0` (`EXIT=0`) — verifies `MainMenu.play_button.text == "PLAY"`, `TouchHUD.visible == true`, `TouchHUD._bound_player == local_player`, and all primary HUD controls initialized on both `DUSTYARD` (`arena_01`) and `SNOW BASE` (`arena_02`).
- All 13 regression suites and 3-process ENet multiplayer test passed (`EXIT=0`).
- Physical Android device verification on touchscreen hardware remains pending on-device APK installation (no ADB device connected in this session).
