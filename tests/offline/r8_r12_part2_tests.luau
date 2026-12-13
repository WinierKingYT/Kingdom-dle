-- tests/offline/r8_r12_part2_tests.luau
-- PART 2 (R8–R12 + P2-F01..F03 + 20-Step Integrated R4–R12 E2E + Offline Lua VM Benchmarks):
-- Loads REAL production modules directly via @lune/luau.
-- NOTE: In-memory DataStore adapter tests & offline Lua VM timings verify logic contracts offline;
-- they are NOT live Roblox FPS, NPC physics, replication, or live DataStore guarantees.
-- Usage: lune run tests/offline/r8_r12_part2_tests.luau

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local roblox = require("@lune/roblox")

local passed = 0
local failed = 0

local function check(name: string, cond: boolean, detail: string?)
	if cond then
		passed += 1
	else
		failed += 1
		print("FAIL [" .. name .. "]: " .. tostring(detail or "assertion failed"))
	end
end

local function deepCopy(val: any): any
	if type(val) ~= "table" then
		return val
	end
	local out = {}
	for k, v in pairs(val) do
		out[deepCopy(k)] = deepCopy(v)
	end
	return out
end

local baseEnv: { [string]: any } = {
	Vector3 = roblox.Vector3,
	Color3 = roblox.Color3,
	math = math,
	table = table,
	string = string,
	pairs = pairs,
	ipairs = ipairs,
	type = type,
	typeof = typeof,
	tostring = tostring,
	tonumber = tonumber,
	pcall = pcall,
	xpcall = xpcall,
	error = error,
	assert = assert,
	select = select,
	next = next,
	unpack = table.unpack,
	os = os,
	print = print,
	warn = warn,
}

local function loadModule(relPath: string): any
	local src = fs.readFile(relPath)
	local bytecode = luau.compile(src)
	local fn = luau.load(bytecode, { debugName = relPath, environment = baseEnv })
	return fn()
end

-- Load real production modules (R3–R12)
local SchemaV8 = loadModule("src/ServerScriptService/Services/Persistence/SchemaV8.luau")
local DurableSettlement = loadModule("src/ServerScriptService/Services/Persistence/DurableSettlement.luau")
local SessionFenceRejoin = loadModule("src/ServerScriptService/Services/Persistence/SessionFenceRejoin.luau")

local ProgressionConfigV05 = loadModule("src/ReplicatedStorage/Shared/ProgressionConfigV05.luau")
local ProgressionResolver = loadModule("src/ServerScriptService/Services/Progression/ProgressionResolver.luau")
local KingdomMergeService = loadModule("src/ServerScriptService/Services/Progression/KingdomMergeService.luau")

local EconomyConfigV05 = loadModule("src/ReplicatedStorage/Shared/EconomyConfigV05.luau")
local EconomyLedgerService = loadModule("src/ServerScriptService/Services/Economy/EconomyLedgerService.luau")

local ConstructionConfigV05 = loadModule("src/ReplicatedStorage/Shared/ConstructionConfigV05.luau")
local ConstructionService = loadModule("src/ServerScriptService/Services/Construction/ConstructionService.luau")

local VillageConfigV05 = loadModule("src/ReplicatedStorage/Shared/VillageConfigV05.luau")
local VillageNpcService = loadModule("src/ServerScriptService/Services/Village/VillageNpcService.luau")

local CollectionCatalogV05 = loadModule("src/ReplicatedStorage/Shared/CollectionCatalogV05.luau")
local CollectionService = loadModule("src/ServerScriptService/Services/Collection/CollectionService.luau")
local CollectionV05PanelHelper = loadModule("src/StarterPlayer/StarterPlayerScripts/HUD/CollectionV05PanelHelper.luau")

local ModifierConfigV05 = loadModule("src/ReplicatedStorage/Shared/ModifierConfigV05.luau")
local ModifierServiceV05 = loadModule("src/ServerScriptService/Services/Modifiers/ModifierServiceV05.luau")

local WorldConfigV05 = loadModule("src/ReplicatedStorage/Shared/WorldConfigV05.luau")
local DynamicWorldService = loadModule("src/ServerScriptService/Services/World/DynamicWorldService.luau")

local TerritoryConfigV05 = loadModule("src/ReplicatedStorage/Shared/TerritoryConfigV05.luau")
local TerritoryConquestService = loadModule("src/ServerScriptService/Services/Territory/TerritoryConquestService.luau")

local CombatConfigV05 = loadModule("src/ReplicatedStorage/Shared/CombatConfigV05.luau")
local ArmyCombatServiceV05 = loadModule("src/ServerScriptService/Services/Combat/ArmyCombatServiceV05.luau")
local WorldArmyV05PanelHelper = loadModule("src/StarterPlayer/StarterPlayerScripts/HUD/WorldArmyV05PanelHelper.luau")

-- In-memory DataStore adapter matching UpdateAsync/GetAsync contract
local function createMockAdapter()
	local store: { [string]: any } = {}
	local adapter: { [string]: any } = {}
	function adapter:GetAsync(key: string)
		return deepCopy(store[key])
	end
	function adapter:UpdateAsync(key: string, transformFn: (any) -> any?)
		local prev = deepCopy(store[key])
		local nextVal = transformFn(prev)
		if nextVal == nil then
			return prev
		end
		store[key] = deepCopy(nextVal)
		return deepCopy(nextVal)
	end
	function adapter:_seed(key: string, val: any)
		store[key] = deepCopy(val)
	end
	return adapter
end

local function createFreshV8Record(userId: number, sessionId: string, now: number): any
	local rec = SchemaV8.CreateDefaultRecord({ kingdomId = "K_" .. tostring(userId) })
	rec.operations.sessionFence = {
		sessionId = sessionId,
		serverWorldRunId = "wr_test_1",
		sessionLockExpiresAt = now + 180,
		lastHeartbeatAt = now,
	}
	rec.operations.saveRevision = 1
	rec.kingdom.generation = 1
	rec.kingdom.resources = { Wood = 250, Stone = 250, Food = 100, Gold = 250, Iron = 100 }
	rec.profile.shards = 200
	rec.profile.mergeCount = 0
	rec.profile.collection = {
		Race_Human = { stage = 1 },
		King_Starter = { stage = 1 },
		StandardInfantry = { stage = 1 },
	}
	rec.profile.activeRaceId = "Race_Human"
	rec.profile.activeKingId = "King_Starter"
	rec.profile.equipment = {}
	return rec
end

local fullDeps = {
	SchemaV8 = SchemaV8,
	DurableSettlement = DurableSettlement,
	ProgressionConfigV05 = ProgressionConfigV05,
	ProgressionResolver = ProgressionResolver,
	KingdomMergeService = KingdomMergeService,
	EconomyConfigV05 = EconomyConfigV05,
	EconomyLedgerService = EconomyLedgerService,
	ConstructionConfigV05 = ConstructionConfigV05,
	ConstructionService = ConstructionService,
	VillageConfigV05 = VillageConfigV05,
	VillageNpcService = VillageNpcService,
	CollectionCatalogV05 = CollectionCatalogV05,
	CollectionService = CollectionService,
	ModifierConfigV05 = ModifierConfigV05,
	ModifierServiceV05 = ModifierServiceV05,
	WorldConfigV05 = WorldConfigV05,
	DynamicWorldService = DynamicWorldService,
	TerritoryConfigV05 = TerritoryConfigV05,
	TerritoryConquestService = TerritoryConquestService,
	CombatConfigV05 = CombatConfigV05,
	ArmyCombatServiceV05 = ArmyCombatServiceV05,
}

