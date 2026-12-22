# VECTOR STRIKE — Android Optimization Strategy

## 1. Target Performance
- **Primary Target:** 60 FPS on mid-to-high-tier Android devices.
- **Fallback Target:** Stable 30 FPS on entry-level Android GPUs.

## 2. Phase 1 Implemented Foundations

1. **GL Compatibility Renderer:** `project.godot` configures `gl_compatibility` for both desktop and mobile, maximizing Vulkan/OpenGL ES 3.0 device compatibility and avoiding mobile Vulkan driver quirks.
2. **Scalable Graphics (`scripts/core/graphics_settings.gd`):**
   - `low`: 30 FPS cap, `0.70` 3D render scale, MSAA disabled, shadows off.
   - `medium` (default): 60 FPS cap, `0.85` 3D render scale, MSAA disabled.
   - `high`: 60 FPS cap, `1.0` 3D render scale, 2x MSAA.
3. **Object Pooling (`scripts/core/object_pool.gd` & `AudioManager`):**
   - Pre-allocates `AudioStreamPlayer` (8) and `AudioStreamPlayer3D` (12) nodes.
   - Generic `ObjectPool` ready for Phase 2 projectiles, muzzle flashes, and impact effects.
4. **Landscape Orientation, Stretch & Export Configuration:**
   - `window/handheld/orientation="landscape"`
   - `window/stretch/mode="canvas_items"`, `window/stretch/aspect="expand"` for responsive aspect ratios across modern Android phones/tablets.
   - `rendering/textures/vram_compression/import_etc2_astc=true` enabled in `project.godot`.
   - `export_presets.cfg` targets `arm64-v8a`, `minSdkVersion=24`, `targetSdkVersion=36`, immersive mode, and `com.vectorstrike.game`.

## 3. Phase 1 Physical Device Observations (User-Confirmed Manual Test)
- **Qualitative Performance:** User-confirmed gameplay responsiveness on a physical Android device was **VERY SMOOTH**, with **no noticeable lag or stuttering** and **no major functional problems** reported across movement, camera look, jump, and pause controls.
- **Benchmark Distinction:** No automated FPS, frame-time, or thermal benchmarks have been captured yet; quantitative profiling remains planned for Phase 2+.

## 4. Phase 2+ Guidelines
- Use baked lightmaps (`LightmapGI`) for static arena geometry and limit dynamic shadow casters.
- Configure `GeometryInstance3D` LOD ranges and `OccluderInstance3D` for large arenas.
- Compress mobile textures with ETC2/ASTC and cap arena texture resolution appropriately.
