-- tests/offline/r13_r19_part3_tests.luau
-- PART 3 (P3-G0 + R13–R19 + A33–A53 + Real Public API R4–R19 E2E + SchemaV8 Round-Trip + Offline Lua VM Bench):
-- Loads REAL production modules directly via @lune/luau.
-- NOTE: In-memory DataStore adapter tests & offline Lua VM timings verify contracts offline;
-- they are NOT live Roblox FPS, physics, replication, OrderedDataStore, or live DataStore guarantees.
-- Usage: lune run tests/offline/r13_r19_part3_tests.luau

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

-- Load REAL production modules (R3–R19)
local SchemaV8 = loadModule("src/ServerScriptService/Services/Persistence/SchemaV8.luau")
local DurableSettlement = loadModule("src/ServerScriptService/Services/Persistence/DurableSettlement.luau")
local SessionFenceRejoin = loadModule("src/ServerScriptService/Services/Persistence/SessionFenceRejoin.luau")
local MutationGuardV05 = loadModule("src/ServerScriptService/Services/Persistence/MutationGuardV05.luau")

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

local ModifierConfigV05 = loadModule("src/ReplicatedStorage/Shared/ModifierConfigV05.luau")
local ModifierServiceV05 = loadModule("src/ServerScriptService/Services/Modifiers/ModifierServiceV05.luau")

local WorldConfigV05 = loadModule("src/ReplicatedStorage/Shared/WorldConfigV05.luau")
local DynamicWorldService = loadModule("src/ServerScriptService/Services/World/DynamicWorldService.luau")

local TerritoryConfigV05 = loadModule("src/ReplicatedStorage/Shared/TerritoryConfigV05.luau")
local TerritoryConquestService = loadModule("src/ServerScriptService/Services/Territory/TerritoryConquestService.luau")

local CombatConfigV05 = loadModule("src/ReplicatedStorage/Shared/CombatConfigV05.luau")
local ArmyCombatServiceV05 = loadModule("src/ServerScriptService/Services/Combat/ArmyCombatServiceV05.luau")

local DefenseConfigV05 = loadModule("src/ReplicatedStorage/Shared/DefenseConfigV05.luau")
local DefenseRaidService = loadModule("src/ServerScriptService/Services/Defense/DefenseRaidService.luau")

local KingConfigV05 = loadModule("src/ReplicatedStorage/Shared/KingConfigV05.luau")
local KingServiceV05 = loadModule("src/ServerScriptService/Services/King/KingServiceV05.luau")

local WorldEventsConfigV05 = loadModule("src/ReplicatedStorage/Shared/WorldEventsConfigV05.luau")
local WorldEventsService = loadModule("src/ServerScriptService/Services/World/WorldEventsService.luau")

local DungeonConfigV05 = loadModule("src/ReplicatedStorage/Shared/DungeonConfigV05.luau")
local DungeonService = loadModule("src/ServerScriptService/Services/Dungeon/DungeonService.luau")

local MarketWheelConfigV05 = loadModule("src/ReplicatedStorage/Shared/MarketWheelConfigV05.luau")
local MarketWheelBuffService = loadModule("src/ServerScriptService/Services/Economy/MarketWheelBuffService.luau")

local ProgressionMetaConfigV05 = loadModule("src/ReplicatedStorage/Shared/ProgressionMetaConfigV05.luau")
local ProgressionMetaService = loadModule("src/ServerScriptService/Services/Progression/ProgressionMetaService.luau")

local ArenaConfigV05 = loadModule("src/ReplicatedStorage/Shared/ArenaConfigV05.luau")
local ArenaDuelServiceV05 = loadModule("src/ServerScriptService/Services/Arena/ArenaDuelServiceV05.luau")
local Part3V05PanelHelper = loadModule("src/StarterPlayer/StarterPlayerScripts/HUD/Part3V05PanelHelper.luau")

local function createAdapter()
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

local function makeV8Player(userId: number, sessionId: string, worldRunId: string, now: number): any
	local rec = SchemaV8.CreateDefaultRecord({ kingdomId = "K_" .. tostring(userId), serverWorldRunId = worldRunId })
	rec.operations.sessionFence = {
		sessionId = sessionId,
		serverWorldRunId = worldRunId,
		sessionLockExpiresAt = now + 36000,
		fenceGeneration = 1,
	}
	rec.operations.saveRevision = 1
	rec.kingdom.generation = 1
	rec.kingdom.keepLevel = 5
	rec.kingdom.plotSize = 12
	rec.kingdom.resources = { Wood = 1500, Stone = 1500, Food = 1500, Gold = 15000, Iron = 500 }
	rec.kingdom.buildings = {
		{ buildingId = "Keep_1", definitionId = "Keep", level = 5, gx = 0, gz = 0, localX = 0, localZ = 0 },
		{ buildingId = "House_1", definitionId = "House", level = 3, gx = -3, gz = -3, localX = -3, localZ = -3 },
		{ buildingId = "Barracks_1", definitionId = "Barracks", level = 3, gx = 3, gz = -3, localX = 3, localZ = -3 },
		{ buildingId = "GoldVault_1", definitionId = "GoldVault", level = 5, gx = -3, gz = 3, localX = -3, localZ = 3 },
		{ buildingId = "Warehouse_1", definitionId = "Warehouse", level = 5, gx = 3, gz = 3, localX = 3, localZ = 3 },
	}
	rec.kingdom.workers = {
		{ workerId = "w_1", alive = true, state = "Idle", generation = 1 },
		{ workerId = "w_2", alive = true, state = "Idle", generation = 1 },
	}
	rec.profile.shards = 200
	rec.profile.mergeCount = 0
	rec.profile.collection = {
		Race_Human = { stage = 1 },
		King_Starter = { stage = 1 },
		StandardWorker = { stage = 1 },
		StandardInfantry = { stage = 2 },
	}
	rec.profile.activeRaceId = "Race_Human"
	rec.profile.activeKingId = "King_Starter"
	return rec
end

