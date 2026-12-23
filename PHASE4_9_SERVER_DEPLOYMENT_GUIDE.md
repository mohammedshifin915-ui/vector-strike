# VECTOR STRIKE — Phase 4.9 Public Dedicated Server Deployment Guide

> **Status:** Deployment-ready Linux headless server binary (`build/server/vector_strike_server.x86_64`) and scripts (`deploy/dedicated_server/`). **No public VPS has been deployed or purchased yet.**

---

## 1. Prerequisites (Linux Host)
- Ubuntu 22.04 / 24.04 LTS or Debian 12 x86_64 VPS with a **public IPv4 address**.
- Inbound and outbound **UDP** traffic allowed on port `7777` (or your configured `PORT`).
- Minimum recommended specs: 1–2 vCPU, 1–2 GB RAM, 5 GB disk.

## 2. Firewall Configuration (UDP Port 7777)
ENet uses **UDP** (not TCP). Open UDP `7777` on both the OS firewall and cloud provider Security Group / Firewall rules:
```bash
sudo ufw allow 7777/udp
sudo ufw status
```
If using `iptables` / `nftables` directly, allow inbound/outbound `udp dport 7777`.

## 3. Upload & Configure Server Files
```bash
sudo mkdir -p /opt/vector-strike/build/server /opt/vector-strike/deploy/dedicated_server
# Copy build/server/vector_strike_server.x86_64 and deploy/dedicated_server/* to /opt/vector-strike/
cd /opt/vector-strike/deploy/dedicated_server
cp server.env.example server.env
chmod 600 server.env
chmod +x start_server.sh ../../build/server/vector_strike_server.x86_64
```
Edit `server.env` with your public IPv4 (`PUBLIC_ADDRESS`) and server-only `SUPABASE_SERVICE_ROLE_KEY` (see [SERVER_ENVIRONMENT_CONFIGURATION.md](file:///c:/Users/user/OneDrive/Documents/vector-stricke/SERVER_ENVIRONMENT_CONFIGURATION.md)).

## 4. Startup & Shutdown
- **Manual foreground test:**
  ```bash
  cd /opt/vector-strike/deploy/dedicated_server
  ./start_server.sh
  ```
- **Expected readiness logs:**
  - `[GameStateManager] Running in dedicated server mode.`
  - `[SupabaseServerReporter] Initialized for dedicated server persistence & room registration.`
  - `[SERVER_EVENT] ts=... event=server_started data=...`
  - `[DedicatedServer] READY | name='...' addr=<PUBLIC_IP> port=7777 room=VS-PUBLIC-01 max_players=8 map=res://scenes/maps/dustyard/dustyard.tscn`
- **Graceful shutdown:**
  Send `SIGTERM` or `SIGINT` (`Ctrl+C` or `kill -TERM <pid>`). `Main._notification(NOTIFICATION_WM_CLOSE_REQUEST)` calls `NetworkManager.shutdown_server()`, which closes the lobby in Supabase (`status = "closed"`, `current_players = 0`) and shuts down ENet cleanly.

## 5. Production Process Management (`systemd`)
Install as a `systemd` service (template in `deploy/dedicated_server/README.md`) and monitor logs:
```bash
sudo systemctl enable --now vector-strike-server
journalctl -u vector-strike-server -f
```
Look for `[SERVER_EVENT] ... event=health` every `30s` confirming the process is alive and updating its Supabase `last_heartbeat_at` timestamp (clients filter out rooms whose heartbeat is older than `90s`).

## 6. Troubleshooting
- **Server binds but Android clients time out:** Verify cloud provider Security Group allows **inbound UDP 7777** (not just TCP) and `PUBLIC_ADDRESS` matches the public IPv4.
- **Room not appearing in Online Rooms:** Verify `SUPABASE_URL` and `SUPABASE_SERVICE_ROLE_KEY` are set in `server.env`, check `journalctl` for `[SupabaseServerReporter]`, and confirm `server.env` does not set `is_private=true`.
- **Restarting with same `ROOM_ID`:** `SupabaseServerReporter.register_lobby()` uses PostgREST upsert (`on_conflict=join_code`), so restarting revives/updates the existing row without creating duplicate active records.
