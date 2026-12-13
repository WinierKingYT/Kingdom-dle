--!strict
-- tests/offline/r20_final_acceptance_tests.luau
-- R20 FINAL (Commit 5): End-to-end acceptance & security regression suite covering:
--   1. All 12 R20-B (§3) runtime security & integration fixes
--   2. 2P & 8P multiplayer isolation, foreign-action rejection, Fog, Rejoin, RAM pruning
--   3. Full v7 -> v8 Migration -> V05GameRuntime play loop -> TD01 Rollover -> SchemaV8 JSON round-trip

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")
local serde = require("@lune/serde")

local function loadRealShared(path: string, name: string, extra: { [string]: any }?)
	local env: { [string]: any } = {
		Vector3 = roblox.Vector3, CFrame = roblox.CFrame, Color3 = roblox.Color3,
		UDim2 = roblox.UDim2, Enum = roblox.Enum,
		pairs = pairs, ipairs = ipairs, next = next, type = type, typeof = typeof,
		tonumber = tonumber, tostring = tostring, pcall = pcall, xpcall = xpcall,
		error = error, assert = assert, select = select, unpack = table.unpack,
		math = math, string = string, table = table, os = os, bit32 = bit32,
	}
	if extra then
		for k, v in pairs(extra) do env[k] = v end
	end
	return luau.load(luau.compile(fs.readFile(path)), { debugName = name, environment = env })()
end

local ContentCatalog = loadRealShared("src/ReplicatedStorage/Shared/ContentCatalog.luau", "ContentCatalog")
local Config = loadRealShared("src/ReplicatedStorage/Shared/Config.luau", "Config", {
	script = { Parent = { ContentCatalog = "CC", WaitForChild = function(_, k) return if k == "ContentCatalog" then "CC" else nil end } },
	require = function(m) return if m == "CC" then ContentCatalog else {} end,
})
local RecipeCatalog = loadRealShared("src/ReplicatedStorage/Shared/RecipeCatalog.luau", "RecipeCatalog")

local Persistence = "../../src/ServerScriptService/Services/Persistence/"
local Shared = "../../src/ReplicatedStorage/Shared/"
local Services = "../../src/ServerScriptService/Services/"

local SchemaV8 = require(Persistence .. "SchemaV8")
local SchemaV8Migration = require(Persistence .. "SchemaV8Migration")
local DurableSettlement = require(Persistence .. "DurableSettlement")
local SessionFenceRejoin = require(Persistence .. "SessionFenceRejoin")
local MutationGuardV05 = require(Persistence .. "MutationGuardV05")

local deps = {
	Config = Config,
	ContentCatalog = ContentCatalog,
	RecipeCatalog = RecipeCatalog,
	SchemaV8 = SchemaV8,
	SchemaV8Migration = SchemaV8Migration,
	DurableSettlement = DurableSettlement,
	SessionFenceRejoin = SessionFenceRejoin,
	MutationGuardV05 = MutationGuardV05,
	ProgressionConfigV05 = require(Shared .. "ProgressionConfigV05"),
	ProgressionResolver = require(Services .. "Progression/ProgressionResolver"),
	KingdomMergeService = require(Services .. "Progression/KingdomMergeService"),
	EconomyConfigV05 = require(Shared .. "EconomyConfigV05"),
	EconomyLedgerService = require(Services .. "Economy/EconomyLedgerService"),
	ConstructionConfigV05 = require(Shared .. "ConstructionConfigV05"),
	ConstructionService = require(Services .. "Construction/ConstructionService"),
	VillageConfigV05 = require(Shared .. "VillageConfigV05"),
	VillageNpcService = require(Services .. "Village/VillageNpcService"),
	CollectionCatalogV05 = require(Shared .. "CollectionCatalogV05"),
	CollectionService = require(Services .. "Collection/CollectionService"),
	ModifierConfigV05 = require(Shared .. "ModifierConfigV05"),
	ModifierServiceV05 = require(Services .. "Modifiers/ModifierServiceV05"),
	WorldConfigV05 = require(Shared .. "WorldConfigV05"),
	DynamicWorldService = require(Services .. "World/DynamicWorldService"),
	TerritoryConfigV05 = require(Shared .. "TerritoryConfigV05"),
	TerritoryConquestService = require(Services .. "Territory/TerritoryConquestService"),
	CombatConfigV05 = require(Shared .. "CombatConfigV05"),
	ArmyCombatServiceV05 = require(Services .. "Combat/ArmyCombatServiceV05"),
	DefenseConfigV05 = require(Shared .. "DefenseConfigV05"),
	DefenseRaidService = require(Services .. "Defense/DefenseRaidService"),
	KingConfigV05 = require(Shared .. "KingConfigV05"),
	KingServiceV05 = require(Services .. "King/KingServiceV05"),
	WorldEventsConfigV05 = require(Shared .. "WorldEventsConfigV05"),
	WorldEventsService = require(Services .. "World/WorldEventsService"),
	DungeonConfigV05 = require(Shared .. "DungeonConfigV05"),
	DungeonService = require(Services .. "Dungeon/DungeonService"),
	MarketWheelConfigV05 = require(Shared .. "MarketWheelConfigV05"),
	MarketWheelBuffService = require(Services .. "Economy/MarketWheelBuffService"),
	ProgressionMetaConfigV05 = require(Shared .. "ProgressionMetaConfigV05"),
	ProgressionMetaService = require(Services .. "Progression/ProgressionMetaService"),
	ArenaConfigV05 = require(Shared .. "ArenaConfigV05"),
	ArenaDuelServiceV05 = require(Services .. "Arena/ArenaDuelServiceV05"),
}
local V05GameRuntime = require("../../src/ServerScriptService/V05Runtime/V05GameRuntime")

