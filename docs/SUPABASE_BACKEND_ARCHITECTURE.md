# VECTOR STRIKE — Supabase Backend Architecture

## 1. Dedicated Supabase Project

VECTOR STRIKE uses its own dedicated Supabase project under the `Relay one` organization:
- **Project Name:** `vector stricke`
- **Project Reference:** `ryvfhhszpvigezxzvkll`
- **Project URL:** `https://ryvfhhszpvigezxzvkll.supabase.co`
- **Region:** `eu-central-1`

The legacy `Relayone` project (`krexutburuylfivlkkip`) is **never** modified or targeted by VECTOR STRIKE.

---

## 2. Schema & Security Design (`supabase/migrations/`)

### Applied Migrations
1. `20261222000001_vector_strike_foundation.sql` — `vector_strike` schema, 6 tables, RLS policies, and `leaderboard` view.
2. `20261222000002_vector_strike_storage.sql` — `vs-avatars` storage bucket and owner-scoped `SELECT`/`INSERT`/`UPDATE` policies.
3. `20261222000003_vector_strike_grants_and_indexes.sql` — Least-privilege `authenticated` grants and covering foreign key indexes.

### Tables (`20261222000001_vector_strike_foundation.sql`)
- `vector_strike.player_profiles`: Player identity (`id` -> `auth.users(id)`, `username`, `display_name`, `avatar_path`).
- `vector_strike.player_stats`: Rating, wins, losses, kills, deaths, matches_played.
- `vector_strike.match_lobbies`: Public/private lobby metadata, region, mode (`deathmatch`, `team_deathmatch`), server endpoint.
- `vector_strike.matchmaking_tickets`: Player queue tickets linked to lobbies.
- `vector_strike.match_sessions` & `vector_strike.match_participants`: Match history and per-player results.
- `vector_strike.leaderboard` (`WITH (security_invoker = true)`): Sorted leaderboard view.

### Storage (`20261222000002_vector_strike_storage.sql`)
- Bucket `vs-avatars` (private, authenticated read, owner-scoped `INSERT`, `SELECT`, and `UPDATE` policies).

### Security Rules
- **RLS enabled on all tables.**
- Uses `TO authenticated` and `(select auth.uid())` (never deprecated `auth.role()`).
- All `UPDATE` policies include both `USING` and `WITH CHECK`.
- **No client write policies on `player_stats`, `match_sessions`, or `match_participants`:** Only the trusted dedicated server / `service_role` backend may record match outcomes and update leaderboard stats.
- **No `service_role` key in client:** `scripts/networking/supabase_client.gd` accepts only `supabase_url` and `publishable_key`.
