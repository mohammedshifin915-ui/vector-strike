# VECTOR STRIKE — Phase 5.5: SNOW BASE Implementation Plan

**Map Name:** SNOW BASE  
**Map ID:** `arena_02`  
**Scene Path:** `res://scenes/maps/snow_base/snow_base.tscn`  
**Dimensions:** `180 × 150` playable units (`X ∈ [-90, 90]`, `Z ∈ [-75, 75]`)  
**Engine / Renderer:** Godot 4.8 Stable (`gl_compatibility`, Android-first)

---

## 1. Visual Design & Atmosphere
- **Theme:** Remote Arctic military research and training installation inspired by modern winter military environments.
- **Winter Sky & Lighting:**
  - `ProceduralSkyMaterial` with cold slate-blue zenith (`Color(0.22, 0.36, 0.56)`), crisp icy horizon (`Color(0.72, 0.80, 0.90)`), and subtle cloud cover.
  - Balanced `DirectionalLight3D` (low-angle crisp winter sunlight with soft shadows) + cool ambient sky contribution + ACES tonemapping (`exposure = 0.90`) so bright snow retains surface detail without overexposure.
  - Subtle atmospheric depth fog (`fog_depth_begin = 55.0`, `fog_depth_end = 240.0`) preserving clear enemy visibility across combat lanes.
  - Warm-amber emissive windows and exterior floodlight accents on major buildings for strong figure-ground contrast.
- **Snow Particle System:**
  - Lightweight client-only `GPUParticles3D` (`amount = 320`, wind drift, varied flake sizes, `visibility_range_end = 55.0`), completely skipped on dedicated servers (`GameStateManager.is_dedicated_server`).

## 2. Terrain & Snow Material System
- **PBR Texture Set (`assets/textures/snow_base/`):**
  - `tex_snow_ground`: Wind-swept cold snow with subtle blue-grey shadows and micro-drift normals (triplanar mapped to prevent tiling/seams).
  - `tex_packed_snow`: Darker compacted/plowed snow and icy tire-rutted vehicle paths.
  - `tex_arctic_concrete`: Frosted industrial concrete pads with expansion seams.
  - `tex_arctic_metal`: Brushed cold steel panels with structural ribs.
  - `tex_arctic_rock`: Dark slate-granite cliff rock with snow dusting.
  - `tex_pine_foliage`: Alpha-scissored evergreen pine needles for winter conifers.
  - `tex_snow_flake`: Soft radial snowflake sprite.
- **Terrain Features:** Varied perimeter snowbanks/berms, snowdrifts at building foundations, plowed vehicle routes, and icy concrete aprons.

## 3. Map Layout & 6 Interconnected Zones
1. **A. Main Military Complex (`X: -28..12, Z: -18..18`):** Central multi-tiered pitched-roof ops building with recessed north/south doorways, warm-lit observation windows, snow-capped roof overhangs, exterior HVAC/pipes, and interior/exterior tactical cover.
2. **B. Communications Station (`X: -66..-34, Z: -56..-26`):** Concrete comms bunker, tall lattice radar/antenna tower, satellite dish, utility cabinets, and cable runs.
3. **C. Vehicle Maintenance Area (`X: 28..72, Z: -56..-22`):** Open-bay maintenance hangar with overhead gantry, roll-up garage doors, parked armored snow-transport vehicles, concrete pad, and plowed road.
4. **D. Arctic Research Facility (`X: 30..72, Z: 22..56`):** Angled-roof research lab with warm-lit windows, exterior cryo/ventilation tanks, elevated observation deck/ramp, and snow-covered roof ledges.
5. **E. Storage & Supply Zone (`X: -72..-32, Z: 22..56`):** Supply warehouse, insulated cargo containers, stacked snow-dusted crates, and flanking lanes.
6. **F. Mountain Perimeter (`X: ±90, Z: ±75` & outer):** Snowy granite cliffs, security perimeter fencing/barriers (`PerimeterBounds`), streetlights, road signs, pine trees, and distant snowy mountain silhouettes.

## 4. Spawn Points, Collision & Navigation
- **12 Spawn Points (`SpawnPoints`):** Distributed across all 6 zones with `team_id` support (`0`, `1`, `2`), verified on solid ground and clear of all building/prop colliders.
- **Collision:** StaticBox/Convex collision on every building wall, roof, hangar, vehicle, container, crate, barrier, rock, and perimeter cliff/fence.
- **Navigation:** `NavigationRegion3D` covering all playable ground, plowed paths, building interiors/doorways, and ramps, plus Snow Base-specific `bot_waypoints` passed via `ArenaMap`.

## 5. Android Optimization & Testing Strategy
- **Optimization:** `MultiMeshInstance3D` for pine trees, snowbanks, perimeter rocks, and distant mountains; shared PBR materials; `SHADOW_CASTING_SETTING_OFF` on distant/decorative props; `GameStateManager.is_dedicated_server` skips all particles and decorative MultiMeshes.
- **Testing:** Dedicated `tests/phase5_5_snow_base_test.tscn`, multi-angle `1280×720` `gl_compatibility` visual inspection, full existing regression suite, 3-process ENet test, and Android debug APK export.