local deps = {
	SchemaV8 = SchemaV8,
	DurableSettlement = DurableSettlement,
	SessionFenceRejoin = SessionFenceRejoin,
	MutationGuardV05 = MutationGuardV05,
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
	DefenseConfigV05 = DefenseConfigV05,
	DefenseRaidService = DefenseRaidService,
	KingConfigV05 = KingConfigV05,
	KingServiceV05 = KingServiceV05,
	WorldEventsConfigV05 = WorldEventsConfigV05,
	WorldEventsService = WorldEventsService,
	DungeonConfigV05 = DungeonConfigV05,
	DungeonService = DungeonService,
	MarketWheelConfigV05 = MarketWheelConfigV05,
	MarketWheelBuffService = MarketWheelBuffService,
	ProgressionMetaConfigV05 = ProgressionMetaConfigV05,
	ProgressionMetaService = ProgressionMetaService,
	ArenaConfigV05 = ArenaConfigV05,
	ArenaDuelServiceV05 = ArenaDuelServiceV05,
}

-- ============================================================================
-- 1. PROVISIONAL FLAG CHECKS (U16-U26)
-- ============================================================================
check("P3_provisional_flags_all_configs",
	DefenseConfigV05.PROVISIONAL_UNAPPROVED and not DefenseConfigV05.ENABLED_IN_PRODUCTION
	and KingConfigV05.PROVISIONAL_UNAPPROVED and not KingConfigV05.ENABLED_IN_PRODUCTION
	and WorldEventsConfigV05.PROVISIONAL_UNAPPROVED and not WorldEventsConfigV05.ENABLED_IN_PRODUCTION
	and DungeonConfigV05.PROVISIONAL_UNAPPROVED and not DungeonConfigV05.ENABLED_IN_PRODUCTION
	and MarketWheelConfigV05.PROVISIONAL_UNAPPROVED and not MarketWheelConfigV05.ENABLED_IN_PRODUCTION
	and MarketWheelConfigV05.ROBUX_GOLD_OR_SHARD_SALES_FORBIDDEN == true
	and ProgressionMetaConfigV05.PROVISIONAL_UNAPPROVED and not ProgressionMetaConfigV05.ENABLED_IN_PRODUCTION
	and ProgressionMetaConfigV05.LIVE_ORDERED_DATASTORE_ENABLED == false
	and ArenaConfigV05.PROVISIONAL_UNAPPROVED and not ArenaConfigV05.ENABLED_IN_PRODUCTION
	and ArenaConfigV05.ALLOW_PVP_IN_PROD == false and ArenaConfigV05.ALLOW_RNG_ARENA_IN_PROD == false
)

