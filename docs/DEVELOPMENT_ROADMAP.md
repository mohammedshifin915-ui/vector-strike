# VECTOR STRIKE — Development Roadmap

## Phase 1: Professional 3D Game Foundation & Backend Architecture (Current)
- [x] Complete project, toolchain, Git, and Supabase audit (`docs/PROJECT_AUDIT.md`)
- [x] Modular `res://` directory structure & core autoloads
- [x] Third-person `CharacterBody3D` controller + `SpringArm3D` orbit camera
- [x] Android landscape multi-touch controls (`VirtualJoystick`, `TouchLookArea`, `JumpButton`)
- [x] Dedicated server headless foundation (`DedicatedServerManager`, `MatchManager`, `NetworkProtocol`)
- [x] Offline AI bot architecture (`BotController`, `BotPerception`, `BotConfig`)
- [x] Reviewed Supabase SQL migrations (`supabase/migrations/`) & `SupabaseClient` wrapper
- [x] Android optimization foundation (`GraphicsSettings`, `ObjectPool`, GL Compatibility)
- [ ] **External/Env Blocker:** Install Godot 4.8 Android export templates & configure `export_presets.cfg`
- [ ] **External/Env Blocker:** Provision dedicated VECTOR STRIKE Supabase project (or approve `vector_strike` schema deployment)

## Phase 2: Weapons, Combat & Authoritative Hit Validation
- Modular weapon resource definitions (`resources/weapons/`)
- Server-authoritative raycast/projectile hit validation and lag compensation
- Health, damage, respawn loop, and kill feed
- Pooled muzzle flash, impact VFX, and 3D spatial audio

## Phase 3: Offline Bot Combat & Arena Verticality
- NavigationMesh baking and tactical waypoint/cover AI
- Bot combat engagement, strafing, retreat on low health, and difficulty tuning
- First full original 3D arena map with baked lighting and LODs

## Phase 4: Online Matchmaking, Profiles & Deployment
- Live Supabase Auth sign-in/registration UI
- Matchmaking queue + Realtime lobby presence + Dedicated server allocation
- Android APK/AAB export, thermal/FPS profiling on target devices
