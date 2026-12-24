# VECTOR STRIKE — PHASE 5.7: MORE MAPS & ADVANCED ENVIRONMENT DESIGN PLAN

**Maps:** `CITY ARENA` (`arena_03`) and `MILITARY BASE` (`arena_04`)  
**Engine:** Godot 4.8 Stable (GL Compatibility)  
**Target Platform:** Android (Mid-range devices e.g. Redmi Note 9 Pro Max) + Headless Linux Server

---

## 1. Map Dimensions & Gameplay Architecture (Both Maps)
- **Playable Footprint:** `180 × 150` Godot world units (`X: -90..+90`, `Z: -75..+75`), matching DUSTYARD and SNOW BASE scale.
- **Spawns:** 12 `SpawnPoint` markers per map — 6 BLUE (`team_id = 1`, West/South-West sectors) and 6 RED (`team_id = 2`, East/North-East sectors), also balanced for FFA.
- **Navigation:** Baked `NavigationRegion3D` across all streets, courtyards, ramps, walkways, and hangar/checkpoint interiors, plus 12+ `bot_waypoints` for active AI patrolling and flanking.
- **Modes:** Full compatibility with **Team Deathmatch (TDM)**, **Free For All (FFA)**, offline bots, and **LAN Multiplayer**.

---

## 2. CITY ARENA (`arena_03`) — Modern Urban Combat Zone
- **Layout & Zones (180 × 150):**
  1. **West Boulevard & Apartment Block (BLUE Spawn Sector):** Multi-storey apartment building with recessed framed windows, balconies + railings, storefront awnings, rooftop parapet + AC units + vents, and side alley.
  2. **Central Intersection & Checkpoint Plaza:** Cross-roads with asphalt markings (crosswalks, lane dividers), raised sidewalks with curbs, traffic signals, streetlights, manholes, urban security checkpoint booth, sandbag nests, and abandoned vehicles.
  3. **North Commercial & Parking Structure:** Multi-tier parking deck with ramp access, concrete pillars, guardrails, office facade with glass curtain frames, and rooftop HVAC.
  4. **South Market & Damaged Corner:** Storefronts with corrugated shutters, partially collapsed wall/rubble pile, construction scaffolding/crates, utility poles, and overhead cables.
  5. **East Office Tower & Alleyways (RED Spawn Sector):** Stepped office complex with exterior fire-escape stairs, loading alley, dumpsters, and tactical cover vehicles.
- **Detailed Prop & Vehicle Geometry (No Box-Only Placeholders):**
  - **Abandoned Sedan & Damaged Van:** Multi-mesh chassis, sloped hood/windshield, cabin roof, 4 wheel arches + cylindrical tires with rims, front/rear bumpers, headlights/taillights, side mirrors.
  - **Streetlights & Traffic Signals:** Tapered poles, curved outreach arms, angled lamp housings, 3-light signal heads.
  - **Concrete Barriers, Sandbag Arcs, Dumpsters, AC Units, Utility Poles & Catenary Cables.**

---

## 3. MILITARY BASE (`arena_04`) — Operational Combat Installation
- **Layout & Zones (180 × 150):**
  1. **West Barracks & HQ (BLUE Spawn Sector):** L-shaped military HQ with porch overhang, pillars, framed windows, rooftop radar/comms dishes; adjacent barracks with pitched roof & vents.
  2. **Central Hangar & Runway Apron:** Large arched/gabled vehicle hangar (`open front/back bay doors`) with exposed steel roof trusses, interior maintenance workshop, crates, and painted apron markings.
  3. **North Fuel Depot & Guard Towers:** Cylindrical fuel tanks on steel cradle supports, piping manifolds, elevated 4-legged guard towers with cross-bracing, exterior stairs, platform railings, and searchlight heads.
  4. **South Communications & Command Center:** Reinforced bunker-style command structure with angled concrete buttresses, satellite dish array, communication mast, and sandbag/barbed-wire perimeter.
  5. **East Motor Pool & Logistics Yard (RED Spawn Sector):** Equipment storage bays, military transport trucks, armored APCs, shipping containers, pallets, and checkpoint gate.
- **Detailed Prop & Vehicle Geometry:**
  - **Military Cargo Truck & Armored Transport:** Multi-part cab, sloped armor glacis/hood, cargo bed with ribbed canopy/turret ring, 6-wheel/4-wheel assemblies, bumpers, headlights.
  - **Guard Towers:** 4 angled support legs, horizontal/diagonal braces, stair ramp, upper deck, perimeter railings, roof canopy.
  - **Fuel Tanks, Radar Dishes, Comms Masts, Barbed-Wire Posts.**

---

## 4. PBR Material Library
Generated procedurally via `tools/generate_phase5_7_textures.gd` into `assets/textures/city_arena/` and `assets/textures/military_base/`, with corresponding `.tres` `StandardMaterial3D` files in `resources/materials/city_arena/` and `resources/materials/military_base/` (Albedo + Normal + Roughness/Metallic properties, UV tiling & triplanar support, zero flat single-color surfaces):
- **City Arena:** Weathered asphalt (with lane/road wear), sidewalk concrete tiles, red/tan brick facade, urban plaster, dark structural steel, corrugated shutter metal, reflective tinted glass, rubble/gravel, rusted dumpster metal, vehicle paint (civic blue/burgundy/taxi/olive).
- **Military Base:** Concrete runway apron, packed gravel/dirt, olive/khaki painted military steel, corrugated hangar siding, reinforced bunker concrete, hazard striping, weathered wood pallets, olive vehicle armor, metallic fuel tank steel.

---

## 5. Android Optimization Strategy
- `MultiMeshInstance3D` for repeated props (streetlights, curb blocks, sandbag stacks, fence posts, debris/grass clumps, parking bollards).
- Shared `StandardMaterial3D` and mesh resources to minimize draw calls.
- Simplified primitive `CollisionShape3D` (boxes/cylinders/capsules) matching detailed visual meshes.
- `WorldEnvironment` + single `DirectionalLight3D` with optimized shadow distance; fog/particles disabled on dedicated server.

---

## 6. Verification & Delivery Plan
1. Generate PBR textures & `.tres` materials, then run `--import`.
2. Build `city_arena.tscn` and `military_base.tscn` via dedicated builder scripts with baked `NavigationRegion3D`.
3. Capture multi-angle in-engine Visual QA screenshots and inspect for floating/clipping/boxy geometry.
4. Update `MapRegistry` and `MapSelectMenu` (4 maps with authentic previews).
5. Create `tests/phase5_7_more_maps_test.tscn`, run all regression suites + 3-process ENet test, export fresh `build/android/vector_strike_debug.apk`, write `PHASE5_7_IMPLEMENTATION_REPORT.md`, commit & push to `origin/main`.
