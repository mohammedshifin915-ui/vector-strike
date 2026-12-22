-- VECTOR STRIKE — Least-Privilege Role Grants & Covering Foreign Key Indexes

-- 1. Schema & table grants for authenticated Data API access (RLS remains enforced)
grant usage on schema vector_strike to authenticated;

grant select, insert, update on vector_strike.player_profiles to authenticated;
grant select on vector_strike.player_stats to authenticated;
grant select, insert, update on vector_strike.match_lobbies to authenticated;
grant select, insert, update on vector_strike.matchmaking_tickets to authenticated;
grant select on vector_strike.match_sessions to authenticated;
grant select on vector_strike.match_participants to authenticated;
grant select on vector_strike.leaderboard to authenticated;

-- 2. Covering indexes for foreign keys flagged by Supabase performance advisor
create index if not exists idx_vs_lobbies_host_player
    on vector_strike.match_lobbies (host_player_id);

create index if not exists idx_vs_sessions_lobby
    on vector_strike.match_sessions (lobby_id);

create index if not exists idx_vs_tickets_assigned_lobby
    on vector_strike.matchmaking_tickets (assigned_lobby_id);
