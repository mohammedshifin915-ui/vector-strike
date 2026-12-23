# VECTOR STRIKE — Two-Android-Device Physical Testing Procedure

## Prerequisites
- Dedicated Server running (`./deploy/dedicated_server/start_server.sh` or `godot --headless --server --port=7777`) on a LAN/WAN host reachable via UDP `7777`.
- `build/android/vector_strike_debug.apk` installed on **Device A** and **Device B** (`adb install -r build/android/vector_strike_debug.apk`).

## Step-by-Step Verification Checklist
1. **Device A:** Launch VECTOR STRIKE -> `Pause` -> `MAIN MENU` -> `ONLINE LOBBY`.
2. **Device A:** Enter server IP, UDP port `7777`, Room ID `VS-DEDICATED`, tap **JOIN ROOM** -> confirm Status `Connected` and Device A appears in Player List.
3. **Device B:** Repeat steps 1–2 -> confirm both Device A and Device B appear in the same Player List.
4. **Ready & Start:** Both devices tap **READY**; host (or dedicated server auto-in-match) loads **DUSTYARD**.
5. **Movement & Camera:** Both devices move with left joystick, rotate camera, and jump — verify smooth remote interpolation and animations.
6. **Combat & Damage:** Device A aims and fires at Device B — verify hitmarker, authoritative HP decrease, death animation + `DeathOverlay` countdown at `0 HP`, and automatic respawn at a `SpawnPoint` with `100 HP`.
7. **Disconnect & Reconnect:** Toggle Wi-Fi off/on (or tap Back -> Join Room) on Device B — verify Device A sees Device B despawn and cleanly respawn on reconnect.