-- ============================================================================
-- SECTION 1: P2-F01..F03 (R7 Security Regressions)
-- ============================================================================
do
	local now = 1000
	local adapter = createMockAdapter()
	local rec = createFreshV8Record(101, "sess_p2", now)
	rec.kingdom.plotSize = 12
	rec.kingdom.buildings = {
		{ buildingId = "keep_1", definitionId = "Keep", level = 1, gx = 0, gz = 0 },
		{ buildingId = "farm_1", definitionId = "Farm", level = 1, gx = 3, gz = 3 }, -- canonical gx/gz ONLY (no localX/localZ)
		{ buildingId = "house_1", definitionId = "House", level = 1, gx = -3, gz = -3 },
	}
	adapter:_seed("player_101", rec)

	-- P2-F01: MoveBuilding overlap check reads canonical gx/gz even when localX/localZ absent
	local moveOverlap = VillageNpcService.MoveBuilding(adapter, {
		operationId = "p2_move_overlap",
		userId = 101,
		expectedSessionId = "sess_p2",
		expectedRevision = 1,
		expectedGeneration = 1,
		now = now,
		buildingId = "house_1",
		newLocalX = 3,
		newLocalZ = 3,
	}, fullDeps)
	check("P2-F01_overlap_detects_canonical_gx_gz", moveOverlap.status == "DefinitiveFailure", "Expected overlap rejection on gx/gz")

	local moveOk = VillageNpcService.MoveBuilding(adapter, {
		operationId = "p2_move_ok",
		userId = 101,
		expectedSessionId = "sess_p2",
		expectedRevision = 1,
		expectedGeneration = 1,
		now = now,
		buildingId = "house_1",
		newLocalX = -4,
		newLocalZ = 4,
	}, fullDeps)
	local movedHouse = nil
	if moveOk.authoritativeRecord then
		for _, b in ipairs(moveOk.authoritativeRecord.kingdom.buildings) do
			if b.buildingId == "house_1" then movedHouse = b end
		end
	end
	check("P2-F01_valid_move_writes_canonical_gx_gz_and_mirror",
		moveOk.status == "Committed" and movedHouse ~= nil and movedHouse.gx == -4 and movedHouse.gz == 4 and movedHouse.localX == -4 and movedHouse.localZ == 4
	)

	-- P2-F02: DeliverWorkerLoad requires non-empty loadId and dedupes duplicate loadId
	rec.kingdom.workers = { { workerId = "w_1", alive = true, state = "Gathering", generation = 1 } }
	local delivBad = VillageNpcService.DeliverWorkerLoad(rec, "w_1", "", "Food", 10, fullDeps, nil)
	check("P2-F02_empty_loadId_rejected", delivBad.ok == false, "Empty loadId must be rejected")

	local deliv1 = VillageNpcService.DeliverWorkerLoad(rec, "w_1", "load_101_a", "Food", 15, fullDeps, {
		maxCarryCapacity = 20,
		worldContext = {
			worldRunId = "wr_1",
			expectedWorldRunId = "wr_1",
			chunkGeneration = 1,
			expectedChunkGeneration = 1,
			territoryOwnerUserId = 101,
			playerUserId = 101,
		},
	})
	check("P2-F02_valid_load_delivered", deliv1.ok == true and deliv1.accepted == 15, "Valid load should deliver")

	local delivDup = VillageNpcService.DeliverWorkerLoad(rec, "w_1", "load_101_a", "Food", 15, fullDeps, {
		maxCarryCapacity = 20,
	})
	check("P2-F02_duplicate_loadId_idempotent_zero_double_credit", delivDup.ok == true and delivDup.isDuplicate == true and (delivDup.accepted or 0) == 0, "Duplicate loadId must not double credit")

	local delivOverCap = VillageNpcService.DeliverWorkerLoad(rec, "w_1", "load_101_b", "Food", 999, fullDeps, {
		maxCarryCapacity = 20,
	})
	check("P2-F02_over_carry_capacity_rejected", delivOverCap.ok == false, "Amount exceeding maxCarryCapacity must be rejected")

	-- P2-F03: External target template rejected when validTargetChecker absent or returns false
	local tplValid, _tplReason = VillageNpcService.ValidateAssignmentTemplate(rec, {
		templateId = "tpl_ext_1",
		targetBuildingId = "ext_camp_99",
		resource = "Wood",
		workerCount = 1,
		isExternalTarget = true,
	}, "wr_1", fullDeps)
	check("P2-F03_external_template_rejected_without_checker", tplValid == false, "External template without checker must fail")
end

