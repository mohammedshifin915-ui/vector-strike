# VECTOR STRIKE — Phase 5.6: Game Modes Implementation Plan

**Scope:** Team Deathmatch (TDM), Free For All (FFA), Configurable Match Settings, Bot Team/FFA AI, Authoritative Multiplayer Sync, and Mode-Aware Scoreboard across both `DUSTYARD` (`arena_01`) and `SNOW BASE` (`arena_02`).

---

## 1. Existing Architecture Audit Findings
- **`NetworkProtocol` (`scripts/networking/network_protocol.gd`):** Already defines `enum GameMode { DEATHMATCH, TEAM_DEATHMATCH }` and `enum MatchPhase`.
- **`MatchManager` (`scripts/game_modes/match_manager.gd`):** Tracks per-peer `kills`, `deaths`, `score`, and `time_remaining`, and transitions to `POST_MATCH` on timer expiry, but lacks `kill_limit` victory checks, `team_scores`, tie/draw handling, `friendly_fire` enforcement, and settings RPC sync.
- **`PlayerController` & `CombatResolver`:** `PlayerController` has `peer_id` and `is_bot`, but no `team_id` (`0` = None/FFA, `1` = BLUE, `2` = RED). `CombatResolver.resolve_shot()` applies damage to any hit `HealthComponent` without friendly-fire checks, and `PlayerController._is_valid_enemy_actor()` does not filter teammates in TDM.
- **`BotPerception` (`scripts/bots/bot_perception.gd`):** Currently skips all bots (`if player.is_bot: continue`), preventing bots from fighting each other in FFA or opposing team bots in TDM.
- **`ArenaMap` (`scripts/maps/arena_map.gd`):** Already supports `team_id` in `get_spawn_transform(team_id, avoid)`, but `_spawn_offline_bots()` passes `team_id = 0` for all bots and `TouchHUD` does not display TDM team scores or winner/draw banners.
- **`MapSelectMenu` & `LobbyMenu`:** Map selection currently jumps straight into the match without a Game Mode & Match Settings step, and `LobbyMenu` does not expose Game Mode / Kill Limit / Duration host controls.

---

## 2. Required Changes & New Files
- **New Scene & Script:**
  - `scenes/ui/mode_settings_menu.tscn` & `scripts/ui/mode_settings_menu.gd`: Clean UI after Map Selection with **TEAM DEATHMATCH** & **FREE FOR ALL** cards, Match Duration (`2m`, `3m`, `5m`, `10m`), Kill Limit (`10`, `20`, `25`, `40`, `50`), Bot Count (`0`–`12`), Bot Difficulty (`EASY`, `MEDIUM`, `HARD`), `BACK`, and `START MATCH`.
- **Modified Core Scripts:**
  - `autoload/game_state_manager.gd`: Store and validate `match_settings` (`game_mode`, `duration_sec`, `kill_limit`, `bot_count`, `bot_difficulty`, `friendly_fire`).
  - `scripts/game_modes/match_manager.gd`: Full TDM & FFA scoring, `team_scores` (`1` = BLUE, `2` = RED), `kill_limit` win check, timer expiration, tie/draw resolution, `winner_title`, and authoritative RPC sync (`client_sync_match_config`, `client_sync_team_scores`, `client_sync_winner`).
  - `scripts/player/player_controller.gd`: Add `@export var team_id: int = 0`, teammate filtering in `_is_valid_enemy_actor()` (crosshair + aim assist), and `respawn_player_team` awareness.
  - `scripts/combat/combat_resolver.gd`: Enforce `friendly_fire` check in `resolve_shot()` when `game_mode == TEAM_DEATHMATCH`.
  - `scripts/bots/bot_perception.gd` & `scripts/bots/bot_controller.gd`: Support both TDM (target opposing `team_id`, ignore teammates) and FFA (target any other living `PlayerController`).
  - `scripts/maps/arena_map.gd`: Apply `match_settings`, balance bots & players across BLUE (`1`) and RED (`2`) in TDM (`0` in FFA), use team-aware spawn selection, and sync late-joining clients.
  - `autoload/network_manager.gd` & `scripts/ui/lobby_menu.gd` / `lobby_menu.tscn`: Host-authoritative `game_mode`, `duration_sec`, `kill_limit` in `room_info`, auto-balanced team assignment in TDM, and host UI controls.
  - `scripts/ui/map_select_menu.gd`: Continue to `mode_settings_menu.tscn` on `NEXT / CONTINUE`.
  - `scripts/ui/touch_hud.gd` & `scenes/ui/touch_hud.tscn`: Display `BLUE X - Y RED` in TDM or `SCORE X` in FFA, plus team tags, winner/draw banner, and match duration in `ScoreboardOverlay`.

---

## 3. Networking & Authority Design
- Host/server is strictly authoritative for `game_mode`, `kill_limit`, `duration_sec`, `team_id` assignments, `scores`, `team_scores`, `time_remaining`, and `POST_MATCH` winner determination.
- Clients cannot alter `team_scores` or `MatchPhase`; late-joining clients receive `client_sync_match_config`, `client_sync_scoreboard`, `client_sync_team_scores`, and `client_sync_match_phase`.
- Disconnecting peers are removed cleanly without duplicate scoring.

---

## 4. Test Plan
- Dedicated `tests/phase5_6_game_modes_test.tscn` & `.gd` covering:
  - TDM team balancing (players + bots), team colors, friendly-fire disabled enforcement, team scoring, kill-limit victory, timer expiration, and tied-score draw handling.
  - FFA individual scoring, bot-vs-bot & bot-vs-player targeting, kill-limit victory, and ties.
  - Match settings validation & transfer (`MapSelectMenu` -> `ModeSettingsMenu` -> `ArenaMap`), plus Play Again preservation of map & mode.
  - All 4 combinations: `DUSTYARD + TDM`, `DUSTYARD + FFA`, `SNOW BASE + TDM`, `SNOW BASE + FFA`.
- Full existing regression suite (all 13 suites) + 3-process ENet multiplayer integration test + Android debug APK export.
