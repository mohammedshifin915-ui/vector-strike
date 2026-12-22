# VECTOR STRIKE — Project Architecture

## 1. High-Level Overview

VECTOR STRIKE is an original, Android-first third-person 3D multiplayer arena shooter built with **Godot 4.8 (GL Compatibility + Jolt Physics)** and **GDScript**.

The system separates responsibilities across three tiers:
1. **Godot Game Client (Android):** 3D rendering, local prediction/presentation, landscape multi-touch controls, audio, and offline AI bot matches.
2. **Godot Dedicated Server (Headless):** Authoritative 3D physics/combat simulation, match lifecycle, peer validation, and state synchronization.
3. **Supabase Backend:** Authentication, player profiles, persistent stats/leaderboards, matchmaking coordination, Realtime lobby presence, and avatar storage.

---

## 2. Directory Structure

```text
res://
  autoload/       # Global singletons (Config, GameState, Scene, Input, Audio, Player)
  scenes/
    main/         # Entry scene routing client vs dedicated server
    player/       # Player CharacterBody3D + ThirdPersonCamera rig
    maps/         # 3D arena scenes (arena_prototype.tscn)
    ui/           # Android landscape TouchHUD
  scripts/
    core/         # GraphicsSettings, ObjectPool, main entry script
    player/       # PlayerController
    camera/       # ThirdPersonCamera
    ui/           # VirtualJoystick, TouchLookArea, TouchHUD
    networking/   # NetworkProtocol, DedicatedServerManager, ClientNetworkManager, SupabaseClient
    matchmaking/  # MatchmakingService
    game_modes/   # MatchManager
    bots/         # BotConfig, BotPerception, BotController
  supabase/
    migrations/   # Reviewed SQL migrations (isolated vector_strike schema + storage)
  tests/          # Headless smoke test scripts
  docs/           # Architecture, roadmap, optimization, and audit docs
```

---

## 3. Core Autoloads

| Autoload | File | Responsibility |
|---|---|---|
| `ConfigManager` | `autoload/config_manager.gd` | Persistent `user://settings.cfg` management and change signals |
| `GameStateManager` | `autoload/game_state_manager.gd` | Application/match state machine & headless server detection |
| `SceneManager` | `autoload/scene_manager.gd` | Safe scene loading and lifecycle signals |
| `InputManager` | `autoload/input_manager.gd` | Decoupled touch + desktop fallback input abstraction |
| `AudioManager` | `autoload/audio_manager.gd` | Pooled 2D/3D audio players and bus volume control |
| `PlayerManager` | `autoload/player_manager.gd` | Local profile state and active match player registry |

---

## 4. Player & Camera Separation

- **`InputManager`** collects multi-touch joystick/look/jump inputs (or desktop WASD/mouse/Space) without knowing about 3D physics.
- **`PlayerController`** (`CharacterBody3D`) consumes movement/jump input, applies Jolt Physics movement/gravity/coyote-time jumping, and exposes `WeaponMount` (`Marker3D`) and `get_sync_state()` / `apply_sync_state()`.
- **`ThirdPersonCamera`** orbits smoothly via `SpringArm3D` collision avoidance and configurable sensitivity/FOV.
