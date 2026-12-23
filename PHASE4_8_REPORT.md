# VECTOR STRIKE — Phase 4.8 Implementation & Validation Report
## Online Matchmaking & Room Discovery

## 1. Supabase Schema & Migration Status
- **Project:** `ryvfhhszpvigezxzvkll` (`https://ryvfhhszpvigezxzvkll.supabase.co`, `vector_strike` schema). Legacy `Relayone` (`krexutburuylfivlkkip`) was not touched.
- **Migration Applied:** `20261223000004_vector_strike_room_discovery.sql` (version `20261223085730`).
  - Reused existing `vector_strike.match_lobbies` (no duplicate table created).
  - Added `server_name`, `udp_port`, `current_players`, `last_heartbeat_at`, indexes (`idx_vs_lobbies_join_code`, `idx_vs_lobbies_heartbeat`), and `SELECT`-only RLS policy for `anon, authenticated` on active, non-expired rooms (`last_heartbeat_at > now() - interval '90 seconds'`).
  - Writes remain restricted to `service_role` on dedicated server infrastructure; no `service_role` keys are present in the Android APK.

## 2. Implemented Systems
- **Dedicated Server Room Registration (`scripts/networking/supabase_server_reporter.gd`, `autoload/network_manager.gd`, `scripts/core/main.gd`):**
  - `register_lobby()`, `update_lobby_state()`, `send_lobby_heartbeat()` (30s health tick), and `close_lobby()` on `shutdown_server()`.
  - `NetworkManager.server_register_client()` enforces `max_players` capacity and rejects full rooms cleanly.
- **Client Room Discovery & Browser (`scripts/matchmaking/matchmaking_service.gd`, `scenes/ui/lobby_menu.tscn`, `scripts/ui/lobby_menu.gd`):**
  - `lookup_room_by_id()` and `fetch_available_rooms()` using the Supabase publishable key, validating against `closed`, `full`, and expired (`>90s` heartbeat) rooms.
  - Added **JOIN BY ID**, **ONLINE ROOMS (DEDICATED SERVERS)** list, **REFRESH**, and **JOIN SELECTED** in `LobbyMenu`, while preserving manual LAN IP + Port + Room ID joining.
- **Parallel Map Workstream (`scenes/maps/dustyard/dustyard.tscn`, `docs/FUTURE_MAPS_PLAN.md`):**
  - Added `CentralCrossBarrier` in `CentralYard` for mid-yard crossfire balance while preserving `180 x 150` dimensions, 5 zones, 12 `SpawnPoint` positions, and `NavigationRegion3D`.
  - Preserved Snow Base, City Arena, and Military Base in `docs/FUTURE_MAPS_PLAN.md`.

## 3. Automated Validation Results (Godot 4.8.stable Headless)
All 9 suites passed after the final edits:
- `tests/phase4_8_matchmaking_test.tscn`: **PASS** (`P48_EXIT=0`, covering room registration, lookup, invalid Room ID, duplicate Room ID, full room, closed room, expired room, server heartbeat, room cleanup, Room Browser filtering, and live ENet connection after lookup)
- `tests/phase1_smoke_test.tscn`: **PASS** (`SMOKE_EXIT=0`)
- `tests/gameplay_regression_test.tscn`: **PASS** (`REG_EXIT=0`)
- `tests/lifecycle_stress_test.tscn`: **PASS** (`LIFE_EXIT=0`)
- `tests/phase4_5_server_combat_test.tscn`: **PASS** (`P45_EXIT=0`)
- `tests/phase4_6_validation_test.tscn`: **PASS** (`P46_EXIT=0`)
- `tests/phase4_7a_room_ux_test.tscn`: **PASS** (`P47A_EXIT=0`)
- `tests/phase4_7b_disconnect_test.tscn`: **PASS** (`P47B_EXIT=0`)
- 3-process ENet integration (`tests/mp_peer_driver.tscn` on UDP `7802`): **PASS** (`[MPServer] PASS`, `[MPClient1] PASS`, `[MPClient2] PASS`)

## 4. Android Debug APK & Remaining Deployment Work
- **APK Path:** `C:\Users\user\OneDrive\Documents\vector-stricke\build\android\vector_strike_debug.apk`
- **APK Size:** `29,886,780` bytes (`APK_EXIT=0`)
- **Pending:** Deploying `build/server/vector_strike_server.x86_64` to a publicly reachable Linux VPS (UDP `7777`) and testing cross-network internet play between physical Android devices.
