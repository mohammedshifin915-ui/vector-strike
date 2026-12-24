# VECTOR STRIKE — PHASE 5.8 IMPLEMENTATION PLAN: LOOT SYSTEM & WEAPON EXPANSION

**Project:** VECTOR STRIKE  
**Engine:** Godot 4.8 Stable (GL Compatibility)  
**Branch:** `main`  
**Scope:** Scalable Weapon Registry & Expansion, Server-Authoritative Death Loot System, Multiplayer Loot Sync, and Android Loot Interaction UI.

---

## 1. Audit Summary
- **Weapons (`WeaponData`, `WeaponController`):** Currently 3 weapons (`assault_rifle`, `pistol`, `shotgun`) configured via `.tres` resources on `Player/WeaponController.weapon_loadout`. `WeaponController` tracks `_mag_ammo` and `_reserve_ammo` arrays, handles switching, firing, reloading, recoil, and `bind_socket`.
- **Death & Respawn (`PlayerController._on_died`, `_respawn`):** Authoritative death runs on server/offline host, triggers `HealthComponent.died`, and respawns after `respawn_delay` (`3.0s`).
- **HUD (`TouchHUD`):** Shows `WeaponName`, `AmmoLabel`, `SwitchButton`, `ReloadButton`, `FireButton`, `AimButton`, `MedkitButton`.

---

## 2. Weapon Registry & Expansion (`scripts/weapons/weapon_registry.gd`)
- Expand `WeaponData.WeaponType` to include:
  - `ASSAULT_RIFLE` (`assault_rifle` — VX-47 RIFLE)
  - `PISTOL` (`pistol` — P-9 TACTICAL)
  - `SHOTGUN` (`shotgun` — M12 BREACHER)
  - `SMG` (`smg_viper` — VIPER-9 SMG: high fire-rate close-quarters submachine gun)
  - `SNIPER` (`sniper_vanguard` — VANGUARD-50 SNIPER: high-damage long-range bolt-action rifle)
  - `MARKSMAN` (`m80_marksman` — M80 7.62 MARKSMAN: semi-auto heavy 7.62mm battle/marksman rifle bridging AR and Sniper)
- Add `hud_icon: Texture2D` and `max_slots` (`3` carried weapon slots per player) support.
- Create dedicated procedural 3D weapon model scenes (`.tscn` with detailed multi-part receiver, barrel, stock, scope/magazine, rail, and `MuzzleFlash` node) for `smg_viper`, `sniper_vanguard`, and `m80_marksman`, plus procedural `.wav` firing SFX (`sfx_smg.wav`, `sfx_sniper.wav`, `sfx_m80.wav`) and crisp weapon HUD icons (`icon_wpn_*.png`).
- **Inventory Capacity & Replacement:** `WeaponController` supports `MAX_SLOTS = 3`:
  - Picking up a weapon the player already carries **replenishes its reserve ammo** (up to a cap).
  - Picking up a new weapon when `< MAX_SLOTS` adds it to a new slot and switches to it.
  - Picking up a new weapon when `== MAX_SLOTS` replaces the currently active slot (and drops/consumes cleanly without duplicating).

---

## 3. Death Loot System (`scripts/loot/loot_drop.gd`, `scripts/loot/loot_manager.gd`)
- **Death Drop Creation:** When a player or bot dies (`PlayerController._on_died` on server / offline authority), `LootManager` spawns a `LootDrop` at the victim's ground position containing:
  - The victim's carried weapons (`weapon_id`, `mag_ammo`, `reserve_ammo`) — deduplicated per death event (`_loot_dropped_for_death` guard so a single death never spawns duplicate loot).
- **3D Visuals & Lifetime:**
  - `LootDrop` renders a detailed 3D tactical weapon crate / ground weapon silhouette + glowing beacon ring (hidden on `is_dedicated_server`) + `Area3D` pickup sensor (`radius = 2.6m`).
  - Lifetime management: auto-expires after `30.0s` (`LIFETIME_SEC`) and cleans up on scene change / match restart.
- **Server-Authoritative Multiplayer Sync:**
  - Server assigns unique `loot_id: int` and broadcasts `client_spawn_loot(loot_id, pos, items)`.
  - Client presses Interact/Pickup -> calls `server_request_pickup_loot.rpc_id(1, loot_id, item_index)`.
  - Server validates: loot exists, `item_index` valid, not already claimed (`claimed` guard prevents 2 players collecting the same item), player is alive and within pickup distance (`<= 3.8m`).
  - Server applies weapon/ammo to the player's `WeaponController`, syncs updated loadout/ammo to the player (`client_sync_weapon_inventory`), and broadcasts `client_update_loot` / `client_remove_loot` to all peers.
  - Handles player disconnects & respawns safely (cannot pick up while dead).

---

## 4. Loot Interaction UI (`TouchHUD`)
- Add a clean `LootPanel` + `LootButton` (`PICK UP` / weapon list with ammo counts & replacement hint when inventory is full) in `TouchHUD` that appears automatically when a local alive player enters a `LootDrop` radius and hides immediately when moving away, dying, or when loot is collected.

---

## 5. Verification Plan
- Create `tests/phase5_8_loot_weapons_test.tscn` & `.gd` testing:
  - `WeaponRegistry` (all 6 weapons: AR, Pistol, Shotgun, SMG, M80 Marksman, Sniper; models, SFX, icons, stats).
  - Death loot drop creation on player/bot death & duplicate-drop prevention.
  - Loot pickup: ammo replenishment for owned weapon, adding new weapon, slot replacement at `MAX_SLOTS = 3`.
  - Duplicate-pickup prevention (claiming same item twice fails).
  - Loot lifetime expiration cleanup.
  - Compatibility across DUSTYARD, SNOW BASE, CITY ARENA, MILITARY BASE, TDM, and FFA.
- Run all existing regression suites (22 existing + Phase 5.8 = 23 suites) + 3-process ENet test.
- Export fresh `build/android/vector_strike_debug.apk`, write `PHASE5_8_IMPLEMENTATION_REPORT.md`, commit & push to `origin/main`.
