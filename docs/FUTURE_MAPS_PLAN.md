# VECTOR STRIKE — Future Maps & DUSTYARD Evolution Plan

## 1. DUSTYARD (`arena_01`) — Ongoing Phase 4.5–4.10 Detailing
- **Dimensions & Zones:** Preserved `180 x 150` dimensions, 5 zones (`Warehouse Zone`, `Container Yard`, `Central Yard`, `Generator Station`, `Loading Dock`), `12` balanced `SpawnPoint` markers, and `NavigationRegion3D`.
- **Combat Flow & Cover:**
  - `CentralYard`: `FlankCrateWest`, `FlankCrateEast`, `CentralGantryBeam`, and `CentralCrossBarrier` (Phase 4.8) break long central sightlines for Assault Rifle vs. Shotgun balance.
  - **North/South Lanes:** `NorthLaneBarrier` / `SouthLaneBarrier` (West) paired symmetrically with `NorthLaneCoverCrate` / `SouthLaneCoverCrate` (East), plus Phase 4.10 spawn-exit crates (`NorthSpawnCover`, `SouthSpawnCover`).
  - **West/East Flanks (Phase 4.9):** `WestFlankBarrier` (`-56, 0, 0`) and `EastFlankBarrier` (`56, 0, 0`) provide spawn-exit cover and prevent spawn-to-spawn sniping along the outer perimeter.
- **Android Optimization:** Zero extra real-time lights; shared modular materials (`mat_concrete.tres`, `mat_weathered_steel.tres`) and `visibility_range_end` LOD culling.

---

## 2. Planned Future Arenas (Roadmap)

### `arena_02` — Snow Base (Arctic Research Outpost)
- **Target Size:** `180 x 150` | **Status:** Design & Greybox Spec Ready
- **Layout & Flow:** Central heated research bunker with two side entrances, elevated snow-ridge flank paths, and a recessed helipad hub for high-risk power-position fights.
- **Cover & Spawns:** 12 perimeter spawns tucked behind snow berms and cargo sleds; insulated crate clusters inside the bunker.
- **Android Performance:** Shared snow/ice/steel materials, distance fog (`visibility_range_end = 95`), baked directional light, single shadow-casting sun.

### `arena_03` — City Arena (Neo-Industrial Courtyard)
- **Target Size:** `200 x 160` | **Status:** Greybox Blockout Planned
- **Layout & Flow:** Multi-story storefront facades framing a central plaza, connected by two overhead skybridges and narrow flanking alleys for close-quarters Shotgun/Pistol play.
- **Cover & Spawns:** Concrete planters, delivery vans (static box colliders), and kiosks; 12–16 spawns distributed across 4 corner courtyards.
- **Android Performance:** Strict draw-call budget (`< 120` batches), merged static building blocks, no interior dynamic point lights.

### `arena_04` — Military Base (Fortified Airfield Hangar)
- **Target Size:** `220 x 180` | **Status:** Concept & Lane Design Planned
- **Layout & Flow:** Dual opposing aircraft hangars separated by an open tarmac, with a central radar-tower catwalk offering overwatch at the cost of exposed approaches.
- **Cover & Spawns:** Sandbag walls, fuel barrels, and armored transport hulls forming staggered push lanes; 12–16 spawns behind hangar blast doors.
- **Android Performance:** Texture atlas sharing across hangar walls and tarmac props, aggressive LOD on distant perimeter fencing.
