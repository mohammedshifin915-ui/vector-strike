# VECTOR STRIKE — Dedicated Server Deployment Guide

## 1. Build Linux Headless Server Binary
From the project root using Godot `4.8.stable`:
```bash
godot --headless --path . --export-release "Linux Dedicated Server" "build/server/vector_strike_server.x86_64"
```

## 2. Firewall & Public UDP Port Requirements
ENet uses **UDP** (not TCP). On your cloud VM / container / router:
- Allow **inbound UDP** on port `7777` (or your configured `PORT`).
- Allow **outbound UDP** for ENet replies.
- Example (`ufw` on Ubuntu/Debian):
  ```bash
  sudo ufw allow 7777/udp
  ```

## 3. Startup
```bash
cd deploy/dedicated_server
cp server.env.example server.env
chmod +x start_server.sh ../../build/server/vector_strike_server.x86_64
./start_server.sh
```

## 4. Graceful Shutdown
Send `SIGTERM` or `SIGINT` (`Ctrl+C` or `kill -TERM <pid>`). `Main._notification(NOTIFICATION_WM_CLOSE_REQUEST)` calls `NetworkManager.shutdown_server()` and exits cleanly.

## 5. Connecting from Android Clients
1. Open VECTOR STRIKE -> **ONLINE LOBBY**.
2. Enter the server's public IP/hostname in **Server IP**.
3. Enter `7777` in **Port** and `VS-PUBLIC-01` (or leave blank) in **Room ID**.
4. Tap **JOIN ROOM**.
