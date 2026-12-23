# VECTOR STRIKE — Phase 4.10 Public Dedicated Server Deployment Guide

> **Deployment Status:** Server binary (`build/server/vector_strike_server.x86_64`, `78,309,056` bytes), startup script (`deploy/dedicated_server/start_server.sh`), and `systemd` unit (`deploy/dedicated_server/vector-strike-server.service`) are ready. **No public VPS has been provisioned or purchased yet.**

---

## 1. Public Endpoint & NAT Architecture
- **Dedicated Server Role:** Runs on a Linux x86_64 VPS with a **public IPv4 address** and inbound/outbound **UDP port 7777** open.
- **Why Public VPS is Required Across Networks:** Mobile carriers and home routers use NAT/CGNAT, blocking unsolicited inbound UDP traffic to phones. When both phones connect outbound to a public VPS, ENet UDP works across Wi-Fi and mobile data without a relay.
- **Endpoint Validation (`NetworkProtocol.is_valid_public_endpoint`):** Rejects empty, `localhost`, `127.0.0.1`, `0.0.0.0`, `169.254.*`, `10.*`, `192.168.*`, and `172.16.0.0/12` addresses so a server never registers an unreachable private/loopback IP into Supabase `match_lobbies`.

---

## 2. Step-by-Step Linux VPS Setup
1. Provision an Ubuntu 22.04/24.04 or Debian 12 x86_64 VPS with a public IPv4.
2. Open **UDP 7777** in the cloud firewall/Security Group AND OS firewall:
   ```bash
   sudo ufw allow 7777/udp
   ```
3. Copy `build/server/vector_strike_server.x86_64` and `deploy/dedicated_server/*` to `/opt/vector-strike/`.
4. Configure `/opt/vector-strike/deploy/dedicated_server/server.env`:
   ```env
   PORT=7777
   MAX_PLAYERS=8
   ROOM_ID=VS-PUBLIC-01
   SERVER_NAME="VECTOR STRIKE PUBLIC"
   PUBLIC_ADDRESS=<YOUR_VPS_PUBLIC_IPV4>
   SUPABASE_URL=https://ryvfhhszpvigezxzvkll.supabase.co
   SUPABASE_SERVICE_ROLE_KEY=<YOUR_SERVER_ONLY_SERVICE_ROLE_KEY>
   ```
5. Install and start the `systemd` service:
   ```bash
   sudo cp /opt/vector-strike/deploy/dedicated_server/vector-strike-server.service /etc/systemd/system/
   sudo systemctl daemon-reload
   sudo systemctl enable --now vector-strike-server
   journalctl -u vector-strike-server -f
   ```

---

## 3. Lifecycle, Heartbeat & Security Summary
- **Startup:** Registers/upserts room in `vector_strike.match_lobbies` (`on_conflict=join_code`).
- **Heartbeat:** Sends `last_heartbeat_at`, `current_players`, and `status` (`waiting` / `full` / `in_match`) every `30s`; clients and RLS hide/reject rooms older than `90s`.
- **Shutdown:** `SIGTERM` triggers `NetworkManager.shutdown_server()` -> `close_lobby()` (`status = 'closed'`).
- **Authoritative Combat & Validation:** Server validates sender peer ID, alive state, finite rays, origin proximity (`<= 3.5m`), weapon slot, fire-rate cooldown (`_server_next_fire_msec`), room capacity, and IP connect rate limiting (`2.0s`).
