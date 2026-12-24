# VECTOR STRIKE — Phase 5.9.1 Character Asset Plan

**Engine:** Godot 4.8 Stable  
**Platform:** Android (GL Compatibility)  
**Authoring Pipeline:** MakeHuman Community 1.3.0 (Headless Python 3.7.6) → Blender 3.6.23 (`-b --factory-startup`) → Godot 4.8 (`SkeletonProfileHumanoid` `BoneMap`)

## Objectives
1. Replace SWAT/Bot placeholder usage in `CharacterRegistry` with **6 distinct realistic human operators** (3 Male, 3 Female).
2. Preserve the 53-bone `game_engine.mhskel` humanoid rig mapped to `SkeletonProfileHumanoid` via `res://assets/characters/makehuman_game_engine_bonemap.tres`.
3. Optimize for Android (`changeVertexMask` hidden-body culling, `1024px` max skin textures, `512px` max outfit/hair/accessory textures).
4. Preserve `CharacterRegistry`, `CosmeticRegistry`, `CharacterVisual`, `CharacterMenu`, ENet multiplayer synchronization, all 4 maps, TDM, FFA, Death Loot, and all 6 weapons.
