# VECTOR STRIKE — Phase 4.9 Cross-Network Test Plan & Report Template

## Test Matrix

| # | Scenario | Expected Behavior | Status |
|---|---|---|---|
| 1 | **Two Android devices on same Wi-Fi (LAN)** | Phone A hosts (`CREATE ROOM`), Phone B joins via Phone A's LAN IP + `7777` + Room ID, both Ready, Start Match -> DUSTYARD sync, movement, firing, damage, respawn. | *Pending / Verified in 4.7A-B* |
| 2 | **Two Android devices on different networks (Public VPS)** | Phone A (Wi-Fi) and Phone B (Mobile Data) both see the room in **ONLINE ROOMS** or join via **JOIN BY ID** -> connect to public VPS UDP `7777` -> full match gameplay. | **Pending Public VPS Deployment** |
| 3 | **Host / server restart** | Server restarts with same `ROOM_ID`; `on_conflict=join_code` upsert revives room cleanly with no duplicate active lobby records. | *Automated (4.9)* / **Pending VPS** |
| 4 | **Client disconnect & reconnect** | Client leaves (`PAUSE -> MAIN MENU`) or loses Wi-Fi -> server despawns player, updates `current_players`, client rejoins cleanly without duplicate nodes. | *Automated (4.7B)* / **Pending VPS** |
| 5 | **Full room joining** | When `current_players == max_players`, room is marked `full` (hidden from browser, rejected by `lookup_room_by_id` and `server_register_client`). | *Automated (4.8)* / **Pending VPS** |
| 6 | **Server shutdown while clients connected** | `SIGTERM` triggers `close_lobby()` (`status = 'closed'`) and notifies clients to return safely to Lobby with clear status message. | *Automated (4.7B/4.8)* / **Pending VPS** |
| 7 | **Network interruption & recovery** | If Supabase is unreachable, Lobby shows `RETRY` and error message while LAN IP join remains 100% functional. | *Automated (4.9)* |
| 8 | **Expired room cleanup** | If server crashes without `SIGTERM`, after `90s` without heartbeat, RLS and `MatchmakingService` hide/reject the stale room as expired. | *Automated (4.8)* / **Pending VPS** |

---

## Execution Verification Template (Keep Tiers Strictly Separated)

- **Tier 1 — Automated Headless Unit/Integration Tests:** `[ ] Pass / [ ] Fail` (Godot version, suite exit codes)
- **Tier 2 — Local Multi-Process ENet Tests:** `[ ] Pass / [ ] Fail` (`mp_peer_driver.tscn`, `phase4_7b_disconnect_test.tscn`)
- **Tier 3 — Physical LAN Device Tests (Same Wi-Fi):** `[ ] Pass / [ ] Fail / [ ] Not Run` (Device models, APK version)
- **Tier 4 — Public Internet Multiplayer Tests (Separate Networks vs. Live VPS):** `[ ] Pass / [ ] Fail / [ ] Not Run` (VPS region/IP, Device A network, Device B network)