-- ============================================================================
-- SECTION 2: R8 — Races, 6-Rarity 4-Stage Collection & Shards (A20–A22)
-- ============================================================================
do
	check("R8_provisional_flags", CollectionCatalogV05.PROVISIONAL_UNAPPROVED == true and CollectionCatalogV05.ENABLED_IN_PRODUCTION == false)
	check("R8_six_rarities_defined", #CollectionCatalogV05.RARITIES == 6 and CollectionCatalogV05.RARITIES[1] == "Common" and CollectionCatalogV05.RARITIES[6] == "Mythic")
	check("R8_stage_curve_25_50_75_100",
		CollectionCatalogV05.STAGE_BONUS_CURVE[1] == 0.25
		and CollectionCatalogV05.STAGE_BONUS_CURVE[2] == 0.50
		and CollectionCatalogV05.STAGE_BONUS_CURVE[3] == 0.75
		and CollectionCatalogV05.STAGE_BONUS_CURVE[4] == 1.00
	)
	check("R8_legacy_keep_to_race_mapping",
		CollectionCatalogV05.KEEP_TO_RACE_MIGRATION.Standard == "Race_Human"
		and CollectionCatalogV05.KEEP_TO_RACE_MIGRATION.Economy == "Race_Dwarf"
		and CollectionCatalogV05.KEEP_TO_RACE_MIGRATION.Military == "Race_Orc"
	)
	check("R8_special_building_separate_ownership", CollectionCatalogV05.SPECIAL_BUILDING_SEPARATE_OWNERSHIP == true)

	local now = 2000
	local adapter = createMockAdapter()
	local rec = createFreshV8Record(201, "sess_r8", now)
	rec.profile.collection.LegacyUnknown_OldSword = { stage = 2 } -- Unknown legacy item
	adapter:_seed("player_201", rec)

	-- Unknown legacy item is preserved in storage but NEVER activated (GetOwnedStage == 0)
	check("R8_unknown_legacy_item_not_activated", CollectionService.GetOwnedStage(rec, "LegacyUnknown_OldSword", CollectionCatalogV05) == 0)
	check("R8_unknown_legacy_item_preserved_in_record", rec.profile.collection.LegacyUnknown_OldSword ~= nil)

	-- A20: Race duplicate upgrades Stage 1 -> 2 -> 3 -> 4, then 5th copy converts to Shards
	local curRev = 1
	local g1 = CollectionService.GrantCollectionItem(adapter, {
		operationId = "r8_grant_race_2",
		userId = 201,
		expectedSessionId = "sess_r8",
		expectedRevision = curRev,
		expectedGeneration = 1,
		now = now,
		itemId = "Race_Human",
		source = "RoyalSpin",
	}, fullDeps)
	check("R8_A20_race_dupe_stage2", g1.status == "Committed" and g1.summary and g1.summary.outcomeKind == "RaceStageUp" and g1.summary.newStage == 2)
	curRev = g1.newRevision

	-- Idempotent replay of same operationId
	local g1Dup = CollectionService.GrantCollectionItem(adapter, {
		operationId = "r8_grant_race_2",
		userId = 201,
		expectedSessionId = "sess_r8",
		expectedRevision = curRev,
		expectedGeneration = 1,
		now = now,
		itemId = "Race_Human",
		source = "RoyalSpin",
	}, fullDeps)
	check("R8_A20_grant_idempotent_replay", g1Dup.status == "Committed" and g1Dup.isDuplicate == true)

	-- Content mismatch with same operationId rejected
	local g1Conflict = CollectionService.GrantCollectionItem(adapter, {
		operationId = "r8_grant_race_2",
		userId = 201,
		expectedSessionId = "sess_r8",
		expectedRevision = curRev,
		expectedGeneration = 1,
		now = now,
		itemId = "Race_Dwarf",
		source = "RoyalSpin",
	}, fullDeps)
	check("R8_A20_grant_fingerprint_conflict_rejected", g1Conflict.status == "DefinitiveFailure")

	-- Stage 3 & 4 then overflow to Shards
	local g2 = CollectionService.GrantCollectionItem(adapter, {
		operationId = "r8_grant_race_3", userId = 201, expectedSessionId = "sess_r8",
		expectedRevision = curRev, expectedGeneration = 1, now = now, itemId = "Race_Human",
	}, fullDeps)
	curRev = g2.newRevision
	local g3 = CollectionService.GrantCollectionItem(adapter, {
		operationId = "r8_grant_race_4", userId = 201, expectedSessionId = "sess_r8",
		expectedRevision = curRev, expectedGeneration = 1, now = now, itemId = "Race_Human",
	}, fullDeps)
	curRev = g3.newRevision
	check("R8_A20_race_reaches_stage4", g3.status == "Committed" and g3.summary and g3.summary.newStage == 4)

	local g4 = CollectionService.GrantCollectionItem(adapter, {
		operationId = "r8_grant_race_5_shards", userId = 201, expectedSessionId = "sess_r8",
		expectedRevision = curRev, expectedGeneration = 1, now = now, itemId = "Race_Human",
	}, fullDeps)
	curRev = g4.newRevision
	check("R8_A20_stage4_race_dupe_gives_shards", g4.status == "Committed" and g4.summary and g4.summary.outcomeKind == "DuplicateToShards" and (g4.summary.shardsDirect + g4.summary.shardsOverflow) > 0)

	-- Non-race duplicate immediately gives Shards (not Stage 2)
	local gSoldDupe = CollectionService.GrantCollectionItem(adapter, {
		operationId = "r8_grant_soldier_dupe", userId = 201, expectedSessionId = "sess_r8",
		expectedRevision = curRev, expectedGeneration = 1, now = now, itemId = "StandardInfantry",
	}, fullDeps)
	curRev = gSoldDupe.newRevision
	check("R8_A20_non_race_dupe_gives_shards", gSoldDupe.status == "Committed" and gSoldDupe.summary and gSoldDupe.summary.outcomeKind == "DuplicateToShards")

	-- A21: Atomic Shard upgrade of StandardInfantry Stage 1 -> 2
	local shardsBeforeUpg = gSoldDupe.authoritativeRecord.profile.shards
	local upg = CollectionService.UnlockOrUpgradeWithShards(adapter, {
		operationId = "r8_shard_upg_infantry", userId = 201, expectedSessionId = "sess_r8",
		expectedRevision = curRev, expectedGeneration = 1, now = now, itemId = "StandardInfantry", targetStage = 2,
	}, fullDeps)
	curRev = upg.newRevision
	check("R8_A21_shard_upgrade_to_stage2", upg.status == "Committed" and upg.newStage == 2 and upg.authoritativeRecord.profile.shards < shardsBeforeUpg)

	-- Race balance caps enforced (<=30% eco, <=20% combat)
	local raceBonuses = CollectionService.ComputeVariantBonuses(upg.authoritativeRecord, "Race_Human", fullDeps)
	for statName, val in pairs(raceBonuses) do
		if statName == "soldierDamage" or statName == "soldierHp" then
			check("R8_race_combat_cap_" .. statName, val <= CollectionCatalogV05.MAX_RACE_COMBAT_BONUS + 1e-9)
		else
			check("R8_race_economy_cap_" .. statName, val <= CollectionCatalogV05.MAX_RACE_ECONOMY_BONUS + 1e-9)
		end
	end

	-- A22: Safe-village race swap rejected outside safe village, succeeds inside safe village
	local gDwarf = CollectionService.GrantCollectionItem(adapter, {
		operationId = "r8_grant_dwarf", userId = 201, expectedSessionId = "sess_r8",
		expectedRevision = curRev, expectedGeneration = 1, now = now, itemId = "Race_Dwarf",
	}, fullDeps)
	curRev = gDwarf.newRevision

	local swapUnsafe = CollectionService.SelectActiveRace(adapter, {
		operationId = "r8_swap_unsafe", userId = 201, expectedSessionId = "sess_r8",
		expectedRevision = curRev, expectedGeneration = 1, now = now, itemId = "Race_Dwarf", inSafeVillage = false,
	}, fullDeps)
	check("R8_A22_race_swap_blocked_outside_safe_village", swapUnsafe.status == "DefinitiveFailure")

	local swapSafe = CollectionService.SelectActiveRace(adapter, {
		operationId = "r8_swap_safe", userId = 201, expectedSessionId = "sess_r8",
		expectedRevision = curRev, expectedGeneration = 1, now = now, itemId = "Race_Dwarf", inSafeVillage = true,
	}, fullDeps)
	curRev = swapSafe.newRevision
	check("R8_A22_race_swap_succeeds_in_safe_village", swapSafe.status == "Committed" and swapSafe.selectedId == "Race_Dwarf" and swapSafe.preservesHpWithoutFreeHeal == true)

	-- HUD Panel Helper formatting
	local colSnap = CollectionService.BuildCollectionHudSnapshot(swapSafe.authoritativeRecord, fullDeps)
	local colFmt = CollectionV05PanelHelper.FormatHeader(colSnap)
	check("R8_hud_helper_formats_snapshot", type(colFmt) == "string" and string.find(colFmt, "Race_Dwarf", 1, true) ~= nil)
end

-- ============================================================================
-- SECTION 3: R9 — Centralized Contextual Modifiers (A23–A24)
-- ============================================================================
do
	check("R9_provisional_flags", ModifierConfigV05.PROVISIONAL_UNAPPROVED == true and ModifierConfigV05.ENABLED_IN_PRODUCTION == false)
	local now = 3000
	local rec = createFreshV8Record(301, "sess_r9", now)
	rec.profile.collection.Race_Orc = { stage = 4 }
	rec.profile.activeRaceId = "Race_Orc"
	rec.profile.collection.StandardInfantry = { stage = 4 }

	local rt = {
		unitVariantId = "StandardInfantry",
		kingDistanceStuds = 10,
		territoryBonuses = { soldierDamage = 0.20, productionRate = 0.25 },
		citadelBonuses = { soldierDamage = 0.15, productionRate = 0.15 },
		activeTempBuffs = {
			{ category = "DamagePotion", stat = "soldierDamage", value = 0.30 },
			{ category = "DamagePotion", stat = "soldierDamage", value = 0.10 }, -- Same category: max wins, NOT sum!
		},
		verifiedGamePasses = { DamagePass = true, EconomicProductionPass = true },
	}

	-- A23: CollectionArena allows ONLY Variant/Stage (rejects Race, King, Territory, Citadel, Temp, GamePass)
	local arenaEval = ModifierServiceV05.EvaluateStat(100, "soldierDamage", rec, "CollectionArena", rt, fullDeps)
	check("R9_A23_arena_isolates_external_and_paid_bonuses", arenaEval.tempBonus == 0 and #arenaEval.rejectedSources >= 3)

	-- A23: AncientCitadel & ArmyDuel have 0 paid damage; WorldBoss caps paid damage at 20%
	local citadelEval = ModifierServiceV05.EvaluateStat(100, "soldierDamage", rec, "AncientCitadel", rt, fullDeps)
	local citadelHasPaid = false
	for _, b in ipairs(citadelEval.breakdown) do
		if b.sourceType == "DamageGamePass" then citadelHasPaid = true end
	end
	check("R9_A23_citadel_zero_paid_damage", citadelHasPaid == false)

	local wbEval = ModifierServiceV05.EvaluateStat(100, "soldierDamage", rec, "WorldBoss", rt, fullDeps)
	local wbPaidVal = 0
	for _, b in ipairs(wbEval.breakdown) do
		if b.sourceType == "DamageGamePass" then wbPaidVal = b.value end
	end
	check("R9_A23_worldboss_paid_damage_capped_20pct", math.abs(wbPaidVal - 0.20) < 1e-9)

	-- A23: OfflineEconomy excludes TempBuffs, Territory, Citadel, KingAura
	local offEval = ModifierServiceV05.EvaluateStat(100, "productionRate", rec, "OfflineEconomy", rt, fullDeps)
	check("R9_A23_offline_excludes_temp_and_external", offEval.tempBonus == 0 and #offEval.rejectedSources >= 1)

	-- A23: MaxHP change NEVER grants free full heal
	check("R9_A23_max_hp_increase_no_free_heal", ModifierServiceV05.RecalculateMaxHpPreservingCurrent(45, 100, 150) == 45)
	check("R9_A23_max_hp_decrease_clamps_current", ModifierServiceV05.RecalculateMaxHpPreservingCurrent(120, 150, 90) == 90)

	-- A24: R4-R7 modifier hook works seamlessly
	local hook = ModifierServiceV05.CreateR4ToR7ModifierHook("VillageEconomy", rt, fullDeps)
	local moddedRate = hook(rec, "GatherRate_Wood", 10)
	check("R9_A24_r4_r7_modifier_hook_returns_finite_positive", moddedRate >= 10)
end

-- ============================================================================
-- SECTION 4: R10 — Dynamic World, Chunks, A* & Fog of War (A25–A27)
-- ============================================================================
do
	check("R10_provisional_flags", WorldConfigV05.PROVISIONAL_UNAPPROVED == true and WorldConfigV05.ENABLED_IN_PRODUCTION == false)

	-- A25: Deterministic 81-chunk world generation for identical seed
	local reg = VillageNpcService.CreateWorldPlotReservationRegistry()
	local okW1, w1 = DynamicWorldService.CreateWorld("wr_det_1", 424242, { WorldConfig = WorldConfigV05, plotReservationRegistry = reg })
	local okW2, w2 = DynamicWorldService.CreateWorld("wr_det_1", 424242, { WorldConfig = WorldConfigV05 })
	check("R10_A25_81_chunks_created", okW1 and okW2 and #w1.chunkOrder == 81)
	check("R10_A25_deterministic_seed_matches", w1.chunks["c_-2_3"].biome == w2.chunks["c_-2_3"].biome and w1.chunks["c_0_0"].isCitadel == true)

	-- A25: 8-player allocation + 9th player WorldFull + guaranteed nearby Forest & Quarry
	for uid = 1, 8 do
		local okAlloc, resAlloc = DynamicWorldService.AllocatePlayerVillage(w1, uid, 100)
		check("R10_A25_alloc_player_" .. tostring(uid), okAlloc and resAlloc.villageChunkId ~= nil)
	end
	local ok9, res9 = DynamicWorldService.AllocatePlayerVillage(w1, 9, 100)
	check("R10_A25_9th_player_rejected_world_full", not ok9 and res9.code == "WorldFull")

	-- Verify player 1 has adjacent Forest and Quarry
	local p1Chunk = w1.chunks[w1.players[1].villageChunkId]
	local foundForest, foundQuarry = false, false
	for _, d in ipairs({ {1,0}, {-1,0}, {0,1}, {0,-1} }) do
		local nx, nz = p1Chunk.cx + d[1], p1Chunk.cz + d[2]
		if WorldConfigV05.IsInBounds(nx, nz) then
			local nb = w1.chunks[WorldConfigV05.ChunkId(nx, nz)]
			if nb.biome == "Forest" then foundForest = true end
			if nb.biome == "Quarry" then foundQuarry = true end
		end
	end
	check("R10_A25_guaranteed_nearby_forest_and_quarry", foundForest and foundQuarry)

	-- A26: Chunk refresh protection (Citadel, Village, Conquered, Building, Combat, 30s Occupancy)
	local testChunk = w1.chunks["c_1_1"]
	testChunk.lastOccupiedAt = 995
	local isProtOcc, rOcc = DynamicWorldService.IsChunkProtectedFromRefresh(w1, testChunk, 1000)
	check("R10_A26_30s_occupancy_lock_protects_chunk", isProtOcc == true and rOcc == "RecentOccupancy")

	local okWarn, warnRes = DynamicWorldService.WarnChunkRefresh(w1, 2000)
	check("R10_A26_warn_selects_20pct_batch", okWarn and #warnRes.warnedChunkIds > 0)

	-- Mark first warned chunk as inActiveCombat during warning window -> must be skipped!
	local firstWarned = warnRes.warnedChunkIds[1]
	w1.chunks[firstWarned].inActiveCombat = true
	local okRef, refRes = DynamicWorldService.ApplyChunkRefreshBatch(w1, 2060)
	check("R10_A26_combat_chunk_skipped_at_apply", okRef and table.find(refRes.skippedProtectedIds, firstWarned) ~= nil)
	check("R10_A26_nav_version_bumped_on_refresh", refRes.navigationVersion > 1)
	w1.chunks[firstWarned].inActiveCombat = false

	-- A26: A* pathfinding + ValidatePathResult staleness detection
	local okPath, pathRes = DynamicWorldService.FindPathAStar(w1, w1.players[1].villageChunkId, "c_0_0")
	check("R10_A26_astar_finds_path_to_citadel", okPath and pathRes.chunks[1] == w1.players[1].villageChunkId and pathRes.chunks[#pathRes.chunks] == "c_0_0")
	local validNow = DynamicWorldService.ValidatePathResult(w1, pathRes)
	check("R10_A26_path_valid_before_refresh", validNow == true)

	-- Trigger another refresh -> old path becomes stale
	DynamicWorldService.WarnChunkRefresh(w1, 3000)
	DynamicWorldService.ApplyChunkRefreshBatch(w1, 3060)
	local validAfter, staleReason = DynamicWorldService.ValidatePathResult(w1, pathRes)
	check("R10_A26_path_stale_after_refresh", validAfter == false and staleReason == "StaleNavigationVersion")

	-- A27: 3-stage Fog of War anti-info-leak
	-- Far chunk (4,4) should be Unexplored (0) for player 1 at (-4,-2)
	local okF0, snap0 = DynamicWorldService.GetChunkSnapshotForPlayer(w1, 1, "c_4_4")
	check("R10_A27_fog_stage0_no_info_leak", okF0 and snap0.fogState == 0 and snap0.biome == nil and snap0.nodes == nil and snap0.ownerUserId == nil)

	-- Move observer to (0,0) -> Stage 2 ActiveVision, then move away -> downgrades to Stage 1 Explored (never back to 0!)
	DynamicWorldService.UpdatePlayerVision(w1, 1, { "c_0_0" }, 1)
	local okF2, snap2 = DynamicWorldService.GetChunkSnapshotForPlayer(w1, 1, "c_0_0")
	check("R10_A27_fog_stage2_shows_live_state", okF2 and snap2.fogState == 2 and snap2.biome == "AncientCitadel" and snap2.nodes ~= nil)

	DynamicWorldService.UpdatePlayerVision(w1, 1, {}, 1)
	local okF1, snap1 = DynamicWorldService.GetChunkSnapshotForPlayer(w1, 1, "c_0_0")
	check("R10_A27_fog_stage1_explored_no_live_leak", okF1 and snap1.fogState == 1 and snap1.biome == "AncientCitadel" and snap1.nodes == nil and snap1.ownerUserId == nil)

	-- World Event / R15 WorldBoss hook
	local okEvt, evtRes = DynamicWorldService.TriggerWorldEventHook(w1, "c_0_0", "WorldBossR15", { bossId = "Titan" }, 3100)
	check("R10_event_r15_boss_hook", okEvt and evtRes.eventType == "WorldBossR15")
	check("R10_clear_event_hook", DynamicWorldService.ClearWorldEventHook(w1, "c_0_0") == true)
end

-- ============================================================================
-- SECTION 5: R11 + P3-G0 — Authoritative Conquest, External Structures & Rejoin (A27–A29)
-- ============================================================================
do
	check("R11_provisional_flags", TerritoryConfigV05.PROVISIONAL_UNAPPROVED == true and TerritoryConfigV05.ENABLED_IN_PRODUCTION == false)

	local now = 4000
	local _, w = DynamicWorldService.CreateWorld("wr_r11", 777, { WorldConfig = WorldConfigV05 })
	DynamicWorldService.AllocatePlayerVillage(w, 10, now)
	DynamicWorldService.AllocatePlayerVillage(w, 20, now)
	local tState = TerritoryConquestService.CreateTerritoryState(w, TerritoryConfigV05)
	local cStateR11 = ArmyCombatServiceV05.CreateCombatState("wr_r11", CombatConfigV05)
	local r11Deps = deepCopy(fullDeps)
	r11Deps.combatState = cStateR11

	local rec10 = createFreshV8Record(10, "sess_10", now)
	local rec20 = createFreshV8Record(20, "sess_20", now)
	rec10.operations.sessionFence.serverWorldRunId = "wr_r11"

	-- P3-G0: Forged boolean serverVerified=true WITHOUT authoritative battle record MUST be rejected!
	local okForged, resForged = TerritoryConquestService.ResolveConquest(w, tState, rec10, {
		battleId = "b_forged", chunkId = "c_1_1",
		battleResult = { serverVerified = true, allEnemiesDefeated = true, winnerUserId = 10, worldRunId = "wr_r11" },
	}, now, r11Deps)
	check("P3G0_forged_boolean_conquest_rejected", not okForged and resForged.code == "UnknownAuthoritativeBattle")

	-- Helper to run a real authoritative battle on a chunk
	local function winChunkBattle(battleId: string, chunkId: string, uid: number, tNow: number)
		local enemy = { unitId = battleId .. "_e1", class = "Cavalry", faction = "Bandits", alive = true, hp = 15, defense = 0, x = 2, z = 0, worldRunId = "wr_r11" }
		local soldier = { unitId = battleId .. "_s1", class = "Infantry", ownerUserId = uid, faction = "P" .. tostring(uid), alive = true, hp = 120, attack = 25, defense = 10, x = 0, z = 0, worldRunId = "wr_r11" }
		ArmyCombatServiceV05.StartAuthoritativeBattle(cStateR11, {
			battleId = battleId, contextName = "Conquest", chunkId = chunkId, chunkGeneration = w.chunks[chunkId].generation,
			enemyUnitIds = { enemy.unitId }, now = tNow,
		})
		ArmyCombatServiceV05.ExecuteAttack(cStateR11, soldier, enemy, "Conquest", tNow, { battleId = battleId }, fullDeps)
	end

	-- A27: Real authoritative battle -> PvE conquest succeeds + battleId dedup
	winChunkBattle("b_101", "c_1_1", 10, now)
	local okConq, resConq = TerritoryConquestService.ResolveConquest(w, tState, rec10, {
		battleId = "b_101", chunkId = "c_1_1",
	}, now, r11Deps)
	check("R11_A27_valid_conquest_succeeds", okConq and resConq.ownerUserId == 10 and w.chunks["c_1_1"].ownerUserId == 10)

	local okDup, resDup = TerritoryConquestService.ResolveConquest(w, tState, rec10, {
		battleId = "b_101", chunkId = "c_1_1",
	}, now, r11Deps)
	check("R11_A27_conquest_battleId_idempotent", okDup and resDup.idempotent == true)

	-- A27/A40: PvP territory attack by player 20 on player 10's chunk blocked
	winChunkBattle("b_pvp_try", "c_1_1", 20, now + 5)
	local okPvp, resPvp = TerritoryConquestService.ResolveConquest(w, tState, rec20, {
		battleId = "b_pvp_try", chunkId = "c_1_1",
	}, now + 5, r11Deps)
	check("R11_A27_pvp_territory_attack_blocked", not okPvp and resPvp.code == "PvPTerritoryAttackDisabled")

	-- A27: Player 20 cannot harvest player 10's territory
	local canHarv20, harvReason = TerritoryConquestService.CanHarvestChunkResource(w, tState, "c_1_1", 20)
	check("R11_A27_other_player_harvest_blocked", not canHarv20 and harvReason == "OwnedByAnotherPlayer")

	-- A27/A08: R4 600s Merge cooldown blocks new conquest
	rec10.kingdom.mergeProtectionUntil = now + 500
	winChunkBattle("b_merge_cd", "c_1_2", 10, now + 10)
	local okMergeCd, _resMergeCd = TerritoryConquestService.ResolveConquest(w, tState, rec10, {
		battleId = "b_merge_cd", chunkId = "c_1_2",
	}, now + 10, r11Deps)
	check("R11_A27_merge_600s_cooldown_blocks_new_conquest", not okMergeCd)
	rec10.kingdom.mergeProtectionUntil = 0

	-- A27: External structures (Keep/House forbidden; ForwardBarracks timed construction succeeds & adds cap)
	local okForb, resForb = TerritoryConquestService.BuildExternalStructure(w, tState, rec10, {
		userId = 10, chunkId = "c_1_1", structureType = "Keep", operationId = "ext_forb_1",
	}, now, fullDeps)
	check("R11_A27_forbidden_external_keep_rejected", not okForb and resForb.code == "ForbiddenExternalBuilding")

	local okFb, _resFb = TerritoryConquestService.BuildExternalStructure(w, tState, rec10, {
		userId = 10, chunkId = "c_1_1", structureType = "ForwardBarracks", soldierClass = "Infantry", operationId = "ext_fb_1",
	}, now, fullDeps)
	check("R11_A27_forward_barracks_built_and_adds_cap", okFb and TerritoryConquestService.GetExternalSoldierCapBonus(tState, 10, "Infantry") == 4)
	check("R11_A27_external_production_offline_ineligible", TerritoryConquestService.GetOfflineEligibleExternalProduction() == 0)

	-- A28: Zero guards NEVER auto-loses territory
	local zeroGuard = TerritoryConquestService.CheckZeroGuardAutoLoss(w, tState, "c_1_1")
	check("R11_A28_zero_guard_never_auto_loses", zeroGuard.autoLost == false)

	-- A28: Bandit counterattack loss clears structures & suspends external templates, preserves surviving NPCs
	rec10.kingdom.npcAssignments = {
		{ templateId = "tpl_c11", isExternalTarget = true, targetChunkId = "c_1_1", status = "Active" },
	}
	local okLoss, resLoss = TerritoryConquestService.ResolveTerritoryLossFromBanditCounterattack(w, tState, rec10, "c_1_1", {
		serverVerified = true, banditsWon = true,
	}, now + 50)
	check("R11_A28_bandit_loss_clears_and_suspends_safely",
		okLoss and resLoss.lost == true and resLoss.clearedStructureCount == 1
		and rec10.kingdom.npcAssignments[1].status == "SuspendedExternalLoss"
		and resLoss.survivingNpcsPreserved == true
	)

	-- A29 + P3-G0: 300s Rejoin bridge wired to real R3 SessionFenceRejoin (bare sessionId rejected!)
	winChunkBattle("b_102", "c_2_2", 10, now + 60)
	TerritoryConquestService.ResolveConquest(w, tState, rec10, {
		battleId = "b_102", chunkId = "c_2_2",
	}, now + 60, r11Deps)
	local rejoinBridge = TerritoryConquestService.CreateRejoinBridge(w, tState, SessionFenceRejoin)

	local okBareDisc, resBareDisc = rejoinBridge.OnPlayerDisconnected(10, "bare_string_not_allowed" :: any, now + 100)
	check("P3G0_rejoin_rejects_bare_sessionId_string", not okBareDisc and resBareDisc.code == "InvalidSessionHandle")

	local sess10 = {
		userId = 10, sessionId = "sess_10", serverWorldRunId = "wr_r11", kingdomId = rec10.kingdom.kingdomId,
		saveRevision = 1, generation = 1, fenceGeneration = 0, lockExpiresAt = now + 500, active = true,
	}
	rejoinBridge.OnPlayerDisconnected(10, sess10, now + 100)
	check("P3G0_disconnect_revokes_old_session_active", sess10.active == false)
	local canHarvDisc, discReason = TerritoryConquestService.CanHarvestChunkResource(w, tState, "c_2_2", 10)
	check("R11_A29_zero_production_while_disconnected", not canHarvDisc and discReason == "DisconnectedZeroProduction")

	local wrongWorldSess = {
		userId = 10, sessionId = "sess_10_other", serverWorldRunId = "wr_other_server", kingdomId = rec10.kingdom.kingdomId,
		saveRevision = 1, generation = 1, fenceGeneration = 0, lockExpiresAt = now + 500, active = true,
	}
	local okWrongWorld, resWrongWorld = rejoinBridge.OnPlayerRejoined(10, rec10, wrongWorldSess, now + 200)
	check("R11_A29_cross_server_rejoin_rejected", not okWrongWorld and resWrongWorld.code == "CrossServerWorldMismatch")

	-- Valid same-world rejoin with authoritative SessionHandle
	rec10.operations.sessionFence = { sessionId = "sess_10_b", serverWorldRunId = "wr_r11", sessionLockExpiresAt = now + 600, fenceGeneration = 1 }
	local sess10b = {
		userId = 10, sessionId = "sess_10_b", serverWorldRunId = "wr_r11", kingdomId = rec10.kingdom.kingdomId,
		saveRevision = 1, generation = 1, fenceGeneration = 1, lockExpiresAt = now + 600, active = true,
	}
	local okRejoin, resRejoin = rejoinBridge.OnPlayerRejoined(10, rec10, sess10b, now + 200)
	check("R11_A29_same_world_rejoin_within_300s_succeeds", okRejoin and #resRejoin.preservedTerritories == 1)

	-- Expire after >300s releases world-scoped territory
	rejoinBridge.OnPlayerDisconnected(10, sess10b, now + 300)
	local expired = rejoinBridge.ExpireStaleRejoins(now + 605)
	check("R11_A29_rejoin_expiry_releases_world_territory", #expired == 1 and w.chunks["c_2_2"].ownerUserId == nil)
end

-- ============================================================================
-- SECTION 6: R12 — Army, Formations, Combat & Paid Auto-Replenish (A30–A32)
-- ============================================================================
do
	check("R12_provisional_flags", CombatConfigV05.PROVISIONAL_UNAPPROVED == true and CombatConfigV05.ENABLED_IN_PRODUCTION == false)

	local cState = ArmyCombatServiceV05.CreateCombatState("wr_r12", CombatConfigV05)

	-- A30: +25% counter triangle
	check("R12_A30_counter_infantry_beats_cavalry", CombatConfigV05.GetCounterMultiplier("Infantry", "Cavalry") == 1.25)
	check("R12_A30_counter_cavalry_beats_archer", CombatConfigV05.GetCounterMultiplier("Cavalry", "Archer") == 1.25)
	check("R12_A30_counter_archer_beats_infantry", CombatConfigV05.GetCounterMultiplier("Archer", "Infantry") == 1.25)
	check("R12_A30_mage_neutral_triangle", CombatConfigV05.GetCounterMultiplier("Mage", "Infantry") == 1.0)

	-- A30: Single attack cooldown authority (F02: normal enemy & WorldBoss share cooldown!)
	local inf = { unitId = "u_inf_1", class = "Infantry", ownerUserId = 1, faction = "P1", alive = true, hp = 120, attack = 20, defense = 10, x = 0, z = 0, worldRunId = "wr_r12" }
	local cav = { unitId = "e_cav_1", class = "Cavalry", ownerUserId = nil, faction = "Bandits", alive = true, hp = 140, attack = 20, defense = 10, x = 3, z = 0, worldRunId = "wr_r12" }
	local boss = { unitId = "wb_1", class = "Infantry", ownerUserId = nil, faction = "WorldBoss", alive = true, hp = 1000, attack = 30, defense = 10, x = 3, z = 0, worldRunId = "wr_r12" }

	local okA1, resA1 = ArmyCombatServiceV05.ExecuteAttack(cState, inf, cav, "WorldCombat", 10.0, nil, fullDeps)
	check("R12_A30_first_attack_succeeds_with_counter", okA1 and resA1.counterMultiplier == 1.25 and resA1.actualDamage == 20)

	-- Immediate WorldBoss attack within cooldown MUST fail (F02!)
	local okA2, resA2 = ArmyCombatServiceV05.ExecuteAttack(cState, inf, boss, "WorldBoss", 10.2, nil, fullDeps)
	check("R12_A30_F02_shared_cooldown_blocks_worldboss_double_attack", not okA2 and resA2.code == "OnCooldown")

	-- A30: Overkill excluded + deterministic Mage AoE splash
	local mage = { unitId = "u_mage_1", class = "Mage", ownerUserId = 1, faction = "P1", alive = true, hp = 75, attack = 40, defense = 5, x = 0, z = 0, worldRunId = "wr_r12" }
	local lowMob = { unitId = "e_low", class = "Infantry", faction = "Bandits", alive = true, hp = 5, defense = 0, x = 10, z = 0, worldRunId = "wr_r12" }
	local near1 = { unitId = "e_n1", class = "Infantry", faction = "Bandits", alive = true, hp = 50, defense = 0, x = 12, z = 0, worldRunId = "wr_r12" }
	local near2 = { unitId = "e_n2", class = "Infantry", faction = "Bandits", alive = true, hp = 50, defense = 0, x = 14, z = 0, worldRunId = "wr_r12" }

	local okMage, resMage = ArmyCombatServiceV05.ExecuteAttack(cState, mage, lowMob, "WorldCombat", 20.0, {
		nearbyEnemies = { near2, near1 },
	}, fullDeps)
	check("R12_A30_overkill_excluded", okMage and resMage.actualDamage == 5 and resMage.overkillExcluded == 35)
	check("R12_A30_deterministic_mage_aoe_splash", #resMage.splashHits == 2 and resMage.splashHits[1].unitId == "e_n1")

	-- A31: Formations purely positional (damageMultiplier == 1.0, defenseMultiplier == 1.0)
	local okForm, formRes = ArmyCombatServiceV05.ComputeFormationPositions(CombatConfigV05, "Defensive", 0, 0, 0, { inf, mage })
	check("R12_A31_formation_zero_hidden_multipliers", okForm and formRes.damageMultiplier == 1.0 and formRes.defenseMultiplier == 1.0 and #formRes.positions == 2)

	-- A31: Group isolation (no double-group membership, guard units protected, Stop/Hold bumps commandGeneration)
	local guardUnit = { unitId = "u_guard_1", class = "Infantry", ownerUserId = 1, isGuard = true }
	local okGuardGrp, resGuardGrp = ArmyCombatServiceV05.CreateOrUpdateArmyGroup(cState, 1, "grp_1", { guardUnit }, "Balanced")
	check("R12_A31_guard_unit_protected_from_army_group", not okGuardGrp and resGuardGrp.code == "GuardUnitProtected")

	local okG1 = ArmyCombatServiceV05.CreateOrUpdateArmyGroup(cState, 1, "grp_1", { inf }, "Balanced")
	local okG2, resG2 = ArmyCombatServiceV05.CreateOrUpdateArmyGroup(cState, 1, "grp_2", { inf }, "Offensive")
	check("R12_A31_no_double_group_membership", okG1 and not okG2 and resG2.code == "UnitAlreadyInAnotherGroup")

	local prevGen = cState.groups["grp_1"].commandGeneration
	local okStop, resStop = ArmyCombatServiceV05.IssueGroupCommand(cState, 1, "grp_1", "Stop", nil, 30)
	check("R12_A31_F07_stop_bumps_command_generation", okStop and resStop.commandGeneration == prevGen + 1)

	-- A32: Temporary copy death (CollectionArena/Encounter) NEVER deletes real soldier
	local rec = createFreshV8Record(1, "sess_r12", 5000)
	rec.kingdom.soldiers = { { soldierId = "u_inf_1", class = "Infantry" } }
	local okCopyDeath, resCopyDeath = ArmyCombatServiceV05.ProcessUnitDeath(cState, rec, inf, "CollectionArena", "death_arena_1", 5000, nil, fullDeps)
	check("R12_A32_arena_copy_death_preserves_real_soldier", okCopyDeath and resCopyDeath.realUnitDeleted == false and #rec.kingdom.soldiers == 1)

	-- A32: Real open-world death deletes real soldier, preserves permanent collection, runs paid auto-replenish (deduped, blocked on Merge)
	local trainCalls = 0
	local mockTrainFn = function(_record: any, req: any, _now: number)
		trainCalls += 1
		return true, { operationId = req.operationId, charged = true }
	end
	local okMergeBlocked, resMergeBlocked = ArmyCombatServiceV05.TryPaidAutoReplenish(cState, rec, inf, "death_merge_1", 5000, {
		autoReplenishEnabled = true, isMergeReset = true,
	}, { startTrainingFn = mockTrainFn })
	check("R12_A32_auto_replenish_blocked_on_merge_reset", not okMergeBlocked and resMergeBlocked.code == "BlockedOnMergeReset")

	local okRealDeath, resRealDeath = ArmyCombatServiceV05.ProcessUnitDeath(cState, rec, inf, "WorldCombat", "death_world_1", 5000, {
		autoReplenishEnabled = true,
	}, { startTrainingFn = mockTrainFn })
	check("R12_A32_real_death_deletes_soldier_keeps_collection_and_pays_replenish",
		okRealDeath and resRealDeath.realUnitDeleted == true and #rec.kingdom.soldiers == 0
		and rec.profile.collection.StandardInfantry.stage == 1
		and resRealDeath.autoReplenish.ok == true and trainCalls == 1
	)

	-- Duplicate deathId does NOT trigger second paid training
	local okReplDup, resReplDup = ArmyCombatServiceV05.TryPaidAutoReplenish(cState, rec, inf, "death_world_1", 5005, {
		autoReplenishEnabled = true,
	}, { startTrainingFn = mockTrainFn })
	check("R12_A32_auto_replenish_deathId_idempotent", okReplDup and resReplDup.idempotent == true and trainCalls == 1)

	-- HUD helper formatting for R9-R12
	local armySnap = ArmyCombatServiceV05.BuildArmyHudSnapshot(cState, 1)
	local armyFmt = WorldArmyV05PanelHelper.FormatArmySummary(armySnap)
	check("R12_hud_helper_formats_army_summary", armyFmt.groupCount == 1)
end

-- ============================================================================
-- SECTION 7: 20-Step Integrated E2E R4–R12 Mechanical Scenario
-- ============================================================================
do
	local now = 10000
	local adapter = createMockAdapter()
	local rec = createFreshV8Record(900, "sess_e2e", now)
	adapter:_seed("player_900", rec)
	local rev = 1

	-- Step 1: Create deterministic 81-chunk world with R7 plot reservation registry
	local plotReg = VillageNpcService.CreateWorldPlotReservationRegistry()
	local okW, world = DynamicWorldService.CreateWorld("wr_e2e", 99999, { WorldConfig = WorldConfigV05, plotReservationRegistry = plotReg })
	check("E2E_01_world_created", okW and #world.chunkOrder == 81)

	-- Step 2: Allocate player village with 20x20 plot reserve & nearby Forest/Quarry
	local okAlloc, allocRes = DynamicWorldService.AllocatePlayerVillage(world, 900, now)
	check("E2E_02_village_allocated", okAlloc and allocRes.villageChunkId ~= nil and allocRes.anchorId ~= nil)

	-- Step 3: R4 Progression check (Merge 0 -> Infantry unlocked, Cavalry locked)
	check("E2E_03_r4_merge0_class_gate",
		ProgressionResolver.EvaluateAccess(rec, "Infantry", ProgressionConfigV05).allowed == true
		and ProgressionResolver.EvaluateAccess(rec, "Cavalry", ProgressionConfigV05).allowed == false
	)

	-- Step 4: R5 Economy balance & capacity check
	local woodCap = EconomyLedgerService.GetCapacity(rec, "Wood", fullDeps)
	check("E2E_04_r5_storage_cap_positive", woodCap > 0)

	-- Step 5: R8 Grant Race duplicate -> Stage 2
	local gRace = CollectionService.GrantCollectionItem(adapter, {
		operationId = "e2e_race_2", userId = 900, expectedSessionId = "sess_e2e",
		expectedRevision = rev, expectedGeneration = 1, now = now, itemId = "Race_Human",
	}, fullDeps)
	rev = gRace.newRevision
	rec = gRace.authoritativeRecord
	check("E2E_05_r8_race_stage2", gRace.status == "Committed" and gRace.summary and gRace.summary.newStage == 2)

	-- Step 6: R9 Evaluate contextual stat in WorldCombat vs CollectionArena
	local wcEval = ModifierServiceV05.EvaluateStat(20, "soldierDamage", rec, "WorldCombat", {
		unitVariantId = "StandardInfantry", verifiedGamePasses = { DamagePass = true },
	}, fullDeps)
	local arEval = ModifierServiceV05.EvaluateStat(20, "soldierDamage", rec, "CollectionArena", {
		unitVariantId = "StandardInfantry", verifiedGamePasses = { DamagePass = true },
	}, fullDeps)
	check("E2E_06_r9_context_separation", wcEval.finalValue > arEval.finalValue)

	-- Step 7: R10 A* path from village to target chunk (1,1)
	local okPath, pathRes = DynamicWorldService.FindPathAStar(world, allocRes.villageChunkId, "c_1_1")
	check("E2E_07_r10_astar_path_found", okPath and #pathRes.chunks >= 2)

	-- Step 8: R10 Move observer -> ActiveVision on (1,1)
	DynamicWorldService.UpdatePlayerVision(world, 900, { "c_1_1" }, 1)
	local _, visSnap = DynamicWorldService.GetChunkSnapshotForPlayer(world, 900, "c_1_1")
	check("E2E_08_r10_active_vision", visSnap.fogState == 2)

	-- Step 9: R12 Create combat state & army group with Balanced formation
	local cState = ArmyCombatServiceV05.CreateCombatState("wr_e2e", CombatConfigV05)
	local u1 = { unitId = "e2e_s1", class = "Infantry", ownerUserId = 900, faction = "P900", alive = true, hp = 120, attack = 20, defense = 10, x = 0, z = 0, worldRunId = "wr_e2e" }
	rec.kingdom.soldiers = { { soldierId = "e2e_s1", class = "Infantry" } }
	local okGrp = ArmyCombatServiceV05.CreateOrUpdateArmyGroup(cState, 900, "e2e_g1", { u1 }, "Balanced")
	check("E2E_09_r12_army_group_created", okGrp)

	-- Step 10: R12 Execute authoritative battle + R9-powered combat attack against chunk bandit
	local bandit = { unitId = "e2e_b1", class = "Cavalry", faction = "Bandits", alive = true, hp = 15, defense = 0, x = 2, z = 0, worldRunId = "wr_e2e" }
	ArmyCombatServiceV05.StartAuthoritativeBattle(cState, {
		battleId = "e2e_battle_1", contextName = "Conquest", chunkId = "c_1_1", chunkGeneration = world.chunks["c_1_1"].generation,
		enemyUnitIds = { "e2e_b1" }, now = now + 10,
	})
	local okHit, hitRes = ArmyCombatServiceV05.ExecuteAttack(cState, u1, bandit, "Conquest", now + 10, {
		battleId = "e2e_battle_1", attackerRecord = rec, attackerRuntimeInputs = { unitVariantId = "StandardInfantry" },
	}, fullDeps)
	check("E2E_10_r12_r9_combat_kills_bandit", okHit and #hitRes.killedTargetIds == 1 and hitRes.actualDamage == 15 and hitRes.battleCompleted == true)

	-- Step 11: R11 Resolve conquest from authoritative battle record
	local tState = TerritoryConquestService.CreateTerritoryState(world, TerritoryConfigV05)
	local e2eDeps = deepCopy(fullDeps)
	e2eDeps.combatState = cState
	local okConq = TerritoryConquestService.ResolveConquest(world, tState, rec, {
		battleId = "e2e_battle_1", chunkId = "c_1_1",
	}, now + 15, e2eDeps)
	check("E2E_11_r11_territory_conquered", okConq and world.chunks["c_1_1"].ownerUserId == 900)

	-- Step 12: R10 Chunk refresh skips player's conquered chunk (1,1)
	local isProtConq = DynamicWorldService.IsChunkProtectedFromRefresh(world, world.chunks["c_1_1"], now + 100)
	check("E2E_12_r10_conquered_chunk_protected_from_refresh", isProtConq == true)

	-- Step 13: R11 Build ForwardBarracks on conquered chunk (1,1) spending via R5
	local okExt = TerritoryConquestService.BuildExternalStructure(world, tState, rec, {
		userId = 900, chunkId = "c_1_1", structureType = "ForwardBarracks", soldierClass = "Infantry", operationId = "e2e_fb_1",
	}, now + 20, fullDeps)
	check("E2E_13_r11_forward_barracks_built", okExt and TerritoryConquestService.GetExternalSoldierCapBonus(tState, 900, "Infantry") == 4)

	-- Step 14: R10 Harvest resource node on conquered chunk + P2-F02 deliver load
	local nodeId = world.chunks["c_1_1"].nodes[1].nodeId
	local okHarv, harvRes = DynamicWorldService.HarvestResourceNode(world, 900, "c_1_1", nodeId, 20, now + 25, {
		ownershipChecker = function(c, uid) return TerritoryConquestService.CanHarvestChunkResource(world, tState, c.chunkId, uid) end,
	})
	check("E2E_14_r10_r11_harvest_on_owned_chunk", okHarv and harvRes.harvested == 20)

	-- Step 15: R7 P2-F02 worker load delivery with dedup
	rec.kingdom.workers = { { workerId = "w_e2e", alive = true, state = "Gathering", generation = 1 } }
	local deliv = VillageNpcService.DeliverWorkerLoad(rec, "w_e2e", "e2e_load_1", harvRes.resourceType, harvRes.harvested, fullDeps, {
		maxCarryCapacity = 25,
	})
	check("E2E_15_r7_worker_load_delivered", deliv.ok == true and deliv.accepted == 20)

	-- Step 16: R11 Disconnect + Rejoin within 300s using real SessionHandle preserves territory
	local bridge = TerritoryConquestService.CreateRejoinBridge(world, tState, SessionFenceRejoin)
	rec.operations.sessionFence.serverWorldRunId = "wr_e2e"
	local sessE2e = {
		userId = 900, sessionId = "sess_e2e", serverWorldRunId = "wr_e2e", kingdomId = rec.kingdom.kingdomId,
		saveRevision = rec.operations.saveRevision, generation = 1, fenceGeneration = 0, lockExpiresAt = now + 500, active = true,
	}
	bridge.OnPlayerDisconnected(900, sessE2e, now + 30)
	rec.operations.sessionFence = { sessionId = "sess_e2e_2", serverWorldRunId = "wr_e2e", sessionLockExpiresAt = now + 500, fenceGeneration = 1 }
	local sessE2e2 = {
		userId = 900, sessionId = "sess_e2e_2", serverWorldRunId = "wr_e2e", kingdomId = rec.kingdom.kingdomId,
		saveRevision = rec.operations.saveRevision, generation = 1, fenceGeneration = 1, lockExpiresAt = now + 500, active = true,
	}
	local okRej, rejRes = bridge.OnPlayerRejoined(900, rec, sessE2e2, now + 120)
	check("E2E_16_r11_rejoin_preserves_territory", okRej and #rejRes.preservedTerritories == 1)

	-- Step 17: R11 Same-world Merge preserves owned territory
	local mPres = TerritoryConquestService.OnPlayerMergedSameWorld(world, tState, 900)
	check("E2E_17_r11_same_world_merge_preserves_territory", mPres.preservedCount == 1)

	-- Step 18: R12 Stop command invalidates chase order via commandGeneration
	local okCmd, cmdRes = ArmyCombatServiceV05.IssueGroupCommand(cState, 900, "e2e_g1", "Stop", nil, now + 130)
	check("E2E_18_r12_stop_command_fences_generation", okCmd and cmdRes.commandGeneration >= 2)

	-- Step 19: R12 Real open-world death removes real soldier while preserving R8 collection
	local okDie, dieRes = ArmyCombatServiceV05.ProcessUnitDeath(cState, rec, u1, "WorldCombat", "e2e_death_1", now + 140, nil, fullDeps)
	check("E2E_19_r12_real_death_preserves_r8_collection", okDie and dieRes.realUnitDeleted and rec.profile.collection.Race_Human.stage == 2)

	-- Step 20: Pure HUD helpers format all R8–R12 snapshots without error
	local hWorld = WorldArmyV05PanelHelper.FormatWorldSummary(DynamicWorldService.BuildWorldHudSnapshot(world, 900))
	local hTerr = WorldArmyV05PanelHelper.FormatTerritorySummary(TerritoryConquestService.BuildTerritoryHudSnapshot(world, tState, 900))
	local hArmy = WorldArmyV05PanelHelper.FormatArmySummary(ArmyCombatServiceV05.BuildArmyHudSnapshot(cState, 900))
	check("E2E_20_hud_helpers_all_valid", hWorld.worldRunId == "wr_e2e" and hTerr.pvpStatus == "PvE Protected" and hArmy.groupCount == 1)
end

-- ============================================================================
-- SECTION 8: Offline Lua VM Micro-Benchmarks (NOT Live Roblox FPS/Replication)
-- ============================================================================
do
	local t0 = os.clock()
	local _, bw = DynamicWorldService.CreateWorld("wr_bench", 12345, { WorldConfig = WorldConfigV05 })
	local tWorldMs = (os.clock() - t0) * 1000

	local t1 = os.clock()
	for _ = 1, 50 do
		DynamicWorldService.FindPathAStar(bw, "c_-4_-4", "c_4_4")
	end
	local tAstarMs = (os.clock() - t1) * 1000

	local bRec = createFreshV8Record(999, "sess_b", 1000)
	local t2 = os.clock()
	for _ = 1, 1000 do
		ModifierServiceV05.EvaluateStat(100, "soldierDamage", bRec, "WorldCombat", { unitVariantId = "StandardInfantry" }, fullDeps)
	end
	local tModMs = (os.clock() - t2) * 1000

	local bCombat = ArmyCombatServiceV05.CreateCombatState("wr_bench", CombatConfigV05)
	local bAtk = { unitId = "ba", class = "Infantry", faction = "A", alive = true, hp = 99999, attack = 20, defense = 10, x = 0, z = 0, worldRunId = "wr_bench" }
	local bDef = { unitId = "bd", class = "Cavalry", faction = "B", alive = true, hp = 99999, attack = 20, defense = 10, x = 2, z = 0, worldRunId = "wr_bench" }
	local t3 = os.clock()
	for i = 1, 500 do
		ArmyCombatServiceV05.ExecuteAttack(bCombat, bAtk, bDef, "WorldCombat", i * 2.0, nil, fullDeps)
	end
	local tCombatMs = (os.clock() - t3) * 1000

	print(string.format(
		"OFFLINE_LUA_VM_BENCH (NOT live Roblox FPS): world81=%.2fms | astar50=%.2fms | mod1000=%.2fms | combat500=%.2fms",
		tWorldMs, tAstarMs, tModMs, tCombatMs
	))
	check("BENCH_all_timings_finite", tWorldMs >= 0 and tAstarMs >= 0 and tModMs >= 0 and tCombatMs >= 0)
end

print(string.format("R8_R12_PART2_TESTS: passed=%d failed=%d total=%d", passed, failed, passed + failed))
if failed > 0 then
	process.exit(1)
end
