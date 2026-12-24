# VECTOR STRIKE — PHASE 5.6 UI IMPROVEMENT: GAME MODE PREVIEW IMAGES REPORT

**Project:** VECTOR STRIKE  
**Engine:** Godot 4.8 Stable (GL Compatibility)  
**Branch:** `main`  
**Scope:** Visual gameplay preview images and card polish for `ModeSettingsMenu`

---

## 1. Preview Images Captured

Authentic 960×540 in-engine 3D gameplay screenshots were captured via `tools/capture_mode_previews.tscn` & `tools/capture_mode_previews.gd` using VECTOR STRIKE's own maps, characters, weapons, lighting, and team markers:

- **Team Deathmatch (`assets/textures/ui/mode_previews/preview_tdm.png`):**
  - Captured in **DUSTYARD (`arena_01`)** central yard.
  - Shows 2 **BLUE** operators (`team_id = 1`) facing 2 **RED** operators (`team_id = 2`) across central cover, with `BLUE 14 - 11 RED` score bar and `TEAM DEATHMATCH • RED vs BLUE` badge.
- **Free For All (`assets/textures/ui/mode_previews/preview_ffa.png`):**
  - Captured in **SNOW BASE (`arena_02`)** outdoor yard.
  - Shows 4 independent operators (`team_id = 0`, no RED/BLUE team markers) in a 4-way standoff, with `TOP SCORE: 18 KILLS` and `FREE FOR ALL • NO TEAMS • SOLO COMBAT` badge.

---

## 2. Files Changed

- `assets/textures/ui/mode_previews/preview_tdm.png` (+ `.import`)
- `assets/textures/ui/mode_previews/preview_ffa.png` (+ `.import`)
- `scenes/ui/mode_settings_menu.tscn` — Added `Preview` (`TextureRect`, `expand_mode = 1`, `stretch_mode = 6`, `mouse_filter = 2`), concise mode description, and bullet characteristics (`BulletsLabel`) to both `TdmCard` and `FfaCard`, with responsive Android sizing.
- `scripts/ui/mode_settings_menu.gd` — Loads both preview textures, applies `StyleBoxFlat` selected-card border highlight (`Color(0.95, 0.65, 0.18, 1.0)`), and supports clicking either the card or its `SelectButton`.
- `tests/phase5_6_game_modes_test.gd` — Added assertions verifying both preview textures load, are distinct, do not intercept pointer events (`MOUSE_FILTER_IGNORE`), and update `SELECTED` state properly.
- `tools/capture_mode_previews.tscn`, `tools/capture_mode_previews.gd` (+ `.uid`) — Reproducible in-engine preview capture tool.

---

## 3. Verification & Build Results

- **Phase 5.6 Test Suite (`tests/phase5_6_game_modes_test.tscn`):** **PASS** (`PHASE5_6_GAME_MODES_TEST: ALL PASS`).
- **Full Regression Suites (21 `.tscn` suites):** **21 / 21 PASS** (`phase1_smoke_test`, `gameplay_regression_test`, `lifecycle_stress_test`, `phase4_5`–`phase4_10`, `phase5_3`, `phase5_4`–`phase5_4_4`, `phase5_4_polish`, `phase5_5_medkit_green`, `phase5_5_snow_base`, `phase5_5_map_selection`, `phase5_6_game_modes`).
- **Android Debug APK (`build/android/vector_strike_debug.apk`):** Exported, aligned, signed, and verified cleanly with Godot 4.8 Stable (exit code 0).
