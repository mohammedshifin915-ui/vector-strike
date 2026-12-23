# VECTOR STRIKE — Phase 4.8 Implementation Plan
## Online Matchmaking & Room Discovery

### 1. Audit Findings (Existing Architecture)
- **Supabase Project:** `ryvfhhszpvigezxzvkll` (`https://ryvfhhszpvigezxzvkll.supabase.co`, `vector_strike` schema exposed and verified). Legacy `Relayone` (`krexutburuylfivlkkip`) is untouched.
- **Existing Reusable Table (`vector_strike.match_lobbies`):**
  Already exists in `20261222000001_vector_strike_foundation.sql` with `id`, `game_mode`, `region`, `is_private`, `join_code` (`unique`), `host_player_id`, `server_endpoint`, `status`, `max_players`, and `created_at`.
  - **Gap:** Needs `server_name`, `udp_port`, `current_players`, `last_heartbeat_at`, `'waiting' | 'in_match' | 'full' | 'closed'` status values, and a read-only (`SELECT`) RLS policy for `anon, authenticated` so unauthenticated Android guest clients can discover non-expired rooms using only the publishable key.
- **Existing `MatchmakingService` (`scripts/matchmaking/matchmaking_service.gd`):** Currently a Phase 1 queue stub (`request_match`, `cancel_match`). Needs REST room lookup (`lookup_room_by_id`), public room browser listing (`fetch_available_rooms`), validation against `full`/`closed`/`expired` rooms, and an offline/local test registry mode for deterministic headless testing.
- **Existing `SupabaseServerReporter` (`scripts/networking/supabase_server_reporter.gd`):** Already isolated to `GameStateManager.is_dedicated_server == true` and reads `SUPABASE_URL` + `SUPABASE_SERVICE_ROLE_KEY` exclusively from server OS environment variables. Needs `register_lobby`, `update_lobby_state`, `send_lobby_heartbeat`, and `close_lobby`.
- **Existing `NetworkManager` & `LobbyMenu`:** Preserve working ENet listen-server LAN flow (`CREATE ROOM`, manual IP + Port + Room ID `JOIN ROOM`, Ready-gating, disconnect/host-leave cleanup).

### 2. Implementation Stages
1. **Additive Supabase Migration (`20261223000004_vector_strike_room_discovery.sql`):**
   - Extend `vector_strike.match_lobbies` with `server_name`, `udp_port`, `current_players`, `last_heartbeat_at`, and Room Discovery status constraint (`waiting`, `in_match`, `full`, `closed`, plus existing `open`, `starting`, `in_progress`).
   - Add `SELECT`-only RLS policy for `anon, authenticated` on active, non-expired rooms (`last_heartbeat_at > now() - interval '90 seconds'`). Keep all `INSERT`/`UPDATE`/`DELETE` restricted to `service_role` (or authenticated hosts on their own open lobbies).
2. **Dedicated Server Room Registration & Heartbeat:**
   - Extend `SupabaseServerReporter` with `register_lobby()`, `update_lobby_state()`, `send_lobby_heartbeat()`, and `close_lobby()`.
   - Wire `NetworkManager` dedicated server lifecycle (`host_room`, `_on_peer_connected`, `_handle_server_peer_departure`, `host_start_match`, `host_return_to_lobby`, `shutdown_server`, 30s health tick) to keep `match_lobbies` synchronized.
3. **Client Room ID Lookup & Online Room Browser:**
   - Upgrade `MatchmakingService` with `lookup_room_by_id()`, `fetch_available_rooms()`, capacity/status/expiry validation, and publishable-key-only config (`SUPABASE_URL` + `PUBLISHABLE_KEY`).
   - Upgrade `LobbyMenu` with:
     - **Join by Room ID** action (`FIND & JOIN BY ID`) that looks up the room via `MatchmakingService` and connects through ENet.
     - **Online Rooms** browser list showing `Room ID | Server Name | Players/Max | Status` + **REFRESH** + **JOIN SELECTED**, filtering out closed, expired, and full rooms.
     - Preserve manual `Server IP + Port + Room ID` LAN fallback intact.
4. **Parallel Map Development (DUSTYARD & Roadmap):**
   - Continue DUSTYARD (`180 x 150`) combat flow & cover balancing (`CentralYard` tactical cover refinements) while preserving 5 zones, 12 spawns, and navmesh.
   - Update `docs/FUTURE_MAPS_PLAN.md` for Snow Base, City Arena, and Military Base.
5. **Testing & Delivery:**
   - Create `tests/phase4_8_matchmaking_test.gd` & `.tscn` covering all 10 matchmaking scenarios + ENet connection after lookup.
   - Run all existing regression suites + 3-process ENet test + Phase 4.8 suite.
   - Build fresh Android debug APK, update `MULTIPLAYER_ROOM_GUIDE.md`, create `PHASE4_8_REPORT.md`, commit, and push to `origin/main`.
