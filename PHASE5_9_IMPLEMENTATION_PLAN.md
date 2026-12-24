# VECTOR STRIKE — PHASE 5.9 IMPLEMENTATION PLAN
## Character System, Customization & Weapon Visual Polish

**Engine:** Godot 4.8 Stable (GL Compatibility)  
**Platform:** Android + Headless Linux Server  
**Baseline Commit:** `07f6814485d6b8c6290d16bb0ec5b2a82d8c7eae`

---

## 1. Audit Summary & Honest Asset Assessment
- **Existing Character Pipeline:** `CharacterVisual` loads `swat_operator.glb` or `bot_trooper.glb` (rigged humanoid `Skeleton3D` with `quaternius_modular_bonemap.tres` and `humanoid_combat_anims.res`), attaches `WeaponSocket` to `RightHand`, and drives layered upper/lower-body animations + Crouch/Prone postures.
- **Asset Limitation (Transparent Disclosure):** No external 3D modeling tool (e.g., Blender) or external `.glb` character pack is available in this environment to sculpt new high-poly male/female facial `.glb` meshes from scratch. Per Phase 5.9 rules, we will NOT substitute primitive-box mannequins; instead, we will build the full scalable Character & Cosmetic architecture using the existing rigged humanoid `.glb` rigs (`swat_operator.glb` and `bot_trooper.glb`) with distinct silhouette/proportion profiles, multi-surface outfit materials, and bone-attached 3D accessories, and document where drop-in male/female `.glb` character files plug into `CharacterRegistry`.
- **Sniper Vanguard Size Bug Root Cause:** `weapon_sniper.tres`, `weapon_m80.tres`, and `weapon_smg.tres` used `WeaponData`'s default `model_scale = Vector3(50, 50, 50)` and `model_rotation_deg = Vector3(0, 90, 0)`, making `sniper_vanguard.tscn` (`~0.049m` raw) render at `~2.45m` long (taller than the character) and rotated sideways, whereas `assault_rifle.glb`, `pistol.glb`, and `shotgun.glb` use `Vector3(0.5, 0.5, 0.5)`.

---

## 2. Milestones
1. **Weapon Visual Scale & Grip Polish:**
   - Update `weapon_sniper.tres`, `weapon_m80.tres`, and `weapon_smg.tres` (`model_scale`, `model_offset`, `model_rotation_deg`) so all 6 weapons have realistic third-person proportions in `RightHand` without changing gameplay balance (`damage`, `fire_rate`, `recoil`).
2. **Character & Cosmetic Registries + Persistence:**
   - `scripts/characters/character_registry.gd` (`CharacterRegistry`): 4 distinct operator profiles (2 Male: `op_vanguard_m`, `op_ghost_m`; 2 Female: `op_valkyrie_f`, `op_nova_f`) with base rigged model, silhouette scale, skin/hair/armor palette, and bio.
   - `scripts/characters/cosmetic_registry.gd` (`CosmeticRegistry`): Modular outfits (Tactical Jackets, Military Shirts, Pants, Boots colorways) + bone-attached Accessories (Helmets, Caps, Masks, Glasses, Backpacks, Tactical Vests).
   - `ConfigManager` / `PlayerManager` persistence (`[character]` section: `character_id`, `outfit_id`, `head_acc`, `face_acc`, `back_acc`, `vest_acc`).
3. **Main Menu Character Customization Screen:**
   - Add `CHARACTER` button to `MainMenu` (`scenes/ui/main_menu.tscn` & `scripts/ui/main_menu.gd`).
   - Create `scenes/ui/character_menu.tscn` & `scripts/ui/character_menu.gd`: interactive rotatable 3D `SubViewport` preview (`CharacterVisual` + touch/mouse drag rotation), Male/Female character selector, Outfit & Accessory tabs/buttons, Equipped summary, and `BACK` / `SAVE & EQUIP`.
4. **In-Game & Multiplayer Synchronization:**
   - Apply selected character & cosmetics in `CharacterVisual.apply_customization(cfg)` during offline matches (TDM & FFA) and online LAN matches.
   - Sync player customization dictionary in `NetworkManager` (`room_players[peer_id]["customization"]`) and `ArenaMap.rpc_spawn_player` so all remote peers render the exact selected character, outfit, and accessories.
5. **Testing, APK Export, Report, Commit & Push:**
   - Create `tests/phase5_9_character_system_test.tscn` & `.gd` covering all 13 required checks.
   - Run all 24 regression suites + 3-process ENet test.
   - Export fresh `build/android/vector_strike_debug.apk`, write `PHASE5_9_IMPLEMENTATION_REPORT.md`, commit & push to `origin/main`.
