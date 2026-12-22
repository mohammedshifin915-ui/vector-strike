# VECTOR STRIKE — Multiplayer Architecture

## 1. Server-Authoritative Model

VECTOR STRIKE uses **Godot Dedicated Servers** (`--headless --server`) for all real-time match simulation. Supabase is used strictly for authentication, profiles, matchmaking coordination, and persistent stats—never for 60 Hz gameplay simulation.

### Role Separation
- **Dedicated Server (`DedicatedServerManager` + `MatchManager`):**
  - Owns `ENetMultiplayerPeer` server socket (default UDP `7777`, configurable via `--port=`).
  - Validates peer connections/disconnections and input payloads (`NetworkProtocol.is_valid_move_input`).
  - Runs authoritative `MatchManager` lifecycle (`WAITING_FOR_PLAYERS -> COUNTDOWN -> IN_PROGRESS -> POST_MATCH`).
  - Will compute authoritative damage, kills, respawns, and submit signed match results to Supabase in Phase 2+.
- **Game Client (`ClientNetworkManager` + `PlayerController`):**
  - Sends movement/aim/action inputs.
  - Interpolates remote player states via `apply_sync_state()`.
  - Never decides authoritative damage, kills, or final scores.

### Supported & Planned Modes
- `NetworkProtocol.GameMode.DEATHMATCH`
- `NetworkProtocol.GameMode.TEAM_DEATHMATCH`
- Private rooms & public matchmaking via `MatchmakingService` + Supabase `match_lobbies`.
