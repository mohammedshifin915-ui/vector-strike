# VECTOR STRIKE — DUSTYARD (`arena_01`) Map Implementation Plan

**Map Name:** DUSTYARD  
**Map ID:** `arena_01`  
**Type:** Desert Industrial Arena  
**Dimensions:** `180 x 150` Godot world units (`X: -90..+90`, `Z: -75..+75`) — expanded ~50% from the initial `120 x 100` layout while keeping player scale and modular prop dimensions unchanged.  
**Target Platform:** Android (`GL Compatibility`, `Jolt Physics`)

---

## 1. Five-Zone Spatial Layout (`180 x 150`)

| Zone | Bounds (X, Z) | Tactical Role | Key Features |
|---|---|---|---|
| **1. Warehouse Zone** | `X: -84..-34`, `Z: -68..+12` | Indoor/semi-covered CQB & elevated flank | Open bay doors, `3.0m` catwalk + dual N/S ramps + cross-bridge, crates & barrier |
| **2. Container Yard** | `X: -24..+82`, `Z: -68..-20` | Multi-lane cover & sightline breaks | 8 staggered shipping containers, 3 lanes, elevated overwatch deck + dual ramps |
| **3. Central Yard** | `X: -28..+28`, `Z: -20..+24` | Primary contested hub | `22x22m` concrete crane pad, central hub, 6 barriers, raised `CentralOverpass` + dual ramps |
| **4. Generator Station** | `X: -82..-26`, `Z: +22..+68` | Asymmetric power-plant cover | 4 industrial turbines, `36m` coolant pipe, raised service deck + dual E/W ramps |
| **5. Loading Dock** | `X: +26..+82`, `Z: -14..+68` | Elevated dock & multi-angle ramp pushes | `1.6m` concrete dock, 3 wide ramps (N/C/S), 2 dock containers, cargo crates |

- **Spawn Points:** 12 balanced `SpawnPoint` markers distributed across all 5 zones (`3` Warehouse, `3` Generator Station, `2` Container Yard, `2` Loading Dock, `2` Central Yard flanks).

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