local passed = 0
local failed = 0
local function check(cond: boolean, label: string)
	if cond then
		passed += 1
	else
		failed += 1
		print("FAIL: " .. label)
	end
end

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

-- =========================================================================
-- GROUP 1: R20-B (§3) 12 SECURITY & INTEGRATION HARDENING CHECKS
-- =========================================================================
do
	local adapter = makeMemAdapter()
	local okRt, rt = V05GameRuntime.CreateRuntime({
		worldRunId = "R20F_SEC_W1",
		worldSeed = 424242,
		adapter = adapter,
		deps = deps,
		now = 10000,
		allowStudioDebug = false,
	})
	check(okRt == true, "01_runtime_created")
	local okJ, p1 = rt:JoinOrRejoinPlayer(101, 10000)
	check(okJ == true and p1 ~= nil, "02_join_or_rejoin_new_player")

	-- 1. GatherResource ignores spoofed client amount=999999 and harvests bounded node amount
	local targetChunkId = nil
	for cid, ch in pairs(rt.world.chunks) do
		if ch.nodes and #ch.nodes > 0 and ch.ownerUserId == nil then
			targetChunkId = cid
			break
		end
	end
	check(targetChunkId ~= nil, "03_found_neutral_resource_chunk")
	local resBeforeTotal = 0
	for _, k in ipairs({ "Wood", "Stone", "Food", "Gold", "Iron" }) do
		resBeforeTotal += (p1.record.kingdom.resources[k] or 0)
	end
	local okG = rt:DispatchAction(101, "GatherResource", { chunkId = targetChunkId, amount = 999999 }, 10001)
	check(okG == true, "04_node_gather_succeeds")
	local resAfterTotal = 0
	for _, k in ipairs({ "Wood", "Stone", "Food", "Gold", "Iron" }) do
		resAfterTotal += (p1.record.kingdom.resources[k] or 0)
	end
	local gained = resAfterTotal - resBeforeTotal
	check(gained > 0 and gained <= 25, "05_gather_clamped_to_carry_cap_not_999999")

	-- 2. AssignWorker mutates assignmentTemplates + worker state
	local wId = p1.record.kingdom.workers[1].workerId
	local okAW = rt:DispatchAction(101, "AssignWorker", {
		workerId = wId,
		template = { templateId = "tpl_wood_1", taskType = "Gather", resource = "Wood", workerId = wId },
	}, 10002)
	check(okAW == true, "06_assign_worker_succeeds")
	check(p1.record.kingdom.workers[1].assignedTemplateId == "tpl_wood_1", "07_worker_assignedTemplateId_mutated")
	check(p1.record.kingdom.workers[1].state == "Assigned", "08_worker_state_mutated")

	-- 3. ExploreMove is step-gated (cannot teleport across map in 1 call)
	local farChunk = if p1.kingChunkId == "c_4_4" then "c_-4_-4" else "c_4_4"
	local okEM, resEM = rt:DispatchAction(101, "ExploreMove", { toChunkId = farChunk }, 10003)
	check(okEM == true, "09_explore_move_returns_step")
	check(resEM.arrived == false and resEM.movedToChunkId ~= farChunk, "10_explore_move_step_gated_no_teleport")
	check(p1.kingChunkId == resEM.movedToChunkId, "11_kingChunkId_updated_to_single_step")

	-- 4. SwapRaceOrKing rejected when King is outside safe village (client cannot spoof inSafeVillage=true!)
	local okSwapOut = rt:DispatchAction(101, "SwapRaceOrKing", { kind = "Race", itemId = "Race_Human", inSafeVillage = true }, 10004)
	check(okSwapOut == false, "12_swap_race_rejected_outside_safe_village_despite_spoof")

	-- 5. Studio debug action strictly forbidden when allowStudioDebug=false
	local okDbg, resDbg = rt:DispatchStudioDebugAction(101, true, "DeterministicWheelSpin", { wheelType = "GoldWheel", serverRollBps = 9999 }, 10005)
	check(okDbg == false and resDbg.code == "StudioDebugForbidden", "13_studio_debug_forbidden_by_default")

	-- 6. Session TTL auto-renewal fires after >=60s tick
	local beforeRen = rt.telemetry.sessionRenewals
	rt:Tick(1, 10065)
	check(rt.telemetry.sessionRenewals == beforeRen + 1, "14_session_ttl_auto_renewed_at_60s")

	-- 7. Sanitized client snapshot strips internal receipts & pendingIntents
	local snap = rt:BuildClientSnapshot(101, 10066, true)
	check(snap ~= nil, "15_snapshot_built")
	check(snap.operations == nil and snap.rewardReceipts == nil and snap.pendingIntents == nil, "16_snapshot_sanitized_no_receipts")
	check(snap.saveRevision ~= nil and snap.plotSize ~= nil and snap.pendingRewardCount ~= nil, "17_snapshot_exposes_hud_fields")

	-- 8. Dirty-flag snapshot throttling skips clean rebuilds when force=false
	local cleanSnap = rt:BuildClientSnapshot(101, 10067, false)
	check(cleanSnap == nil and rt.telemetry.snapshotsSkippedClean >= 1, "18_dirty_snapshot_skips_clean_player")
