--!strict
-- tools/r20c_balance_and_perf_sim.luau
-- R20-C: Offline analytical balance & performance simulator running on REAL V0.5 modules.
-- IMPORTANT: Measures deterministic Lune/Luau execution time, RNG Monte Carlo, economy pacing,
-- snapshot throttling ratio, and SchemaV8 payload size — NOT live Roblox Studio client FPS!

local serde = require("@lune/serde")

-- Load real V0.5 modules
local Persistence = "../src/ServerScriptService/Services/Persistence/"
local Shared = "../src/ReplicatedStorage/Shared/"
local Services = "../src/ServerScriptService/Services/"

local SchemaV8 = require(Persistence .. "SchemaV8")
local SchemaV8Migration = require(Persistence .. "SchemaV8Migration")
local DurableSettlement = require(Persistence .. "DurableSettlement")
local SessionFenceRejoin = require(Persistence .. "SessionFenceRejoin")
local MutationGuardV05 = require(Persistence .. "MutationGuardV05")

local ProgressionConfigV05 = require(Shared .. "ProgressionConfigV05")
local EconomyConfigV05 = require(Shared .. "EconomyConfigV05")
local ConstructionConfigV05 = require(Shared .. "ConstructionConfigV05")
local VillageConfigV05 = require(Shared .. "VillageConfigV05")
local CollectionCatalogV05 = require(Shared .. "CollectionCatalogV05")
local ModifierConfigV05 = require(Shared .. "ModifierConfigV05")
local WorldConfigV05 = require(Shared .. "WorldConfigV05")
local TerritoryConfigV05 = require(Shared .. "TerritoryConfigV05")
local CombatConfigV05 = require(Shared .. "CombatConfigV05")
local DefenseConfigV05 = require(Shared .. "DefenseConfigV05")
local KingConfigV05 = require(Shared .. "KingConfigV05")
local WorldEventsConfigV05 = require(Shared .. "WorldEventsConfigV05")
local DungeonConfigV05 = require(Shared .. "DungeonConfigV05")
local MarketWheelConfigV05 = require(Shared .. "MarketWheelConfigV05")
local ProgressionMetaConfigV05 = require(Shared .. "ProgressionMetaConfigV05")
local ArenaConfigV05 = require(Shared .. "ArenaConfigV05")

local ProgressionResolver = require(Services .. "Progression/ProgressionResolver")
local KingdomMergeService = require(Services .. "Progression/KingdomMergeService")
local EconomyLedgerService = require(Services .. "Economy/EconomyLedgerService")
local ConstructionService = require(Services .. "Construction/ConstructionService")
local VillageNpcService = require(Services .. "Village/VillageNpcService")
local CollectionService = require(Services .. "Collection/CollectionService")
local ModifierServiceV05 = require(Services .. "Modifiers/ModifierServiceV05")
local DynamicWorldService = require(Services .. "World/DynamicWorldService")
local TerritoryConquestService = require(Services .. "Territory/TerritoryConquestService")
local ArmyCombatServiceV05 = require(Services .. "Combat/ArmyCombatServiceV05")
local DefenseRaidService = require(Services .. "Defense/DefenseRaidService")
local KingServiceV05 = require(Services .. "King/KingServiceV05")
local WorldEventsService = require(Services .. "World/WorldEventsService")
local DungeonService = require(Services .. "Dungeon/DungeonService")
local MarketWheelBuffService = require(Services .. "Economy/MarketWheelBuffService")
local ProgressionMetaService = require(Services .. "Progression/ProgressionMetaService")
local ArenaDuelServiceV05 = require(Services .. "Arena/ArenaDuelServiceV05")
local V05GameRuntime = require("../src/ServerScriptService/V05Runtime/V05GameRuntime")

