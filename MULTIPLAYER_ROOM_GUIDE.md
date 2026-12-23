# VECTOR STRIKE — Multiplayer Room Creation & Joining Guide (Phase 4.7A)

> Updated for **Phase 4.7A** (`autoload/network_manager.gd`, `scripts/ui/lobby_menu.gd`, `scenes/ui/lobby_menu.tscn`, `scripts/core/main.gd`).

---

## 1. Feature Status Summary

| Capability | Status | Actual Implementation |
|---|---|---|
| **Create Room (Listen-Server Host)** | **Implemented** | `LobbyMenu._on_create_pressed()` calls `NetworkManager.host_room()`, starting an ENet UDP server on the host device (`peer_id = 1`). |
| **Auto Room ID + Copy Room ID** | **Implemented** | Generates `VS-XXXX` if blank, displays it prominently with LAN IP and port in `RoomInfoLabel`, and enables **COPY ID** (`DisplayServer.clipboard_set`). |
| **Player Name Input** | **Implemented** | `PlayerNameInput` updates `PlayerManager.local_profile["display_name"]` before hosting or joining. |
| **LAN IP Detection & Display** | **Implemented** | `NetworkManager.get_local_lan_ip()` detects the host's private LAN IPv4 address and displays `LAN: <ip>:<port>` in the lobby banner. |
| **Join Room via IP + Port (+ Room ID)** | **Implemented** | `LobbyMenu._on_join_pressed()` and `NetworkManager.join_room()` validate IP, port (`1..65535`), and Room ID, then connect over ENet UDP. |
| **Ready-Gated Match Start** | **Implemented** | `NetworkManager.are_all_players_ready()` and `host_start_match()` prevent starting until all connected players are `READY`. |
| **Join by Room ID Lookup (Dedicated Server)** | **Implemented** | `MatchmakingService.lookup_room_by_id()` queries `vector_strike.match_lobbies` via Supabase publishable key and connects over ENet (**JOIN BY ID**). |
| **Online Room Browser** | **Implemented** | `MatchmakingService.fetch_available_rooms()` populates `ONLINE ROOMS` with active, non-expired, non-full dedicated server rooms (**REFRESH** / **JOIN SELECTED**). |
| **Public Internet Server Deployment** | **Not Deployed** | `build/server/vector_strike_server.x86_64` is built locally, but no public VPS is deployed yet. Cross-network internet play awaits VPS deployment. |

---

## 2. How to Reach the Online & LAN Lobby

1. Launch **VECTOR STRIKE** (currently boots into offline **DUSTYARD**).
2. Tap **PAUSE** → **MAIN MENU**.
3. Tap **ONLINE LOBBY**.

---

## 3. Host — Create Room Instructions

1. Enter your callsign in **Player Name**.
2. Select capacity (`2 Players`, `4 Players`, or `8 Players`).
3. *(Optional)* Enter a custom **Room ID** (no spaces), or leave it blank for an automatic `VS-XXXX` code.
4. Tap **CREATE ROOM**.
5. The lobby banner displays your **Room ID**, **LAN IP:Port** (e.g. `192.168.1.42:7777`), and **Players (`1 / 2`)**.
6. Tap **COPY ID** if needed and share your **LAN IP**, **Port (`7777`)**, and **Room ID** with joining players.
7. Once all players in the list show **READY**, tap **START MATCH** to launch **DUSTYARD**.

---

## 4. Client — Join Room Instructions

1. Enter your callsign in **Player Name**.
2. Enter the host's **Server IP** (e.g. `192.168.1.42` on the same Wi-Fi), **Port** (`7777`), and **Room ID** (e.g. `VS-4821`).
3. Tap **JOIN ROOM**.
4. Clear error messages are shown in `StatusLabel` for invalid IP, out-of-range port, spaces in Room ID, connection timeout, or Room ID mismatch.
5. Once connected, tap **READY** and wait for the host to press **START MATCH**.

---

## 5. Two-Android-Phone LAN Testing Workflow

1. Connect **Phone A** and **Phone B** to the **same Wi-Fi network** (with AP/client isolation disabled).
2. **Phone A**: Open **ONLINE LOBBY**, set **Player Name**, select `2 Players`, tap **CREATE ROOM**. Note the **LAN IP**, **Port (`7777`)**, and **Room ID** shown in the banner.
3. **Phone B**: Open **ONLINE LOBBY**, set **Player Name**, enter Phone A's **LAN IP**, **Port `7777`**, and **Room ID**, then tap **JOIN ROOM**.
4. Verify both players appear in `PlayerList`. Both players ensure their status is **READY**.
5. **Phone A**: Tap **START MATCH**. Both phones load **DUSTYARD**.
6. Verify independent movement, remote player synchronization, firing, server-validated damage, death, and respawn.
7. **Leave / Disconnect Verification (Phase 4.7B):**
   - **Phone B leaves (`PAUSE → MAIN MENU`):** Phone B immediately sends `server_notify_leave`, Phone A despawns Phone B's avatar and updates room count, and Phone A continues moving and fighting normally.
   - **Phone A (Host) leaves (`PAUSE → MAIN MENU` or `BACK`):** Phone A broadcasts `client_host_closed_room`, and Phone B safely returns to **ONLINE & LAN LOBBY** displaying `"Host left the match."`.

---

## 6. Local Wi-Fi vs. Public Internet Requirements

- **Local Wi-Fi (LAN):** Works directly between two Android devices without an external server.
- **Public Internet (Different Networks):** Requires deploying `vector_strike_server.x86_64` to a publicly reachable Linux host with **UDP 7777** open, and (for Room-ID-only joining) implementing Supabase lobby discovery.