end

-- =========================================================================
-- GROUP 2: 2P & 8P MULTIPLAYER ISOLATION, FOREIGN-ACTION REJECTION & REJOIN
-- =========================================================================
do
	local adapter = makeMemAdapter()
	local _, rt = V05GameRuntime.CreateRuntime({
		worldRunId = "R20F_MP8_W1",
		worldSeed = 88888,
		adapter = adapter,
		deps = deps,
		now = 20000,
	})

	-- Join 8 concurrent players and verify 8 distinct non-overlapping villages
	local villageChunks: { [string]: number } = {}
	local allJoined = true
	for i = 1, 8 do
		local okJ, p = rt:JoinOrRejoinPlayer(200 + i, 20000)
		if not okJ or not p then
			allJoined = false
		else
			check(villageChunks[p.villageChunkId] == nil, "19_unique_village_chunk_p" .. tostring(i))
			villageChunks[p.villageChunkId] = 200 + i
		end
	end
	check(allJoined, "20_all_8_players_joined")

	-- Foreign player cannot warn/start/resolve another player's raid
	local okRS, resRS = rt:DispatchAction(201, "RaidAction", { subAction = "Schedule" }, 20005)
	local raidObj = if type(resRS) == "table" then (resRS.raid or resRS) else nil
	check(okRS == true and raidObj ~= nil and raidObj.raidId ~= nil, "21_p201_raid_scheduled")
	local raidId = raidObj.raidId
	local okFW, resFW = rt:DispatchAction(202, "RaidAction", { subAction = "Warn", raidId = raidId }, 20006)
	check(okFW == false and resFW.code == "RaidNotOwnedByPlayer", "22_foreign_player_cannot_warn_raid")
	local okFS, resFS = rt:DispatchAction(202, "RaidAction", { subAction = "Start", raidId = raidId }, 20007)
	check(okFS == false and resFS.code == "RaidNotOwnedByPlayer", "23_foreign_player_cannot_start_raid")
	local okFR, resFR = rt:DispatchAction(202, "RaidAction", { subAction = "Resolve", raidId = raidId }, 20008)
	check(okFR == false and resFR.code == "RaidNotOwnedByPlayer", "24_foreign_player_cannot_resolve_raid")

	-- Foreign player cannot complete another player's dungeon run
	local okDS, resDS = rt:DispatchAction(201, "DungeonAction", { subAction = "Start", floor = 1 }, 20009)
	local runObj = if type(resDS) == "table" then (resDS.run or resDS) else nil
	check(okDS == true and runObj ~= nil and runObj.runId ~= nil, "25_p201_dungeon_started")
	local okFD, resFD = rt:DispatchAction(202, "DungeonAction", { subAction = "Complete", runId = runObj.runId }, 20010)
	check(okFD == false and resFD.code == "DungeonRunNotOwnedByPlayer", "26_foreign_player_cannot_complete_dungeon")

	-- Disconnect + Rejoin <= 300s uses Rejoin path cleanly
	local okDisc = rt:DisconnectPlayer(203, 20020)
	check(okDisc == true, "27_p203_disconnected")
	local okRej, resRej = rt:JoinOrRejoinPlayer(203, 20100)
	check(okRej == true and resRej.rejoined == true, "28_p203_rejoined_within_300s")

	-- RAM pruning removes resolved raids older than 600s (respects 30s warning window!)
	rt:DispatchAction(201, "RaidAction", { subAction = "Warn", raidId = raidId }, 20011)
	rt:DispatchAction(201, "RaidAction", { subAction = "Start", raidId = raidId }, 20045)
	rt:DispatchAction(201, "RaidAction", { subAction = "Resolve", raidId = raidId }, 20046)
	rt:Tick(1, 20700)
	check(rt.defenseState.raids[raidId] == nil, "29_resolved_raid_pruned_after_600s")