-- ============================================================================
-- 2. REAL PUBLIC API END-TO-END SCENARIO (R4–R19 + SchemaV8 Round-Trip!)
-- ============================================================================
do
	local now = 50000
	local adapter = createAdapter()
	local worldRunId = "wr_p3_e2e"
	local p1 = makeV8Player(1001, "sess_1001", worldRunId, now)
	local p2 = makeV8Player(1002, "sess_1002", worldRunId, now)
	p2.kingdom.soldiers = {} -- Player 2 has ZERO real army (tests CollectionArena A52!)
	adapter:_seed("player_1001", p1)
	adapter:_seed("player_1002", p2)
	local rev1 = 1
	local rev2 = 1

	-- (A) R7 Real Training API creates real soldier (NO fixture injection!)
	local trStart = VillageNpcService.StartTraining(adapter, {
		operationId = "e2e_train_1", userId = 1001, expectedSessionId = "sess_1001",
		expectedRevision = rev1, expectedGeneration = 1, now = now,
		unitClass = "Infantry", variantId = "StandardInfantry", sourceBuildingId = "Barracks_1",
	}, deps)
	check("E2E_R7_real_start_training", trStart.status == "Committed" and trStart.job ~= nil)
	rev1 = trStart.newRevision

	local trDone = VillageNpcService.CompleteTraining(adapter, {
		operationId = "e2e_train_done_1", userId = 1001, expectedSessionId = "sess_1001",
		expectedRevision = rev1, expectedGeneration = 1, now = now + 200, jobId = trStart.job.jobId, completionId = trStart.job.completionId,
	}, deps)
	check("E2E_R7_real_complete_training_creates_soldier", trDone.status == "Committed" and #trDone.authoritativeRecord.kingdom.soldiers == 1)
	rev1 = trDone.newRevision
	p1 = trDone.authoritativeRecord
	local trainedSoldierId = p1.kingdom.soldiers[1].soldierId

	-- (B) R10 World + R12 Authoritative Battle + R11 Conquest + Timed External Building
	local _, world = DynamicWorldService.CreateWorld(worldRunId, 202601, { WorldConfig = WorldConfigV05 })
	DynamicWorldService.AllocatePlayerVillage(world, 1001, now)
	local tState = TerritoryConquestService.CreateTerritoryState(world, TerritoryConfigV05)
	local cState = ArmyCombatServiceV05.CreateCombatState(worldRunId, CombatConfigV05)
	local eDeps = deepCopy(deps)
	eDeps.combatState = cState
	eDeps.adapter = adapter
	eDeps.world = world

	local u1 = { unitId = trainedSoldierId, class = "Infantry", ownerUserId = 1001, faction = "P1001", alive = true, hp = 120, attack = 25, defense = 10, x = 0, z = 0, worldRunId = worldRunId }
	local mob1 = { unitId = "mob_c11", class = "Cavalry", faction = "Bandits", alive = true, hp = 20, defense = 0, x = 2, z = 0, worldRunId = worldRunId }
	ArmyCombatServiceV05.StartAuthoritativeBattle(cState, {
		battleId = "battle_p3_1", contextName = "Conquest", chunkId = "c_1_1", chunkGeneration = world.chunks["c_1_1"].generation,
		enemyUnitIds = { "mob_c11" }, now = now + 210,
	})
	local okAtk, atkRes = ArmyCombatServiceV05.ExecuteAttack(cState, u1, mob1, "Conquest", now + 210, { battleId = "battle_p3_1" }, eDeps)
	check("E2E_P3G0_authoritative_battle_completed", okAtk and atkRes.battleCompleted == true)

	local okConq = TerritoryConquestService.ResolveConquest(world, tState, p1, { battleId = "battle_p3_1", chunkId = "c_1_1" }, now + 215, eDeps)
	check("E2E_R11_conquest_from_real_battle", okConq and world.chunks["c_1_1"].ownerUserId == 1001)

	local okExtStart, extStart = TerritoryConquestService.StartExternalConstruction(world, tState, p1, {
		userId = 1001, chunkId = "c_1_1", structureType = "ForwardBarracks", soldierClass = "Infantry",
		operationId = "ext_fb_p3", expectedSessionId = "sess_1001", expectedRevision = rev1, expectedGeneration = 1,
	}, now + 220, eDeps)
	check("E2E_P3G0_timed_external_build_started_with_atomic_spend", okExtStart and extStart.jobId ~= nil)
	rev1 = extStart.newRevision
	p1 = extStart.authoritativeRecord

	-- Premature completion rejected; completes after duration!
	local okEarly = TerritoryConquestService.CompleteExternalConstruction(world, tState, extStart.jobId, now + 225)
	check("E2E_P3G0_external_build_blocks_early_complete", not okEarly)
	local okExtDone, extDone = TerritoryConquestService.CompleteExternalConstruction(world, tState, extStart.jobId, now + 300, {
		adapter = adapter, userId = 1001, expectedSessionId = "sess_1001", expectedRevision = rev1, expectedGeneration = 1,
	})
	check("E2E_P3G0_external_build_completed", okExtDone and TerritoryConquestService.GetExternalSoldierCapBonus(tState, 1001, "Infantry") == 4)
	rev1 = extDone.newRevision
	p1 = extDone.authoritativeRecord

	-- (C) R13 Walls, Gates & NPC Raid (A33-A35)
	local syncRes = DefenseRaidService.SyncWallWithPlot(p1, deps)
	check("R13_A33_wall_sync_with_plot", syncRes.plotSize == 12 and syncRes.boundary ~= nil)

	local wStart = DefenseRaidService.StartWallUpgrade(adapter, {
		operationId = "wall_upg_1", userId = 1001, expectedSessionId = "sess_1001",
		expectedRevision = rev1, expectedGeneration = 1, now = now + 310,
	}, deps)
	check("R13_A33_wall_upgrade_started", wStart.status == "Committed" and wStart.job ~= nil)
	rev1 = wStart.newRevision

	local wDone = DefenseRaidService.CompleteWallUpgrade(adapter, {
		operationId = "wall_done_1", jobId = wStart.job.jobId, userId = 1001, expectedSessionId = "sess_1001",
		expectedRevision = rev1, expectedGeneration = 1, now = now + 400,
	}, deps)
	check("R13_A33_wall_upgrade_completed", wDone.status == "Committed" and wDone.newWallLevel == 1)
	rev1 = wDone.newRevision
	p1 = wDone.authoritativeRecord

	DefenseRaidService.SetGatePermission(p1, "North", "Allies", DefenseConfigV05)
	check("R13_A33_gate_permissions_enforced",
		DefenseRaidService.CanTraverseGate(p1, "North", 1001, 1002, true) == true
		and DefenseRaidService.CanTraverseGate(p1, "North", 1001, 9999, false) == false
	)

	local dState = DefenseRaidService.CreateDefenseState(worldRunId, DefenseConfigV05)
	-- Offline player CANNOT receive new raid (A34)
	local okOffRaid, resOffRaid = DefenseRaidService.ScheduleRaid(dState, p1, {
		userId = 1001, targetType = "MainVillage", isPlayerOnline = false, wavePower = 100, now = now + 410,
	})
	check("R13_A34_offline_player_no_new_raid", not okOffRaid and resOffRaid.code == "OfflinePlayerCannotBeRaided")

	local okSched, raid = DefenseRaidService.ScheduleRaid(dState, p1, {
		userId = 1001, targetType = "MainVillage", isPlayerOnline = true, wavePower = 100, now = now + 410,
	})
	check("R13_A34_raid_scheduled", okSched and raid.state == "Scheduled")
	DefenseRaidService.WarnRaid(dState, p1, raid.raidId, now + 415)
	check("R13_A34_workers_auto_retreat_and_merge_blocked",
		p1.kingdom.workers[1].state == "SafeRetreat"
		and DefenseRaidService.HasActiveRaidForPlayer(dState, 1001) == true
	)
	local okEarlyStart = DefenseRaidService.StartRaid(dState, raid.raidId, now + 420)
	check("R13_A34_raid_enforces_30s_warning", not okEarlyStart)
	local okStartRaid = DefenseRaidService.StartRaid(dState, raid.raidId, now + 445)
	check("R13_A34_raid_active_with_auto_defense", okStartRaid and raid.autoDefenseEngaged == true)

	local okResRaid, raidRes = DefenseRaidService.ResolveRaid(dState, p1, raid.raidId, { defendersWon = false }, now + 460, eDeps)
	check("R13_A33_A34_main_village_never_lost_and_capped_damage",
		okResRaid and raidRes.result.mainVillageLost == false and raidRes.result.wallDamageApplied > 0 and p1.kingdom.workers[1].state == "Idle"
	)
	-- Duplicate raid resolve is idempotent (A35)
	local okResRaidDup, raidResDup = DefenseRaidService.ResolveRaid(dState, p1, raid.raidId, { defendersWon = true, rewardShards = 999 }, now + 465, eDeps)
	check("R13_A35_raid_outcome_deduped", okResRaidDup and raidResDup.idempotent == true)

	-- (D) R14 King Abilities, Aura, Death, Contribution XP & 3-Component GS (A36-A37)
	local kingState = KingServiceV05.CreateKingRuntimeState(p1, 1001, deps)
	local dummyMob = { unitId = "dm1", alive = true, hp = 100, defense = 5, x = 5, z = 0 }
	local okKHit = KingServiceV05.ExecuteKingAbility(kingState, "HeavyAttack", dummyMob, "WorldCombat", now + 500, { record = p1 }, deps)
	local okKCd, resKCd = KingServiceV05.ExecuteKingAbility(kingState, "HeavyAttack", dummyMob, "WorldCombat", now + 501, { record = p1 }, deps)
	check("R14_A36_king_ability_and_server_cooldown", okKHit and not okKCd and resKCd.code == "AbilityOnCooldown")

	local auraOwn = KingServiceV05.GetKingAuraInput(kingState, 1001, 15, KingConfigV05)
	local auraOther = KingServiceV05.GetKingAuraInput(kingState, 1002, 5, KingConfigV05)
	check("R14_A36_king_aura_own_nearby_only", auraOwn.kingDistanceStuds == 15 and auraOther.kingDistanceStuds == nil)

	local owDeath = KingServiceV05.HandleKingDeath(kingState, "WorldCombat", now + 510, KingConfigV05)
	check("R14_A36_open_world_king_death_lossless_army_continues", owDeath.losslessVillageRespawn == true and owDeath.armyContinues == true)
	check("R14_A36_king_respawns_after_timer", KingServiceV05.TryRespawnKing(kingState, now + 530) == true)
	local dngDeath = KingServiceV05.HandleKingDeath(kingState, "Dungeon", now + 535, KingConfigV05)
	check("R14_A36_dungeon_king_death_fails_run", dngDeath.dungeonFailed == true)

	-- Zero contribution yields no XP; valid contribution awards XP once
	local xpZero = KingServiceV05.AwardKingXP(adapter, {
		operationId = "xp_zero", userId = 1001, expectedSessionId = "sess_1001", expectedRevision = rev1,
		expectedGeneration = 1, now = now + 540, contributionDamage = 0, xpAmount = 200,
	}, deps)
	check("R14_A37_zero_contribution_no_xp", xpZero.status == "DefinitiveFailure")

	local xpOk = KingServiceV05.AwardKingXP(adapter, {
		operationId = "xp_valid_1", userId = 1001, expectedSessionId = "sess_1001", expectedRevision = rev1,
		expectedGeneration = 1, now = now + 540, contributionDamage = 50, xpAmount = 150,
	}, deps)
	check("R14_A37_contribution_xp_levels_king", xpOk.status == "Committed" and xpOk.kingLevel >= 2)
	rev1 = xpOk.newRevision
	p1 = xpOk.authoritativeRecord

	local gsBefore = KingServiceV05.ComputeGearScore(p1, deps)
	p1.kingdom.resources.Gold = 999999 -- Resources MUST NOT inflate GS!
	p1.profile.collection.Race_HighElf = { stage = 4 } -- Unused collection MUST NOT inflate GS!
	local gsAfter = KingServiceV05.ComputeGearScore(p1, deps)
	check("R14_A37_gs_3_components_not_inflated_by_resources_or_unused",
		gsBefore.totalGS == gsAfter.totalGS and gsBefore.totalGS == (gsBefore.armyPower + gsBefore.defensePower + gsBefore.kingPower)
		and gsBefore.dungeonRecommendedGS == (gsBefore.armyPower + gsBefore.kingPower)
	)
	p1.profile.collection.Race_HighElf = nil

	-- (E) R15 Ancient Citadel & World Boss (A38-A40)
	local citadel = WorldEventsService.CreateCitadelState(worldRunId, WorldEventsConfigV05)
	WorldEventsService.StartCitadelContest(citadel, now + 600)
	local p1Atk = { unitId = "c_u1", class = "Infantry", ownerUserId = 1001, faction = "P1001", alive = true, hp = 120, attack = 80, defense = 10, x = 0, z = 0, worldRunId = worldRunId }
	local p2Atk = { unitId = "c_u2", class = "Infantry", ownerUserId = 1002, faction = "P1002", alive = true, hp = 120, attack = 20, defense = 10, x = 0, z = 0, worldRunId = worldRunId }
	WorldEventsService.RecordCitadelAttack(citadel, cState, 1001, p1Atk, now + 605, { attackerRecord = p1, attackerRuntimeInputs = { verifiedGamePasses = { DamagePass = true } } }, deps)
	WorldEventsService.RecordCitadelAttack(citadel, cState, 1002, p2Atk, now + 606, nil, deps)
	local _, finCit = WorldEventsService.FinalizeCitadelContest(citadel, now + 900)
	local crownMods = WorldEventsService.GetCrownModifiers(citadel, 1001)
	check("R15_A38_citadel_highest_contribution_wins_economy_only_crown",
		finCit.winnerUserId == 1001 and crownMods.productionRate == 0.15 and crownMods.soldierDamage == nil
		and WorldEventsService.OnCitadelOwnerMergedSameWorld(citadel, 1001) == true
	)

	-- World Boss: 5 misses trigger guaranteed 6th spawn, chunk protected, scaling frozen, durable reward deduped!
	local wbState = WorldEventsService.CreateWorldBossState(worldRunId, WorldEventsConfigV05)
	for m = 1, 5 do
		local _, rMiss = WorldEventsService.RollWorldBossSpawn(wbState, world, "c_0_0", now + 1000 + m * 700, function() return 0.99 end, deps)
		check("R15_A39_miss_" .. tostring(m), rMiss.spawned == false)
	end
	local _, rGuar = WorldEventsService.RollWorldBossSpawn(wbState, world, "c_0_0", now + 1000 + 6 * 700, function() return 0.99 end, deps)
	check("R15_A39_pity_guaranteed_boss_spawn_protects_chunk",
		rGuar.spawned == true and rGuar.guaranteed == true and DynamicWorldService.IsChunkProtectedFromRefresh(world, world.chunks["c_0_0"], now + 6000) == true
	)
	wbState.activeBoss.hp = 10 -- low remaining HP to test overkill-excluded kill & reward distribution
	local wbAttacker = { unitId = "wb_u1", class = "Infantry", ownerUserId = 1001, faction = "P1001", alive = true, hp = 120, attack = 6000, defense = 10, x = 0, z = 0, worldRunId = worldRunId }
	local okWbHit, wbHit = WorldEventsService.RecordBossAttack(wbState, cState, 1001, wbAttacker, 3, now + 6100, nil, eDeps)
	wbState.activeBoss.hp = 10 -- finish boss cleanly after scaling locked at 3 participants
	local okWbKill, wbKill = WorldEventsService.RecordBossAttack(wbState, cState, 1001, wbAttacker, 8, now + 6105, nil, eDeps)
	check("R15_A39_boss_scaling_locked_and_overkill_excluded", okWbHit and okWbKill and wbHit.bossMaxHp == wbKill.bossMaxHp and wbKill.bossDefeated == true and wbKill.overkillExcluded > 0)

	local okDist, distRes = WorldEventsService.DistributeBossRewards(wbState, adapter, {
		[1001] = { expectedSessionId = "sess_1001", expectedRevision = rev1, expectedGeneration = 1 },
	}, now + 6110, deps)
	check("R15_A39_boss_durable_reward_committed", okDist and distRes.results[1001].grantResult.status == "Committed" and distRes.results[1001].isTopContributor == true)
	rev1 = distRes.results[1001].grantResult.newRevision
	-- Replay MUST be idempotent (zero double boss reward!)
	local _, distDup = WorldEventsService.DistributeBossRewards(wbState, adapter, {
		[1001] = { expectedSessionId = "sess_1001", expectedRevision = rev1, expectedGeneration = 1 },
	}, now + 6115, deps)
	check("R15_A39_boss_reward_replay_deduped", distDup.results[1001].grantResult.isDuplicate == true)

	-- (F) R16 Dungeon Isolated Run, Legacy Mapping, FirstClear & Sweep (A41-A43)
	p1 = adapter:GetAsync("player_1001")
	p1.profile.legacyEntitlements.battleTowerLegacyMapping = { v03HighestTowerFloor = 2, v03FirstClears = { ["1"] = true, ["2"] = true }, equivalenceVerifiedInR16 = false }
	local legRes = DungeonService.VerifyLegacyBattleTowerMapping(p1, DungeonConfigV05)
	check("R16_A41_legacy_battletower_verified_without_loss", legRes.highestFloor == 2 and legRes.equivalenceVerifiedInR16 == true)
	adapter:_seed("player_1001", p1)

	local dngState = DungeonService.CreateDungeonRuntimeState(DungeonConfigV05)
	local okSkipFloor = DungeonService.StartDungeonRun(dngState, p1, { userId = 1001, floor = 5, now = now + 7000 })
	check("R16_A41_sequential_floor_lock", not okSkipFloor)

	local okRun, run = DungeonService.StartDungeonRun(dngState, p1, { userId = 1001, floor = 3, now = now + 7000 }, deps)
	check("R16_A42_isolated_run_locks_real_soldiers_and_creates_copies",
		okRun and DungeonService.HasActiveDungeonRun(dngState, 1001) and DungeonService.IsSoldierLockedInDungeon(dngState, 1001, trainedSoldierId)
		and #run.temporaryArmy == 1 and run.temporaryArmy[1].isTemporaryCopy == true
	)
	-- B2: Forged early completion BEFORE defeating floor enemies MUST be rejected!
	local forgedComp = DungeonService.CompleteDungeonRun(adapter, dngState, {
		runId = run.runId, userId = 1001, expectedSessionId = "sess_1001", expectedRevision = rev1,
		expectedGeneration = 1, now = now + 7010,
	}, deps)
	check("R20A_B2_forged_dungeon_complete_rejected", forgedComp.status == "DefinitiveFailure" and forgedComp.reason == "DungeonEnemiesNotDefeated")

	-- Execute real authoritative combat inside the isolated dungeon combatState
	local simT = now + 7015
	while run.enemies[1].alive do
		ArmyCombatServiceV05.ExecuteAttack(run.combatState, run.temporaryArmy[1], run.enemies[1], "Encounter", simT, { battleId = run.battleId }, deps)
		simT += 2
	end
	local comp = DungeonService.CompleteDungeonRun(adapter, dngState, {
		runId = run.runId, userId = 1001, expectedSessionId = "sess_1001", expectedRevision = rev1,
		expectedGeneration = 1, weekId = "2026-W50", now = now + 7050,
	}, deps)
	check("R16_A43_first_clear_committed_atomically", comp.status == "Committed" and comp.wasFirstClear == true and comp.highestFloor == 3 and comp.serverDurationSeconds == 50)
	rev1 = comp.newRevision

	-- Sweep on completed floor 3 succeeds; Sweep on uncompleted floor 4 rejected!
	local swBad = DungeonService.SweepDungeonFloor(adapter, {
		operationId = "sw_bad", userId = 1001, floor = 4, dayKey = "2026-12-13",
		expectedSessionId = "sess_1001", expectedRevision = rev1, expectedGeneration = 1, now = now + 7060,
	}, deps)
	check("R16_A43_sweep_uncompleted_floor_rejected", swBad.status == "DefinitiveFailure")

	local swOk = DungeonService.SweepDungeonFloor(adapter, {
		operationId = "sw_ok_1", userId = 1001, floor = 3, dayKey = "2026-12-13",
		expectedSessionId = "sess_1001", expectedRevision = rev1, expectedGeneration = 1, now = now + 7065,
	}, deps)
	check("R16_A43_sweep_completed_floor_succeeds", swOk.status == "Committed" and swOk.sweepsUsedToday == 1)
	rev1 = swOk.newRevision

	-- (G) R17 Hourly Market, 5-Min RNG Shop, Special Building, Gold/Royal Wheels & Potions (A44-A48)
	local mPrices = MarketWheelBuffService.GetMarketPrices(10, MarketWheelConfigV05)
	check("R17_A44_arbitrage_limited_buy_gt_sell", mPrices.prices.Wood.buy > mPrices.prices.Wood.sell)
	local badEpoch = MarketWheelBuffService.ExecuteMarketTrade(adapter, {
		operationId = "mkt_bad", userId = 1001, expectedSessionId = "sess_1001", expectedRevision = rev1, expectedGeneration = 1,
		now = now + 8000, serverPriceEpoch = 10, quotedPriceEpoch = 9, side = "Buy", resource = "Wood", quantity = 5, quotedUnitPrice = mPrices.prices.Wood.buy,
	}, deps)
	check("R17_A44_stale_price_epoch_rejected", badEpoch.status == "DefinitiveFailure")

	local okTrade = MarketWheelBuffService.ExecuteMarketTrade(adapter, {
		operationId = "mkt_ok_1", userId = 1001, expectedSessionId = "sess_1001", expectedRevision = rev1, expectedGeneration = 1,
		now = now + 8005, serverPriceEpoch = 10, quotedPriceEpoch = 10, side = "Buy", resource = "Wood", quantity = 5, quotedUnitPrice = mPrices.prices.Wood.buy,
	}, deps)
	check("R17_A44_atomic_market_trade_committed", okTrade.status == "Committed")
	rev1 = okTrade.newRevision

	-- RNG shop: purchase Potion & Special Building blueprint (cross-server quota safe)
	local buyPot = MarketWheelBuffService.PurchaseRngShopItem(adapter, {
		operationId = "shop_pot_1", userId = 1001, expectedSessionId = "sess_1001", expectedRevision = rev1, expectedGeneration = 1,
		now = now + 8010, stockEpoch = 50, itemId = "Potion_Damage_T2",
	}, deps)
	rev1 = buyPot.newRevision
	local buySpec = MarketWheelBuffService.PurchaseRngShopItem(adapter, {
		operationId = "shop_spec_1", userId = 1001, expectedSessionId = "sess_1001", expectedRevision = rev1, expectedGeneration = 1,
		now = now + 8015, stockEpoch = 50, itemId = "Special_AutoSawmill",
	}, deps)
	check("R17_A45_A46_rng_shop_and_special_blueprint", buyPot.status == "Committed" and buySpec.status == "Committed" and buySpec.authoritativeRecord.profile.permanentUnlocks.Special_AutoSawmill == true)
	rev1 = buySpec.newRevision

	local placeSpec = MarketWheelBuffService.PlaceSpecialBuilding(adapter, {
		operationId = "place_spec_1", userId = 1001, expectedSessionId = "sess_1001", expectedRevision = rev1, expectedGeneration = 1,
		now = now + 8020, blueprintId = "Special_AutoSawmill", gx = 4, gz = 0,
	}, deps)
	check("R17_A46_B4_special_building_timed_job_started", placeSpec.status == "Committed" and placeSpec.job ~= nil)
	rev1 = placeSpec.newRevision
	local doneSpec = MarketWheelBuffService.CompleteSpecialBuildingConstruction(adapter, {
		operationId = "place_spec_done_1", jobId = placeSpec.job.jobId, userId = 1001, expectedSessionId = "sess_1001",
		expectedRevision = rev1, expectedGeneration = 1, now = now + 8060,
	}, deps)
	check("R17_A46_B4_special_building_completed_workerless", doneSpec.status == "Committed" and doneSpec.workerlessRatePerMin == 24)
	rev1 = doneSpec.newRevision

	-- Gold Wheel odds sum to 10000 bps, retry returns stored result (zero re-roll!)
	local gOdds = MarketWheelBuffService.GetEffectiveWheelOdds("GoldWheel", 0, MarketWheelConfigV05)
	local gOddsPity = MarketWheelBuffService.GetEffectiveWheelOdds("GoldWheel", 19, MarketWheelConfigV05)
	check("R17_A47_wheel_odds_sum_100pct_and_pity", gOdds.valid and gOdds.totalBps == 10000 and gOddsPity.valid and gOddsPity.pityTriggered == true)

	local spin1 = MarketWheelBuffService.SpinWheel(adapter, {
		operationId = "spin_g_1", userId = 1001, expectedSessionId = "sess_1001", expectedRevision = rev1, expectedGeneration = 1,
		now = now + 8030, wheelType = "GoldWheel", serverRollBps = 100,
	}, deps)
	check("R17_A47_gold_wheel_committed_updates_pity", spin1.status == "Committed" and spin1.outcome.pityAfter == 1)
	rev1 = spin1.newRevision
	local spin1Retry = MarketWheelBuffService.SpinWheel(adapter, {
		operationId = "spin_g_1", userId = 1001, expectedSessionId = "sess_1001", expectedRevision = rev1, expectedGeneration = 1,
		now = now + 8031, wheelType = "GoldWheel", serverRollBps = 100,
	}, deps)
	check("R17_A47_wheel_retry_idempotent_zero_reroll", spin1Retry.status == "Committed" and spin1Retry.isDuplicate == true and spin1Retry.outcome ~= nil)

	-- Use Potion -> 600s online timer, feeds R9, zero offline effect!
	local usePot = MarketWheelBuffService.UsePotion(adapter, {
		operationId = "use_pot_1", userId = 1001, expectedSessionId = "sess_1001", expectedRevision = rev1, expectedGeneration = 1,
		now = now + 8040, buffId = "Potion_Damage_T2",
	}, deps)
	check("R17_A48_potion_activated_600s_online", usePot.status == "Committed" and #usePot.authoritativeRecord.kingdom.activeBuffs == 1)
	rev1 = usePot.newRevision
	local modBuffs = MarketWheelBuffService.GetActiveTempBuffsForModifier(usePot.authoritativeRecord, MarketWheelConfigV05)
	local offCheck = ModifierServiceV05.EvaluateStat(100, "soldierDamage", usePot.authoritativeRecord, "OfflineEconomy", { activeTempBuffs = modBuffs }, deps)
	check("R17_A48_potion_zero_offline_effect", #modBuffs == 1 and offCheck.tempBonus == 0)

	-- (H) R18 Daily Rewards, Multi-Stage Monument, Event Achievement & Weekly Rankings (A49-A50)
	local daily1 = ProgressionMetaService.ClaimDailyReward(adapter, {
		operationId = "daily_1", userId = 1001, dayKey = "2026-12-13",
		expectedSessionId = "sess_1001", expectedRevision = rev1, expectedGeneration = 1, now = now + 9000,
	}, deps)
	check("R18_A49_daily_claimed_and_royal_spin_granted", daily1.status == "Committed" and daily1.claimedDay == 1 and daily1.authoritativeRecord.profile.royalSpinEntitlements.freeDaily >= 1)
	rev1 = daily1.newRevision
	local dailyDup = ProgressionMetaService.ClaimDailyReward(adapter, {
		operationId = "daily_1_second_try", userId = 1001, dayKey = "2026-12-13",
		expectedSessionId = "sess_1001", expectedRevision = rev1, expectedGeneration = 1, now = now + 9005,
	}, deps)
	check("R18_A49_same_day_second_claim_blocked", dailyDup.status == "DefinitiveFailure")

	-- Skip 5 days -> streak advances to Day 2 without resetting!
	local daily2 = ProgressionMetaService.ClaimDailyReward(adapter, {
		operationId = "daily_2", userId = 1001, dayKey = "2026-12-18",
		expectedSessionId = "sess_1001", expectedRevision = rev1, expectedGeneration = 1, now = now + 9100,
	}, deps)
	check("R18_A49_skipped_days_preserve_streak", daily2.status == "Committed" and daily2.claimedDay == 2)
	rev1 = daily2.newRevision

	-- Multi-stage Monument
	local monStart = ProgressionMetaService.StartMonumentStage(adapter, {
		operationId = "mon_s1", userId = 1001, monumentId = "Monument_GrandObelisk",
		expectedSessionId = "sess_1001", expectedRevision = rev1, expectedGeneration = 1, now = now + 9200,
	}, deps)
	rev1 = monStart.newRevision
	local monDone = ProgressionMetaService.CompleteMonumentStage(adapter, {
		operationId = "mon_c1", jobId = monStart.job.jobId, userId = 1001,
		expectedSessionId = "sess_1001", expectedRevision = rev1, expectedGeneration = 1, now = now + 9260,
	})
	check("R18_A49_monument_stage1_completed_grants_r9_bonus",
		monDone.status == "Committed" and ProgressionMetaService.GetMonumentBonuses(monDone.authoritativeRecord, ProgressionMetaConfigV05).productionRate == 0.05
	)
	rev1 = monDone.newRevision

	-- Achievement: forged proof rejected, verified proof succeeds once!
	local achForged = ProgressionMetaService.ClaimAchievement(adapter, {
		operationId = "ach_bad", userId = 1001, achievementId = "Ach_KeepLv3",
		verifiedEventProof = { serverVerified = false, eventKind = "KeepLevel", value = 5 },
		expectedSessionId = "sess_1001", expectedRevision = rev1, expectedGeneration = 1, now = now + 9300,
	}, deps)
	check("R18_A49_forged_achievement_rejected", achForged.status == "DefinitiveFailure")

	local achOk = ProgressionMetaService.ClaimAchievement(adapter, {
		operationId = "ach_ok_1", userId = 1001, achievementId = "Ach_KeepLv3",
		verifiedEventProof = { serverVerified = true, eventKind = "KeepLevel", value = 5 },
		expectedSessionId = "sess_1001", expectedRevision = rev1, expectedGeneration = 1, now = now + 9305,
	}, deps)
	check("R18_A49_verified_achievement_committed", achOk.status == "Committed")
	rev1 = achOk.newRevision

	-- Rankings + anti-duel-farm + one-time weekly reward
	local rBoard = ProgressionMetaService.CreateRankingAdapter(ProgressionMetaConfigV05)
	ProgressionMetaService.RecordRankingMetric(rBoard, { updateId = "u1", category = "GlobalWeekly", weekId = "2026-W50", userId = 1001, score = 500 })
	local okSelfFarm = ProgressionMetaService.RecordRankingMetric(rBoard, { updateId = "u_self", category = "GlobalWeekly", weekId = "2026-W50", userId = 1001, score = 600, opponentUserId = 1001 })
	check("R18_A50_self_duel_farm_blocked", not okSelfFarm)
	local snapBoard = ProgressionMetaService.GetLeaderboardSnapshot(rBoard, "GlobalWeekly", "2026-W50")
	check("R18_A50_leaderboard_ranked", #snapBoard == 1 and snapBoard[1].rank == 1)

	local wkRew = ProgressionMetaService.ClaimWeeklyRankingReward(adapter, {
		operationId = "wk_1", userId = 1001, weekId = "2026-W50", rank = 1,
		expectedSessionId = "sess_1001", expectedRevision = rev1, expectedGeneration = 1, now = now + 9400,
	}, deps)
	check("R18_A50_weekly_reward_committed", wkRew.status == "Committed" and wkRew.tier.title == "WeeklyChampion")
	rev1 = wkRew.newRevision
	local wkRewDup = ProgressionMetaService.ClaimWeeklyRankingReward(adapter, {
		operationId = "wk_1_dup", userId = 1001, weekId = "2026-W50", rank = 1,
		expectedSessionId = "sess_1001", expectedRevision = rev1, expectedGeneration = 1, now = now + 9405,
	}, deps)
	check("R18_A50_weekly_reward_replay_deduped", wkRewDup.status == "Committed" and wkRewDup.isDuplicate == true)

	-- (I) R19 CollectionArena (ZERO real army for Player 2!) + Hidden Loadouts + TechnicalCancel vs Committed Stats (A51-A53)
	local aState = ArenaDuelServiceV05.CreateArenaState(ArenaConfigV05)
	local okProdBlock = ArenaDuelServiceV05.CreateInvite(aState, { inviterUserId = 1001, inviteeUserId = 1002, mode = "CollectionArena", isProduction = true, now = now + 10000 })
	check("R19_A51_prod_flags_block_arena", not okProdBlock)

	local okInv, match = ArenaDuelServiceV05.CreateInvite(aState, { inviterUserId = 1001, inviteeUserId = 1002, mode = "CollectionArena", isProduction = false, now = now + 10000 })
	ArenaDuelServiceV05.AcceptInvite(aState, match.matchId, 1002, now + 10005)
	p1 = adapter:GetAsync("player_1001")
	p2 = adapter:GetAsync("player_1002")
	local okSub1 = ArenaDuelServiceV05.SubmitLoadout(aState, match.matchId, 1001, p1, { variantIds = { "StandardInfantry", "StandardInfantry" }, formation = "Balanced" }, deps)
	local okSub2 = ArenaDuelServiceV05.SubmitLoadout(aState, match.matchId, 1002, p2, { variantIds = { "StandardInfantry" }, formation = "Defensive" }, deps)
	local _, prepView = ArenaDuelServiceV05.GetPreparingViewForPlayer(aState, match.matchId, 1002)
	check("R19_A51_A52_zero_real_army_and_hidden_opponent_loadout", okInv and okSub1 and okSub2 and prepView.opponentSubmitted == true and prepView.opponentLoadout == nil)

	ArenaDuelServiceV05.SetReady(aState, match.matchId, 1001, now + 10010)
	local _, rdy2 = ArenaDuelServiceV05.SetReady(aState, match.matchId, 1002, now + 10011)
	check("R19_A51_dual_ready_starts_match", rdy2.state == "Active")

	local okResM, mRes = ArenaDuelServiceV05.ResolveArenaMatch(aState, match.matchId, now + 10020, nil, deps)
	check("R19_A52_arena_resolved_zero_real_loss_zero_economy", okResM and mRes.writesStats == true and mRes.realNpcLoss == 0 and mRes.economyGranted == 0 and match.winnerUserId == 1001)

	local stat1 = ArenaDuelServiceV05.CommitArenaMatchStats(adapter, match, {
		userId = 1001, expectedSessionId = "sess_1001", expectedRevision = rev1, expectedGeneration = 1, now = now + 10025,
	})
	check("R19_A53_arena_stats_committed_once", stat1.status == "Committed" and stat1.authoritativeRecord.profile.arenaStats.arenaWins == 1)
	rev1 = stat1.newRevision
	local stat1Replay = ArenaDuelServiceV05.CommitArenaMatchStats(adapter, match, {
		userId = 1001, expectedSessionId = "sess_1001", expectedRevision = rev1, expectedGeneration = 1, now = now + 10026,
	})
	check("R19_A53_arena_stats_replay_deduped", stat1Replay.status == "Committed" and stat1Replay.isDuplicate == true)

	-- TechnicalCancel writes ZERO stats (A52)
	local _, matchCancel = ArenaDuelServiceV05.CreateInvite(aState, { inviterUserId = 1001, inviteeUserId = 1002, mode = "CollectionArena", isProduction = false, now = now + 10050 })
	ArenaDuelServiceV05.AcceptInvite(aState, matchCancel.matchId, 1002, now + 10051)
	ArenaDuelServiceV05.ResolveArenaMatch(aState, matchCancel.matchId, now + 10055, { technicalCancelReason = "ServerDisconnect" }, deps)
	local cancelCommit = ArenaDuelServiceV05.CommitArenaMatchStats(adapter, matchCancel, {
		userId = 1001, expectedSessionId = "sess_1001", expectedRevision = rev1, expectedGeneration = 1, now = now + 10056,
	})
	check("R19_A52_technical_cancel_writes_zero_stats", cancelCommit.status == "Skipped")

	-- (J) REAL R4 CommitPersistentMerge + Reload from Mock Adapter + SchemaV8 ValidateRecord & NormalizeRecord!
	local mergeRes = KingdomMergeService.CommitPersistentMerge(adapter, {
		operationId = "e2e_real_merge_1",
		userId = 1001,
		expectedSessionId = "sess_1001",
		expectedRevision = rev1,
		expectedGeneration = 1,
		confirmed = true,
		now = now + 11000,
	}, deps)
	check("E2E_R4_real_execute_merge_committed", mergeRes.status == "Committed" and mergeRes.authoritativeRecord.profile.mergeCount == 1)

	local reloaded = adapter:GetAsync("player_1001")
	check("E2E_Merge_preserves_keep_monuments_pity_potions_arena_specials",
		reloaded.kingdom.keepLevel == 5
		and #reloaded.kingdom.monuments == 1
		and reloaded.profile.pity.goldWheel == 1
		and #reloaded.kingdom.activeBuffs == 1
		and reloaded.profile.arenaStats.arenaWins == 1
		and reloaded.profile.permanentUnlocks.Special_AutoSawmill == true
		and reloaded.profile.dungeon.highestFloor == 3
	)

	-- CRITICAL: Final reloaded record MUST pass SchemaV8.ValidateRecord & SchemaV8.NormalizeRecord!
	local valOk, valErrors = SchemaV8.ValidateRecord(reloaded)
	check("E2E_SchemaV8_ValidateRecord_PASS_after_R4_R19", valOk == true, valErrors and valErrors[1] and (valErrors[1].path .. ": " .. valErrors[1].detail) or nil)
	local normRec, normReport = SchemaV8.NormalizeRecord(reloaded)
	check("E2E_SchemaV8_NormalizeRecord_PASS_after_R4_R19", normRec ~= nil and (normReport == nil or normReport.failed ~= true))

	-- PART 3 HUD Panel Helper formatting
	local hudStr = Part3V05PanelHelper.FormatDefenseRaid(DefenseRaidService.BuildDefenseHudSnapshot(dState, reloaded, 1001, now + 11005))
		.. " | " .. Part3V05PanelHelper.FormatKingGS(KingServiceV05.BuildKingHudSnapshot(kingState, reloaded, deps))
		.. " | " .. Part3V05PanelHelper.FormatWorldEvents(WorldEventsService.BuildWorldEventsHudSnapshot(citadel, wbState))
		.. " | " .. Part3V05PanelHelper.FormatDungeon(DungeonService.BuildDungeonHudSnapshot(dngState, reloaded, 1001, "2026-12-13"))
		.. " | " .. Part3V05PanelHelper.FormatMarketWheel(MarketWheelBuffService.BuildMarketWheelHudSnapshot(reloaded, 10, 50, MarketWheelConfigV05))
		.. " | " .. Part3V05PanelHelper.FormatProgressionMeta(ProgressionMetaService.BuildProgressionMetaHudSnapshot(reloaded))
		.. " | " .. Part3V05PanelHelper.FormatArena(ArenaDuelServiceV05.BuildArenaHudSnapshot(aState, reloaded, 1001))
	check("P3_hud_helper_formats_all_7_panels", type(hudStr) == "string" and #hudStr > 80)
end

-- ============================================================================
-- 3. OFFLINE LUA VM MICRO-BENCHMARKS (NOT Live Roblox FPS / DataStore)
-- ============================================================================
do
	local t0 = os.clock()
	for i = 1, 200 do
		MarketWheelBuffService.GetMarketPrices(i, MarketWheelConfigV05)
	end
	local tMktMs = (os.clock() - t0) * 1000

	local recB = makeV8Player(9999, "sess_b", "wr_b", 1000)
	local t1 = os.clock()
	for _ = 1, 500 do
		KingServiceV05.ComputeGearScore(recB, deps)
	end
	local tGsMs = (os.clock() - t1) * 1000

	print(string.format("OFFLINE_LUA_VM_BENCH_P3 (NOT live Roblox FPS): market200=%.2fms | gs500=%.2fms", tMktMs, tGsMs))
	check("P3_bench_finite", tMktMs >= 0 and tGsMs >= 0)
end

print(string.format("R13_R19_PART3_TESTS: passed=%d failed=%d total=%d", passed, failed, passed + failed))
if failed > 0 then
	process.exit(1)
end
