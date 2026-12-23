-- VECTOR STRIKE — Phase 4.8 Online Matchmaking & Room Discovery
-- Extends existing vector_strike.match_lobbies without duplicating tables.
-- Security: anon/authenticated have SELECT-only access to active, non-expired rooms.
-- Dedicated server writes use service_role exclusively on server infrastructure.

alter table vector_strike.match_lobbies
    add column if not exists server_name text not null default 'VECTOR STRIKE ARENA',
    add column if not exists udp_port integer not null default 7777 check (udp_port between 1 and 65535),
    add column if not exists current_players integer not null default 0 check (current_players >= 0),
    add column if not exists last_heartbeat_at timestamptz not null default now();

alter table vector_strike.match_lobbies
    drop constraint if exists match_lobbies_status_check;

alter table vector_strike.match_lobbies
    add constraint match_lobbies_status_check
    check (status in ('waiting', 'in_match', 'full', 'closed', 'open', 'starting', 'in_progress'));

create index if not exists idx_vs_lobbies_join_code
    on vector_strike.match_lobbies (join_code)
    where join_code is not null;

create index if not exists idx_vs_lobbies_heartbeat
    on vector_strike.match_lobbies (status, last_heartbeat_at desc);

grant select on vector_strike.match_lobbies to anon;

drop policy if exists "Active non-expired lobbies are readable for discovery" on vector_strike.match_lobbies;

create policy "Active non-expired lobbies are readable for discovery"
    on vector_strike.match_lobbies for select
    to anon, authenticated
    using (
        status in ('waiting', 'in_match', 'open', 'starting', 'in_progress')
        and last_heartbeat_at > (now() - interval '90 seconds')
        and (is_private = false or join_code is not null)
    );
