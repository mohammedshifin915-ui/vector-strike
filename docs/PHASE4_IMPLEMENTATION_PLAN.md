# VECTOR STRIKE — Phase 4: Online Multiplayer Foundation Plan

**Engine:** Godot 4.8 (`ENetMultiplayerPeer`)  
**Platform:** Android (Landscape) + Headless Dedicated Server  
**Supabase Project:** `ryvfhhszpvigezxzvkll` (`https://ryvfhhszpvigezxzvkll.supabase.co`)

---

## 1. Architecture Selected
1. **Real-Time Simulation (`ENetMultiplayerPeer`):**
   - Server-authoritative simulation (`DedicatedServerManager` / `NetworkManager`) at `20 Hz` state snapshots (`NetworkProtocol.SNAPSHOT_RATE_HZ`).
   - Clients send movement/aim state and fire requests; **only the server** validates raycast hits via `CombatResolver`, applies `HealthComponent` damage, and triggers respawns.
2. **Backend & Persistence (Supabase):**
   - `SupabaseClient` handles Auth, profiles, lobby metadata (`vector_strike.match_lobbies`), and leaderboard reads—never 20–60 Hz movement polling and never embedding `service_role` keys in Android builds.
3. **Deployment Requirements for Production Online:**
   - Host the Godot headless dedicated server (`godot --headless --server --port=7777`) on a reachable UDP-enabled VM/container with public IP/DNS.
   - Configure `SUPABASE_URL` and `SUPABASE_PUBLISHABLE_KEY` at runtime for live account/lobby persistence.

---

## 2. Staged Implementation
1. **Phase 4.1 (`autoload/network_manager.gd`):** Unified Host/Join/Dedicated lifecycle, connection states, timeout watchdog (`8s`), room roster (`2`/`4`/`8` capacity), ready states, disconnect/reconnect handling, and cleanup on `SceneManager.scene_changing`.
2. **Phase 4.2 (Player Sync):** Remote player spawning via `ArenaMap`, 20 Hz state snapshots, smooth interpolation on remote peers, and `CharacterVisual` animation sync without degrading local joystick responsiveness.
3. **Phase 4.3 (Combat Sync):** Server-authoritative `request_fire_rpc` (anti-cheat origin & cooldown validation), `CombatResolver` hit validation, synchronized health/damage, reload, weapon switching, death, and respawn.
4. **Phase 4.4 (Lobby UI & Map Workstream):** `scenes/ui/lobby_menu.tscn` (Create Room, Join by Room ID/Endpoint, Player List, Ready, Host Start, `2/4/8` capacity) + DUSTYARD environmental detailing + future map planning.