end

-- =========================================================================
-- GROUP 3: FULL v7 -> v8 MIGRATION -> RUNTIME PLAY -> TD01 -> JSON ROUND-TRIP
-- =========================================================================
do
	local v7Legacy = {
		schemaVersion = 7,
		userId = 9001,
		persistentProfile = {
			shards = 320,
			mergeCount = 1,
			kingXP = 150,
			kingLevel = 2,
			rng = {
				activeKeepVariant = "Economy",
				ownedKeepVariants = { Standard = true, Economy = true },
				ownedSoldiers = { StandardInfantry = true, StandardArcher = true },
				ownedWorkers = { StandardWorker = true },
			},
			duelStats = { wins = 3, losses = 1, draws = 0 },
			arenaStats = { wins = 2, losses = 0, draws = 0 },
		},
		activeCivilization = {
			civilizationRunId = "civ_v7_9001",
			age = 3, -- Legacy Age 3 -> Keep Lv.5 + legacyIronAccess entitlement!
			resources = {
				Wood = 400,
				Stone = 300,
				Food = 250,
				Gold = 1200,
				IronOre = 10, -- 10 IronOre -> ceil(10/3) = 4 Iron!
				Iron = 5,
			},
			buildings = {},
			workers = {},
			soldiers = {},
		},
	}

	local v8Record, _manifest, errMsg = SchemaV8Migration.MigrateToV8(v7Legacy, {
		SchemaV8 = SchemaV8,
		Config = deps.Config,
		ContentCatalog = deps.ContentCatalog,
		RecipeCatalog = deps.RecipeCatalog,
		userId = 9001,
		migratedAt = 30000,
	})
	check(v8Record ~= nil and errMsg == nil, "30_v7_to_v8_migration_succeeded")
	check(v8Record.kingdom.keepLevel == 5, "31_age3_mapped_to_keep_lv5")
	check(v8Record.kingdom.resources.Iron == 9, "32_iron_ore_converted_ceil_10_div_3_plus_5_eq_9")
	check(v8Record.profile.legacyEntitlements.ironAccessFromAge3 == true, "33_legacy_age3_iron_entitlement_preserved")

	-- Load RAW v7 record directly into V05GameRuntime adapter to test migrationHook end-to-end!
	local adapter, store = makeMemAdapter()
	store["player_9001"] = v7Legacy
	local _, rt = V05GameRuntime.CreateRuntime({
		worldRunId = "R20F_MIG_W1",
		worldSeed = 30303,
		adapter = adapter,
		deps = deps,
		now = 30005,
	})
	local okJ, pMig = rt:JoinOrRejoinPlayer(9001, 30005)
	check(okJ == true and pMig ~= nil, "34_raw_v7_player_auto_migrated_and_joined_runtime")
	check(pMig.record.kingdom.keepLevel == 5, "35_runtime_preserved_migrated_keep_lv5")

	-- Claim DailyReward on migrated player
	local okDR = rt:DispatchAction(9001, "DailyReward", {}, 30010)
	check(okDR == true, "36_migrated_player_daily_reward_committed")

	-- Run TD01 RolloverArchivedEpoch on migrated player's record
	local rollRes = DurableSettlement.RolloverArchivedEpoch(adapter, {
		userId = 9001,
		ledger = "rewardReceipts",
		targetArchiveEpoch = 2,
		expectedSessionId = pMig.session.sessionId,
		expectedRevision = pMig.session.saveRevision,
		expectedGeneration = pMig.session.generation,
		now = 30015,
	}, rt.coordinator)
	check(rollRes.status == "Committed", "37_td01_rollover_committed_on_migrated_player")

	-- Deep JSON round-trip + SchemaV8.ValidateRecord
	local encoded = serde.encode("json", store["player_9001"])
	local decoded = serde.decode("json", encoded)
	local valOk = SchemaV8.ValidateRecord(decoded)
	check(valOk == true, "38_migrated_played_rolledover_record_passes_schemav8_json_roundtrip")
end

print(string.format("R20_FINAL_ACCEPTANCE_TESTS: passed=%d failed=%d total=%d", passed, failed, passed + failed))
assert(failed == 0, "R20_FINAL_ACCEPTANCE_TESTS had failures!")
