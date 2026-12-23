# VECTOR STRIKE — Phase 5.2 DUSTYARD Visual QA Report

## 1. Root Cause Diagnosis (Before vs. After)
1. **Flat Beige Sky (`fog_sky_affect` + `sky_curve` + `sky_horizon_color`):**
   - **Before:** `Environment.fog_enabled = true` with exponential fog (`fog_density = 0.0028`, beige `fog_light_color`) used Godot 4's default `fog_sky_affect = 1.0`, painting over the infinite sky dome with flat beige. Additionally, `ProceduralSkyMaterial` had a beige `sky_horizon_color` (`0.86, 0.72, 0.54`) and `sky_curve = 0.15`, so the third-person camera (`-18.3°` default pitch) saw almost exclusively beige horizon. Furthermore, `tex_sky_clouds.png` used non-periodic 2D noise.
   - **After:** Switched to Depth Fog (`fog_mode = 1`, `fog_depth_begin = 60.0`, `fog_depth_end = 260.0`, `fog_sky_affect = 0.06`), set `sky_top_color = Color(0.12, 0.42, 0.80)`, `sky_horizon_color = Color(0.62, 0.79, 0.93)`, `sky_curve = 0.07`, and regenerated `tex_sky_clouds.png` using seamless 3D cylindrical noise (`get_noise_3d`) across the visible cloud band.
2. **Washed-Out Lighting & Contrast:**
   - **Before:** `ambient_light_energy = 0.68`, `DirectionalLight3D.light_energy = 1.35`, `tonemap_exposure = 1.02`, and bright sand albedo (`0.66..0.84`) washed out shadows.
   - **After:** Lowered `ambient_light_energy = 0.38`, tuned `DirectionalLight3D.light_energy = 1.15`, set `tonemap_exposure = 0.92` (`tonemap_white = 1.25`), deepened `tex_desert_sand_albedo.png` (`0.56..0.72` with macro noise), and tuned triplanar scale (`0.08`).
3. **Horizon Depth & Perimeter Visibility:**
   - **Before:** `8m` tall `PerimeterBounds` walls blocked the outer horizon.
   - **After:** Lowered visual wall mesh height (`BoxMesh_bound_ns` / `BoxMesh_bound_ew`) to `3.2m` while keeping `8m` physics collision intact, revealing 36 low-poly `DistantMountains` (`MultiMeshInstance3D`) silhouettes along the `148m–195m` horizon ring.

## 2. Visual Verification
- Captured `dustyard_preview.png` (`960×540`) from the active `gl_compatibility` gameplay `Camera3D`: verified blue daytime sky gradient, seamless white clouds, distant desert mountains, crisp character & barrier shadows, and sand/concrete/hazard surface detail.
- **Physical Android Device Inspection:** Pending (`adb devices -l` showed no attached device at build time).

## 3. Automated Test & Build Results
- All 11 Godot headless suites (`SMOKE`, `REG`, `LIFE`, `P45`, `P46`, `P47A`, `P47B`, `P48`, `P49`, `P410`, and 3-process ENet on UDP `7810`): **PASS** (`EXIT=0`).
- **Android Debug APK:** `C:\Users\user\OneDrive\Documents\vector-stricke\build\android\vector_strike_debug.apk` (`31,269,622` bytes, `APK_EXIT=0`).
