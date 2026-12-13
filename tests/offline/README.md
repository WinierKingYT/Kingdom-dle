# Offline Verification Tools & Unit Tests

Lightweight, dependency-free offline checks executed from the repository root using relative paths (no hardcoded absolute paths, no external test framework).

## Verified Tool Versions

- `lune` `0.10.5` (`@lune/luau`, `@lune/roblox`, `@lune/fs`)
- `rojo` `7.7.1`
- `python` `3.x`
- `luau-lsp` `1.70.1` *(optional partial static check only; without Roblox `.d.luau` definitions, `luau-lsp` is **not** full Roblox type verification)*

## Commands (run from repository root)

```bash
# 1. Real Luau bytecode compilation across all src/**/*.luau and tests/**/*.luau files
lune run tools/compile_all_luau.luau src
lune run tools/compile_all_luau.luau tests

# 2. Combat sub-module unit tests (64 assertions, loads real src/ServerScriptService/Services/Combat/*.luau)
lune run tests/offline/combat_unit_tests.luau

# 3. WorldBoss proportional reward regression tests (13 assertions, loads real src/ServerScriptService/Services/WorldBossService.luau)
lune run tests/offline/worldboss_reward_tests.luau

# 4. HUD pure-helper unit tests (11 assertions, loads real src/StarterPlayer/StarterPlayerScripts/HUD/*.luau)
lune run tests/offline/hud_helpers_tests.luau

# 5. Persistence, R1-F01 & F10 regression tests (212 assertions, loads real PlayerStateService + Services/Persistence/* + ContentCatalog + RNGService with in-memory DataStore adapter)
lune run tests/offline/persistence_unit_tests.luau

# 6. Schema v1–v7 synthetic fixture lock tests (111 assertions, fixtures in tests/offline/fixtures/schema_v1_v7_fixtures.luau)
lune run tests/offline/schema_v1_v7_fixture_tests.luau

# 7. Schema v8 isolated data contract, R3.1-F01..F04 security & v7 isolation tests (165 assertions; v8 not active in runtime)
lune run tests/offline/schema_v8_contract_tests.luau

# 8. Schema v1–v7 -> v8 deterministic migration, R3.2-F01..F04 reliability, manifest & SkillService cross-check tests (137 assertions)
lune run tests/offline/schema_v8_migration_tests.luau

# 9. R3.3 / R3.3.1 / R3.4-A1..A3 isolated DurableSettlement, MutationCoordinator, receipt ledger, strict fencing, proof-bound RAM sync gate, storage-cap pending claims & v7 future-schema guard tests (144 assertions)
lune run tests/offline/durable_settlement_tests.luau

# 10. R3.4 Cross-Server Session Fence (180s), 5-Minute Rejoin Contract (300s, M11/A29), Isolated Runtime Harness & R3StudioVerifySuite tests (25 assertions)
lune run tests/offline/session_fence_rejoin_tests.luau

# 11. R4 Keep Progression, Age-Free Access Resolver, Persistent-Kingdom Partial-Reset Merge (A05–A08), HUD Helper & R3.4-F01 tests (83 assertions)
lune run tests/offline/r4_progression_merge_tests.luau

# 12. R5 6-Resource Economy Ledger, Per-Resource Storage Cap (incl. Gold & Shard), Overflow/Claim, Offline Production, Food Penalty, R4 G1-G3 fixes & Task H Simulation (55 assertions)
lune run tests/offline/r5_economy_offline_tests.luau

# 13. R6 Timed Construction Lifecycle, Atomic Spend+Plot Reservation, Worker Acceleration, Offline Construction, Merge Preservation, Cancel/Refund & Task I Intent Recovery (31 assertions)
lune run tests/offline/r6_construction_tests.luau

# 14. R7 Village Expansion (12x12->20x20), NPC/Class Capacity, Overcap, Timed Training, Persistent Templates, G9.3 Move/Demolish/Dismiss, R6 J1-J3 Fixes & R4-R7 Tycoon Sim (32 assertions)
lune run tests/offline/r7_village_npc_tests.luau

# 15. PART 2 (R8–R12 + P3-G0) Races/Collection, Modifiers, Dynamic World/A*/Fog, Authoritative Territory Conquest/Rejoin, Army/Combat/AutoReplenish, P2-F01..F03 & 20-Step R4-R12 E2E (116 assertions)
lune run tests/offline/r8_r12_part2_tests.luau

# 16. PART 3 (P3-G0 & R13–R19) Real Public API R4–R19 E2E (R7 Training -> R12 Battle -> R11 Conquest/External -> R13 Wall/Raid -> R14 King/GS -> R15 Boss/Citadel -> R16 Dungeon/Sweep -> R17 Market/Wheels/Potions -> R18 Daily/Monument/Ranking -> R19 Arena/Duel -> R4 Merge -> SchemaV8 Validate/Normalize) (78 assertions)
lune run tests/offline/r13_r19_part3_tests.luau

# 17. R20-A Unified V05GameRuntime 15-Scenario Integration, B1-B6, R3.4-F02, TD01 Epoch Rollover, P2-R01 Crash Recovery & Deep SchemaV8 JSON Round-Trip (32 assertions)
lune run tests/offline/r20a_runtime_integration_tests.luau

# 18. R20 FINAL Runtime Security (§3 12 fixes), 2P/8P Multiplayer Isolation, Foreign-Action Rejection, Rejoin <=300s, RAM Pruning & Full v7->v8->Runtime->TD01->JSON Round-Trip (45 assertions)
lune run tests/offline/r20_final_acceptance_tests.luau

# 19. R21 Crownwood GUI DesignTokens, Theme, AssetRegistry<->manifest.json 1:1 (85 PNGs, 0 fabricated rbxassetid://), 9-Slice bounds, 5 Desktop Breakpoints & ScreenStateController (42 assertions)
lune run tests/offline/r21_gui_system_tests.luau

# 20. R20-C Offline Analytical Balance & Performance Simulator (Tycoon/Merge pacing, 10k RNG Monte Carlo, 1P-8P tick & dirty-snapshot benchmark, A*, TD01 payload reduction)
lune run tools/r20c_balance_and_perf_sim.luau

# 20. Offline v1–v7 -> v8 dry-run migration tool over all 13 synthetic fixtures (zero DataStore, zero mutation)
lune run tools/migrate_v8_dryrun.luau

# 21. Static architecture audit + Rojo build (cycles, duplicates, safety flags, Remotes, Combat/HUD/Persistence/Schema v8+Migration+DurableSettlement+R4-R20A isolation checks)
python tools/static_audit.py
```

> **Note:** These checks verify real Luau syntax/bytecode compilation and isolated pure/in-memory module behavior in the Lune VM. The in-memory DataStore adapter used by `persistence_unit_tests.luau` is **not** a substitute for real Roblox DataStore concurrency, throttling, network retry, or crash guarantees. Live Roblox Studio Play, real isolated DataStore (`IdleKingdoms_Studio_V1`), `workspace:Raycast`, and visual/UI/multiplayer tests remain `RuntimeVerificationPending` in `docs/TEST_BACKLOG.md`.
