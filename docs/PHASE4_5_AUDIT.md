# VECTOR STRIKE — Phase 4.5 Full Multiplayer Audit

**Audit Date:** 2026-12-23  
**Baseline Commit:** `feb3e293ac7c33c84fff323420bbb10d1caab72f`  
**Engine:** Godot `4.8.stable`

---

## 1. Inspected Systems
- `autoload/network_manager.gd`, `scripts/core/main.gd`, `scripts/networking/dedicated_server_manager.gd`, `scripts/networking/client_network_manager.gd`, `scripts/networking/network_protocol.gd`, `scripts/player/player_controller.gd`, `scripts/maps/arena_map.gd`, `scripts/weapons/weapon_controller.gd`, `scripts/ui/lobby_menu.gd`, `scripts/ui/main_menu.gd`, `export_presets.cfg`.

---

## 2. Findings & Architectural Gaps

1. **Dedicated Server Split-Brain (`main.gd` vs `NetworkManager`):**
   - `Main._boot_dedicated_server()` instantiated `DedicatedServerManager` instead of `NetworkManager.host_room()`. As a result, `NetworkManager.state` remained `DISCONNECTED`, `NetworkManager.is_online_match()` returned `false` in `ArenaMap`, and `room_players` / `server_register_client` / `client_start_match` RPCs were inactive on headless dedicated servers.
   - **Fix:** Route `Main._boot_dedicated_server()` through `NetworkManager.host_room()` with CLI `--port=`, `--max-players=`, and `--room-id=` flags, plus `NOTIFICATION_WM_CLOSE_REQUEST` graceful shutdown.

2. **Missing Linux Headless Dedicated Server Export Preset & Deployment Kit:**
   - `export_presets.cfg` had only `[preset.0]` (`Android`). Linux export templates (`linux_release.x86_64`, `linux_debug.x86_64`) are installed in `%APPDATA%\Godot\export_templates\4.8.stable`.
   - **Fix:** Add `[preset.1]` (`Linux Dedicated Server` with `dedicated_server=true`) and create `deploy/dedicated_server/` with startup script, shutdown instructions, `.env.example`, and firewall/UDP documentation.

3. **Security & Rate-Limiting Hardening:**
   - `NetworkManager` lacked per-IP connection rate limiting, optional `room_id` verification on join, and `server_register_client` duplicate/flood guards.
   - `PlayerController.server_request_fire()` did not bounds-check `slot` against `weapon_loadout.size()` before switching weapons, and `rpc_sync_state()` did not check `vel.is_finite()` / `is_finite(vis_yaw)`.
   - **Fix:** Add IP rate-limiting, `room_id` validation, strict `slot` bounds checks, and finite-value validation.

4. **Lobby UI & Error Reporting:**
   - `LobbyMenu` did not validate `room_id` on join or surface detailed failure reasons (`_last_error`), and needed clean touch-friendly layout verification.
