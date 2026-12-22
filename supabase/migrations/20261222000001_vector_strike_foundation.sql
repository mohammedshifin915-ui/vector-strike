-- VECTOR STRIKE — Phase 1 Backend Foundation Migration
-- Isolated schema 'vector_strike' to prevent any collision with existing Relayone tables.
-- Security: RLS enabled on all tables, no auth.role(), explicit WITH CHECK on updates,
-- and server-authoritative writes for match results and leaderboard stats.

create schema if not exists vector_strike;

-- 1. Player Profiles
create table if not exists vector_strike.player_profiles (
    id uuid primary key references auth.users(id) on delete cascade,
    username text not null unique check (char_length(username) between 3 and 24),
    display_name text not null check (char_length(display_name) between 1 and 32),
    avatar_path text,
    created_at timestamptz not null default now(),
    updated_at timestamptz not null default now()
);

alter table vector_strike.player_profiles enable row level security;

create policy "Profiles are viewable by authenticated players"
    on vector_strike.player_profiles for select
    to authenticated
    using (true);

create policy "Players can insert their own profile"
    on vector_strike.player_profiles for insert
    to authenticated
    with check ((select auth.uid()) = id);

create policy "Players can update their own profile"
    on vector_strike.player_profiles for update
    to authenticated
    using ((select auth.uid()) = id)
    with check ((select auth.uid()) = id);

-- 2. Player Statistics & Leaderboard (Server-Authoritative Writes Only)
create table if not exists vector_strike.player_stats (
    player_id uuid primary key references vector_strike.player_profiles(id) on delete cascade,
    rating integer not null default 1000,
    wins integer not null default 0 check (wins >= 0),
    losses integer not null default 0 check (losses >= 0),
    kills integer not null default 0 check (kills >= 0),
    deaths integer not null default 0 check (deaths >= 0),
    matches_played integer not null default 0 check (matches_played >= 0),
    updated_at timestamptz not null default now()
);

create index if not exists idx_vs_player_stats_rating
    on vector_strike.player_stats (rating desc, wins desc);

alter table vector_strike.player_stats enable row level security;

create policy "Stats are viewable by authenticated players"
    on vector_strike.player_stats for select
    to authenticated
    using (true);
-- Intentionally NO insert/update/delete policies for authenticated clients:
-- Only trusted dedicated server / service_role may mutate player_stats.

-- 3. Matchmaking Queue & Lobbies
create table if not exists vector_strike.match_lobbies (
    id uuid primary key default gen_random_uuid(),
    game_mode text not null check (game_mode in ('deathmatch', 'team_deathmatch')),
    region text not null check (char_length(region) between 2 and 24),
    is_private boolean not null default false,
    join_code text unique,
    host_player_id uuid references vector_strike.player_profiles(id) on delete set null,
    server_endpoint text,
    status text not null default 'open' check (status in ('open', 'starting', 'in_progress', 'closed')),
    max_players integer not null default 8 check (max_players between 2 and 16),
    created_at timestamptz not null default now()
);

create index if not exists idx_vs_lobbies_status_mode_region
    on vector_strike.match_lobbies (status, game_mode, region);

alter table vector_strike.match_lobbies enable row level security;

create policy "Open lobbies are readable by authenticated players"
    on vector_strike.match_lobbies for select
    to authenticated
    using (is_private = false or host_player_id = (select auth.uid()));

create policy "Players can create lobbies they host"
    on vector_strike.match_lobbies for insert
    to authenticated
    with check (host_player_id = (select auth.uid()));

create policy "Host can update own open lobby"
    on vector_strike.match_lobbies for update
    to authenticated
    using (host_player_id = (select auth.uid()) and status = 'open')
    with check (host_player_id = (select auth.uid()));

-- 4. Match Queue Tickets
create table if not exists vector_strike.matchmaking_tickets (
    id uuid primary key default gen_random_uuid(),
    player_id uuid not null references vector_strike.player_profiles(id) on delete cascade,
    game_mode text not null check (game_mode in ('deathmatch', 'team_deathmatch')),
    region text not null,
    status text not null default 'queued' check (status in ('queued', 'matched', 'cancelled')),
    assigned_lobby_id uuid references vector_strike.match_lobbies(id) on delete set null,
    created_at timestamptz not null default now()
);

create index if not exists idx_vs_tickets_player
    on vector_strike.matchmaking_tickets (player_id, status);

alter table vector_strike.matchmaking_tickets enable row level security;

create policy "Players view own matchmaking tickets"
    on vector_strike.matchmaking_tickets for select
    to authenticated
    using (player_id = (select auth.uid()));

create policy "Players create own matchmaking tickets"
    on vector_strike.matchmaking_tickets for insert
    to authenticated
    with check (player_id = (select auth.uid()));

create policy "Players cancel own matchmaking tickets"
    on vector_strike.matchmaking_tickets for update
    to authenticated
    using (player_id = (select auth.uid()))
    with check (player_id = (select auth.uid()) and status in ('queued', 'cancelled'));

-- 5. Match History & Server-Authoritative Results
create table if not exists vector_strike.match_sessions (
    id uuid primary key default gen_random_uuid(),
    lobby_id uuid references vector_strike.match_lobbies(id) on delete set null,
    game_mode text not null,
    region text not null,
    started_at timestamptz not null default now(),
    ended_at timestamptz
);

alter table vector_strike.match_sessions enable row level security;

create policy "Match sessions readable by authenticated players"
    on vector_strike.match_sessions for select
    to authenticated
    using (true);

create table if not exists vector_strike.match_participants (
    match_id uuid not null references vector_strike.match_sessions(id) on delete cascade,
    player_id uuid not null references vector_strike.player_profiles(id) on delete cascade,
    team integer not null default 0,
    kills integer not null default 0 check (kills >= 0),
    deaths integer not null default 0 check (deaths >= 0),
    score integer not null default 0,
    is_winner boolean not null default false,
    primary key (match_id, player_id)
);

create index if not exists idx_vs_participants_player
    on vector_strike.match_participants (player_id);

alter table vector_strike.match_participants enable row level security;

create policy "Match participants readable by authenticated players"
    on vector_strike.match_participants for select
    to authenticated
    using (true);

-- 6. Leaderboard View (SECURITY INVOKER)
create or replace view vector_strike.leaderboard
with (security_invoker = true) as
select
    p.id as player_id,
    p.username,
    p.display_name,
    p.avatar_path,
    s.rating,
    s.wins,
    s.losses,
    s.kills,
    s.deaths,
    s.matches_played
from vector_strike.player_profiles p
join vector_strike.player_stats s on s.player_id = p.id
order by s.rating desc, s.wins desc;
