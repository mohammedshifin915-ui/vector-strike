# VECTOR STRIKE — Phase 4.6: Public Dedicated Server & Multiplayer Infrastructure Plan

**Baseline Commit:** `8ab3f7c04e77317bfa0703cbfba3a3f9616a3b4b`  
**Engine:** Godot `4.8.stable`  
**Supabase Project:** `ryvfhhszpvigezxzvkll` (`https://ryvfhhszpvigezxzvkll.supabase.co`)

---

## 1. Objectives
1. **Production Dedicated Server:** Configurable server name, public address, UDP port, max players, room ID, startup validation, structured logs, periodic health/readiness logs, and graceful shutdown.
2. **Combat & Network Hardening:** Server-side fire-rate cooldown enforcement in `server_request_fire`, per-IP connection rate limiting, room ID validation, match restart, and return-to-lobby cleanup.
3. **Supabase Server Reporter:** Trusted server-only `SupabaseServerReporter` reading `SUPABASE_URL` and `SUPABASE_SERVICE_ROLE_KEY` exclusively from server environment variables (never embedded in Android APKs).
4. **Continuous Map Development:** Improve DUSTYARD cross-zone sightline cover (`NorthLaneBarrier`, `SouthLaneBarrier`) while preserving `180 x 150`, 5 zones, and 12 spawns, and advance `FUTURE_MAPS_PLAN.md`.
5. **Automated Validation:** Verify all Phase 4.6 server/security/restart/combat-authority checks plus all existing suites before building Android APK and Linux server binaries.
