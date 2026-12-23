# VECTOR STRIKE — Server Environment Configuration

Never commit `server.env` or any `SUPABASE_SERVICE_ROLE_KEY` to Git, and never embed `service_role` keys in Android APKs.

## Environment Variables (`deploy/dedicated_server/server.env`)

| Variable | Default | Required | Description |
|---|---|---|---|
| `PORT` | `7777` | Yes | UDP listen port for ENet (`1..65535`). |
| `MAX_PLAYERS` | `8` | Yes | Maximum concurrent players (`2..16`). |
| `ROOM_ID` | `VS-PUBLIC-01` | Yes | Unique Room ID (`join_code`) registered in `vector_strike.match_lobbies`. |
| `SERVER_NAME` | `VECTOR STRIKE ARENA` | Yes | Display name shown in the Android **ONLINE ROOMS** browser. |
| `PUBLIC_ADDRESS` | `0.0.0.0` | Yes (VPS) | Public IPv4 or hostname advertised to clients in Supabase `server_endpoint`. |
| `SUPABASE_URL` | `https://ryvfhhszpvigezxzvkll.supabase.co` | Yes | Dedicated VECTOR STRIKE Supabase project URL. |
| `SUPABASE_SERVICE_ROLE_KEY` | *(secret)* | Yes | Server-only Supabase `service_role` key for `match_lobbies` registration, heartbeats, and `match_sessions` writes. |

## CLI Arguments Passed by `start_server.sh`
```bash
exec "${SERVER_BIN}" --headless -- --server \
  --port="${PORT}" \
  --max-players="${MAX_PLAYERS}" \
  --room-id="${ROOM_ID}" \
  --server-name="${SERVER_NAME}" \
  --public-address="${PUBLIC_ADDRESS}"
```
