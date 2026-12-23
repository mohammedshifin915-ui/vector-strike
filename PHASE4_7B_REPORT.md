# VECTOR STRIKE — Phase 4.7B Disconnect & Leave Handling Report

## 1. Root Causes Identified
1. **Unflushed client/host disconnects (`autoload/network_manager.gd`):** `disconnect_from_match()` closed the `ENetMultiplayerPeer` immediately without sending a reliable leave RPC or polling ENet, forcing the server/peers to wait up to ~30s for ENet's default timeout before `peer_disconnected` fired.
2. **Pause menu exit bypass (`scripts/ui/touch_hud.gd`):** `_on_main_menu_pressed()` transitioned straight to `main_menu.tscn` without calling an explicit `leave_match()` handshake, and `_on_restart_pressed()` erroneously transitioned online matches to `PLAYING_OFFLINE`.
3. **Stale `PlayerManager` entry on despawn (`scripts/maps/arena_map.gd`):** `rpc_despawn_player()` called `queue_free()` without immediately calling `PlayerManager.unregister_player(peer_id, node)`.
4. **Clients stranded on host disconnect (`scripts/maps/arena_map.gd`, `scripts/ui/lobby_menu.gd`):** When the host left or disconnected, remaining clients had no `host_disconnected` handler to return them cleanly to `LobbyMenu` with the departure reason.

## 2. Fixes Implemented
- **`autoload/network_manager.gd`**:
  - Added `leave_match()` to send `server_notify_leave` (client) or `client_host_closed_room` (host), poll ENet, wait one frame, and cleanly disconnect.
  - Added `_notification(NOTIFICATION_WM_CLOSE_REQUEST)` to notify peers on app close.
  - Configured ENet peer timeout (`set_timeout(16, 4000, 8000)`) on `_on_peer_connected` so unexpected Wi-Fi drops / app kills are detected authoritatively by the server.
  - Unified intentional leave and unexpected `peer_disconnected` into idempotent `_handle_server_peer_departure()` which erases `room_players[peer_id]`, logs, broadcasts `_broadcast_room_state()`, and emits `peer_left`.
- **`scripts/maps/arena_map.gd`**:
  - `rpc_despawn_player()` immediately calls `PlayerManager.unregister_player(peer_id, node)` before `node.queue_free()`.
  - Clients connect `NetworkManager.host_disconnected` to cleanly return to `LobbyMenu`.
- **`scripts/ui/touch_hud.gd` & `scripts/ui/lobby_menu.gd`**:
  - `TouchHUD._on_main_menu_pressed()` and `LobbyMenu._on_back_pressed()` now `await NetworkManager.leave_match()`.
  - `TouchHUD._on_restart_pressed()` routes online host restarts to `NetworkManager.host_restart_match()`.
  - `LobbyMenu._ready()` displays `NetworkManager.last_error` (e.g. `"Host left the match."`).

## 3. Automated Test Results (Godot 4.8.stable Headless)
- `tests/phase4_7b_disconnect_test.tscn`: **PASS** (`P47B_EXIT=0`, `server=0 client1=0 client2=0`, verifying all 10 scenarios: 2-client join, intentional leave, server removal, remaining client notification & player count update, character despawn, continued movement & firing, abrupt OS-kill unexpected disconnect cleanup, duplicate-free reconnect, and host disconnect cleanup).
- `tests/phase1_smoke_test.tscn`: **PASS** (`SMOKE_EXIT=0`)
- `tests/gameplay_regression_test.tscn`: **PASS** (`REG_EXIT=0`)
- `tests/lifecycle_stress_test.tscn`: **PASS** (`LIFE_EXIT=0`)
- `tests/phase4_5_server_combat_test.tscn`: **PASS** (`P45_EXIT=0`)
- `tests/phase4_6_validation_test.tscn`: **PASS** (`P46_EXIT=0`)
- `tests/phase4_7a_room_ux_test.tscn`: **PASS** (`P47A_EXIT=0`)
- 3-process ENet integration (`tests/mp_peer_driver.tscn` on UDP `7797`): **PASS** (`[MPServer] PASS`, `[MPClient1] PASS`, `[MPClient2] PASS`)

## 4. Android Debug APK
- **Path:** `C:\Users\user\OneDrive\Documents\vector-stricke\build\android\vector_strike_debug.apk`
- **Size:** `29,865,876` bytes (`APK_EXIT=0`)
- **Physical Two-Phone Verification:** Pending manual testing on both Android phones.