local deps = {
	SchemaV8 = SchemaV8,
	SchemaV8Migration = SchemaV8Migration,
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

local function makeMemAdapter()
	local store: { [string]: any } = {}
	local adapter: any = {}
	function adapter:GetAsync(key: string)
		return store[key]
	end
	function adapter:UpdateAsync(key: string, fn: (any) -> any?)
		local nextVal = fn(store[key])
		if nextVal ~= nil then
			store[key] = nextVal
		end
		return store[key]
	end
	return adapter, store
end

print("=== R20-C OFFLINE ANALYTICAL BALANCE & PERFORMANCE REPORT ===")
print("NOTE: Deterministic offline Lune simulation on real V0.5 modules (NOT live Roblox Studio FPS).")

-- 1. TYCOON & MERGE PACING CHECK
print("\n[1] TYCOON & MERGE PACING (U01/U04/U06/U07/U08)")
local rec0 = SchemaV8.CreateDefaultRecord({ kingdomId = "K_SIM", serverWorldRunId = "SIM_W1" })
local capsM0 = {
	Wood = EconomyLedgerService.GetCapacity(rec0, "Wood", deps),
	Stone = EconomyLedgerService.GetCapacity(rec0, "Stone", deps),
	Food = EconomyLedgerService.GetCapacity(rec0, "Food", deps),
	Gold = EconomyLedgerService.GetCapacity(rec0, "Gold", deps),
	Iron = EconomyLedgerService.GetCapacity(rec0, "Iron", deps),
}
for _, lv in ipairs({ 2, 5, 10, 15, 20 }) do
	local kl = ProgressionConfigV05.KEEP_LEVELS[lv]
	local c = kl and kl.cost or {}
	print(string.format("  Keep Lv.%d cost: Wood=%d Stone=%d Food=%d Gold=%d Iron=%d | Work=%ds | MaxPlot=%dx%d",
		lv, c.Wood or 0, c.Stone or 0, c.Food or 0, c.Gold or 0, c.Iron or 0,
		kl.baseWorkSeconds or 0, kl.plotMaxSize or 12, kl.plotMaxSize or 12))
end
print(string.format("  Base M0 Storage Caps: Wood=%d Stone=%d Food=%d Gold=%d Iron=%d",
	capsM0.Wood or 0, capsM0.Stone or 0, capsM0.Food or 0, capsM0.Gold or 0, capsM0.Iron or 0))
for m = 1, 3 do
	local tier = ProgressionConfigV05.MERGE_TIERS[m]
	print(string.format("  Merge %d->%d: ReqKeep=Lv.%d | KeepCap=Lv.%d | FeeGold=%d | Slots=%d | MaxPlot=%dx%d",
		m - 1, m, tier.requiredKeepLevel or 1, tier.keepLevelCap or 5, tier.mergeCostGold or 0, tier.constructionSlots or 1, tier.plotMaxSize or 12, tier.plotMaxSize or 12))
end

-- 2. 10,000-SPIN RNG MONTE CARLO (5,000 GoldWheel + 5,000 RoyalWheel on REAL pools!)
print("\n[2] RNG MONTE CARLO (10,000 spins on REAL MarketWheelConfigV05 pools & pity)")
local seed = 20261214
local function nextBps(): number
	seed = (seed * 1103515245 + 12345) % 2147483648
	return math.floor((seed / 2147483648) * 10000)
end

local function simulateWheel(wheelType: string, pool: { any }, spins: number, pityThreshold: number)
	local pity = 0
	local pityTriggers = 0
	local totalShards = 0
	local rarities: { [string]: number } = { Common = 0, Uncommon = 0, Rare = 0, Epic = 0, Legendary = 0, Mythic = 0 }
	local pityTargets = {}
	for _, entry in ipairs(pool) do
		if entry.isPityTarget then table.insert(pityTargets, entry) end
	end
	for _ = 1, spins do
		pity += 1
		local chosen = pool[1]
		if pity >= pityThreshold and #pityTargets > 0 then
			pityTriggers += 1
			chosen = pityTargets[((pityTriggers - 1) % #pityTargets) + 1]
			pity = 0
		else
			local roll = nextBps()
			local acc = 0
			for _, entry in ipairs(pool) do
				acc += (entry.weightBps or 0)
				if roll < acc then
					chosen = entry
					break
				end
			end
			if chosen.isPityTarget then
				pity = 0
			end
		end
		rarities[chosen.rarity] = (rarities[chosen.rarity] or 0) + 1
		if chosen.kind == "Shards" then
			totalShards += (chosen.amount or 0)
		end
	end
	print(string.format("  %s (%d spins, pity=%d): PityTriggers=%d | DirectShards=%d | C=%d U=%d R=%d E=%d L=%d M=%d",
		wheelType, spins, pityThreshold, pityTriggers, totalShards,
		rarities.Common, rarities.Uncommon, rarities.Rare, rarities.Epic, rarities.Legendary, rarities.Mythic))
end

simulateWheel("GoldWheel", MarketWheelConfigV05.GOLD_WHEEL_POOL, 5000, MarketWheelConfigV05.GOLD_WHEEL_PITY_THRESHOLD)
simulateWheel("RoyalWheel", MarketWheelConfigV05.ROYAL_WHEEL_POOL, 5000, MarketWheelConfigV05.ROYAL_WHEEL_PITY_THRESHOLD)

-- 3. COMBAT, DUNGEON & ARENA BALANCE SANITY
print("\n[3] COMBAT, DUNGEON & ARENA BALANCE CHECKS")
local triMult = CombatConfigV05.COUNTER_BONUS_MULTIPLIER or 1.25
local arenaBudget = ArenaConfigV05.COLLECTION_ARENA_BUDGET or 100
print(string.format("  Counter triangle multiplier=%.2fx | CollectionArena budget=%d pts | Dungeon floors=%d (DailySweep=%d)",
	triMult, arenaBudget, DungeonConfigV05.TOTAL_FLOORS, DungeonConfigV05.DAILY_SWEEP_LIMIT))
for _, floor in ipairs({ 1, 5, 10 }) do
	local f = DungeonConfigV05.FLOORS[floor]
	print(string.format("  Dungeon Floor %d (%s): DiffPower=%d | FirstClear Gold=%d Shards=%d | Repeat Gold=%d Shards=%d",
		floor, tostring(f.encounterType), f.difficultyPower or 0,
		f.firstClear.Gold or 0, f.firstClear.Shards or 0,
		f.repeatReward.Gold or 0, f.repeatReward.Shards or 0))
end

-- 4. MULTIPLAYER PERFORMANCE & SNAPSHOT THROTTLING (1 / 2 / 4 / 8 PLAYERS)
print("\n[4] MULTIPLAYER RUNTIME TICK & DIRTY-SNAPSHOT BENCHMARK (Offline Lune CPU)")
for _, playerCount in ipairs({ 1, 2, 4, 8 }) do
	local adapter = makeMemAdapter()
	local okRt, rt = V05GameRuntime.CreateRuntime({
		worldRunId = "PERF_W_" .. tostring(playerCount),
		worldSeed = 9991 + playerCount,
		adapter = adapter,
		deps = deps,
		now = 10000,
	})
	assert(okRt, "CreateRuntime failed for " .. tostring(playerCount))
	for i = 1, playerCount do
		local okJ = rt:JoinOrRejoinPlayer(5000 + i, 10000)
		assert(okJ, "Join failed for player " .. tostring(i))
		rt:BuildClientSnapshot(5000 + i, 10000, true)
	end

	-- Measure 60 ticks (1 simulated minute) with dirty-flag throttling
	local t0 = os.clock()
	for tickIdx = 1, 60 do
		local now = 10000 + tickIdx
		rt:Tick(1, now)
		for i = 1, playerCount do
			rt:BuildClientSnapshot(5000 + i, now, false)
		end
	end
	local elapsedMs = (os.clock() - t0) * 1000
	local totalChecks = 60 * playerCount
	local skipped = rt.telemetry.snapshotsSkippedClean
	local built = rt.telemetry.snapshotsBuilt - playerCount -- exclude initial forced builds
	local skipPct = if totalChecks > 0 then (skipped / totalChecks) * 100 else 0
	print(string.format("  %dP (60 ticks): total=%.2fms | avg/tick=%.3fms | snapshotsBuilt=%d | snapshotsSkippedClean=%d (%.1f%% saved)",
		playerCount, elapsedMs, elapsedMs / 60, built, skipped, skipPct))
end

-- 5. A* PATHFINDING & SCHEMAV8 PAYLOAD SIZE (BEFORE VS AFTER TD01 ROLLOVER)
print("\n[5] A* PATHFINDING & SCHEMAV8 PAYLOAD / TD01 RETENTION CHECK")
local adapterS = makeMemAdapter()
local _, rtS = V05GameRuntime.CreateRuntime({
	worldRunId = "PERF_ASTAR",
	worldSeed = 7777,
	adapter = adapterS,
	deps = deps,
	now = 20000,
})
local tA0 = os.clock()
local astarOk = 0
for _ = 1, 100 do
	local okP = DynamicWorldService.FindPathAStar(rtS.world, "c_-4_-4", "c_4_4")
	if okP then astarOk += 1 end
end
local astarMs = (os.clock() - tA0) * 1000
print(string.format("  100x A* (c_-4_-4 -> c_4_4): ok=%d/100 | total=%.2fms | avg=%.3fms", astarOk, astarMs, astarMs / 100))

-- Measure SchemaV8 record size with 180 reward receipts before vs after TD01 RolloverArchivedEpoch
local adapterR, storeR = makeMemAdapter()
local coordR = DurableSettlement.CreateCoordinator()
local acqR = SessionFenceRejoin.AcquireSession(adapterR, {
	userId = 8801,
	sessionId = "sess_rollover_sim",
	serverWorldRunId = "PERF_W",
	now = 50000,
	createDefaultRecord = function(uid: number)
		return SchemaV8.CreateDefaultRecord({ kingdomId = "K_" .. tostring(uid), serverWorldRunId = "PERF_W" })
	end,
}, coordR)
assert(acqR.status == "Committed", "AcquireSession for TD01 sim failed")
adapterR:UpdateAsync("player_8801", function(rec: any)
	for i = 1, 180 do
		rec.operations.rewardReceipts["op_reward_" .. tostring(i)] = {
			committedAt = 10000 + i,
			epoch = 1,
			fingerprint = "fp_" .. tostring(i),
		}
	end
	return rec
end)
local beforeRec = storeR["player_8801"]
local beforeJson = serde.encode("json", beforeRec)
local statusBefore = DurableSettlement.EvaluateReceiptRetentionStatus(beforeRec)
local rollRes = DurableSettlement.RolloverArchivedEpoch(adapterR, {
	userId = 8801,
	ledger = "rewardReceipts",
	targetArchiveEpoch = 2,
	expectedSessionId = acqR.session.sessionId,
	expectedRevision = acqR.session.saveRevision,
	expectedGeneration = acqR.session.generation,
	now = 50001,
}, coordR)
local afterRec = storeR["player_8801"]
local afterJson = serde.encode("json", afterRec)
local statusAfter = DurableSettlement.EvaluateReceiptRetentionStatus(afterRec)
print(string.format("  SchemaV8 180-receipt payload: before=%d bytes (count=%d, nearCap=%s) -> after TD01 Rollover=%d bytes (count=%d, archivedEpoch=%d, status=%s)",
	#beforeJson, statusBefore.rewardCount, tostring(statusBefore.rewardNearCap),
	#afterJson, statusAfter.rewardCount, statusAfter.archivedRewardEpoch, tostring(rollRes.status)))
print("=== R20-C SIMULATION COMPLETE ===")
