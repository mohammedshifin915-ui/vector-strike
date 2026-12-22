# VECTOR STRIKE — DUSTYARD (`arena_01`) Map Implementation Plan

**Map Name:** DUSTYARD  
**Map ID:** `arena_01`  
**Type:** Desert Industrial Arena  
**Dimensions:** `120 x 100` Godot world units (`X: -60..+60`, `Z: -50..+50`)  
**Target Platform:** Android (`GL Compatibility`, `Jolt Physics`)

---

## 1. Five-Zone Spatial Layout

| Zone | Bounds (X, Z) | Tactical Role | Key Features |
|---|---|---|---|
| **1. Warehouse Zone** | `X: -56..-20`, `Z: -44..+12` | Indoor/semi-covered CQB & elevated flank | Open bay doors, interior columns, `3.0m` metal catwalk + ramp |
| **2. Container Yard** | `X: -14..+54`, `Z: -44..-14` | Lane-based cover & sightline breaks | Staggered shipping containers (teal/rust/sand), flank alleys, climbable container deck |
| **3. Central Yard** | `X: -20..+20`, `Z: -14..+18` | Primary contested hub | Concrete crane pad, low tactical barriers, 4-way sightline control |
| **4. Generator Station** | `X: -54..-16`, `Z: +18..+44` | Asymmetric power-plant cover | Industrial turbine housings, coolant pipes, raised service deck + ramp |
| **5. Loading Dock** | `X: +18..+54`, `Z: -10..+44` | Elevated dock & ramp pushes | `1.6m` concrete dock, dual wide ramps, cargo crates, canopy |

---

## 2. Modular Component Architecture

- `scenes/maps/dustyard/props/`:
  - `shipping_container.tscn` (reusable container with `StaticBody3D` collision & `visibility_range_end` LOD)
  - `industrial_crate.tscn` (cover crate with LOD)
  - `generator_unit.tscn` (turbine/coolant assembly with LOD)
  - `metal_platform_ramp.tscn` (walkable ramp/platform module)
- `resources/materials/dustyard/`:
  - Shared `StandardMaterial3D` resources (sand, concrete, weathered steel, rust container, teal container, hazard yellow) to minimize shader/material state changes on mobile GPUs.
- `scripts/maps/`:
  - `spawn_point.gd` (`SpawnPoint` `Marker3D` with `zone_name`, `team_id`, ground-snap validation)
  - `arena_map.gd` (`ArenaMap` controller managing spawns, player placement, and map metadata)

---

## 3. Navigation, Collision & Android Optimization

- **Collision:** All solid geometry uses `StaticBody3D` on `collision_layer = 1` so both `PlayerController` (`collision_mask = 5`) and `ThirdPersonCamera` `SpringArm3D` (`collision_mask = 1`) collide reliably.
- **Navigation:** `NavigationRegion3D` + `NavigationMesh` (`agent_radius = 0.45`, `agent_height = 1.8`, `agent_max_slope = 45.0`) covers all walkable ground, ramps, and platforms.
- **Lighting:** Single `DirectionalLight3D` (desert sun, `directional_shadow_max_distance = 75.0`) + procedural desert `WorldEnvironment` sky/ambient. Zero extra real-time point/spot lights.
- **LOD:** Detail props use `visibility_range_end` (`55m–75m`) so distant small geometry culls cleanly on Android.
