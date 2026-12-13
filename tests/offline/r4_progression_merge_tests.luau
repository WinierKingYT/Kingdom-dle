-- tests/offline/r4_progression_merge_tests.luau
-- R4 (A05–A08 + Task G + R3.4-F01): Offline contract & regression tests for:
--   - ProgressionConfigV05 (provisional U01 balance guardrails)
--   - ProgressionResolver (Age-free access, M0-M3 class order, Iron & legacy Age 3 entitlement, Keep caps, immutability)
--   - KingdomMergeService (atomic Keep upgrade, Persistent-Kingdom Partial-Reset Merge, 20 preserved fields,
--     2 starter workers / 0 soldiers, U03 #12 refill priority, stale NPC gen guard, same-world external preservation,
--     600s Merge protection, post-commit rebuild non-rollback, HUD snapshot)
--   - ProgressionV05PanelHelper (minimum HUD formatting helpers)
--   - SessionFenceRejoin R3.4-F01 fix (recovery Unknown/failure does NOT return Committed)
-- NOTE: In-memory DataStore adapter tests verify logic offline; they are NOT a live Roblox DataStore guarantee.
-- Usage: lune run tests/offline/r4_progression_merge_tests.luau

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

local function deepEqual(a: any, b: any): boolean
	if type(a) ~= type(b) then
		return false
	end
	if type(a) ~= "table" then
		return a == b
	end
	for k, v in pairs(a) do
		if not deepEqual(v, b[k]) then
			return false
		end
	end
	for k in pairs(b) do
		if a[k] == nil then
			return false
		end
	end
	return true
end

local baseEnv: { [string]: any } = {
	Vector3 = roblox.Vector3,
	Color3 = roblox.Color3,
	math = math,
	table = table,
	string = string,
	bit32 = bit32,
	pairs = pairs,
	ipairs = ipairs,
	type = type,
	tonumber = tonumber,
	tostring = tostring,
	next = next,
	pcall = pcall,
	xpcall = xpcall,
	error = error,
	assert = assert,
	select = select,
	unpack = table.unpack,
	os = os,
	warn = function() end,
	print = print,
	task = { wait = function() end },
}

local function loadModule(path: string): any
	local src = fs.readFile(path)
	local fn = luau.load(src, { debugName = path, environment = baseEnv })
	return fn()
end

-- Load real production modules
local ProgressionConfigV05 = loadModule("src/ReplicatedStorage/Shared/ProgressionConfigV05.luau")
local ProgressionResolver = loadModule("src/ServerScriptService/Services/Progression/ProgressionResolver.luau")
local KingdomMergeService = loadModule("src/ServerScriptService/Services/Progression/KingdomMergeService.luau")
local ProgressionV05PanelHelper = loadModule("src/StarterPlayer/StarterPlayerScripts/HUD/ProgressionV05PanelHelper.luau")
local SchemaV8 = loadModule("src/ServerScriptService/Services/Persistence/SchemaV8.luau")
local DurableSettlement = loadModule("src/ServerScriptService/Services/Persistence/DurableSettlement.luau")
local SessionFenceRejoin = loadModule("src/ServerScriptService/Services/Persistence/SessionFenceRejoin.luau")

-- Minimal in-memory DataStore adapter with fault injection
local function createAdapter(initial: { [string]: any }?)
	local store: { [string]: any } = deepCopy(initial or {})
	local adapter: any = {
		failNextUpdate = false,
		failAfterWrite = false,
		updateCalls = 0,
	}
	function adapter:GetAsync(key: string)
		return deepCopy(store[key])
	end
	function adapter:UpdateAsync(key: string, transform: (any) -> any?)
		adapter.updateCalls += 1
		if adapter.failNextUpdate then
			adapter.failNextUpdate = false
			error("InjectedPreWriteTimeout")
		end
		local res = transform(deepCopy(store[key]))
		if res ~= nil then
			store[key] = deepCopy(res)
		end
		if adapter.failAfterWrite then
			adapter.failAfterWrite = false
			error("InjectedPostWriteTimeout")
		end
		return deepCopy(store[key])
	end
	function adapter:Peek(key: string)
		return deepCopy(store[key])
	end
	return adapter
end

local function makeRichV8Record(userId: number, sessionId: string, now: number): any
	local rec = SchemaV8.CreateDefaultRecord({ kingdomId = "kingdom_" .. tostring(userId) })
	rec.profile.mergeCount = 0
	rec.profile.kingLevel = 12
	rec.profile.kingXP = 3450
	rec.profile.shards = 777
	rec.profile.activeRaceId = "Dwarf"
	rec.profile.activeKingId = "King_Legendary_1"
	rec.profile.collection = {
		StandardInfantry = 2,
		DwarfKeep = 3,
		King_Legendary_1 = 4,
	}
	rec.profile.equipment = { Weapon = "Runeblade", Armor = "MythrilPlate" }
	rec.profile.pity = { goldWheel = 14, royalWheel = 3 }
	rec.profile.royalSpinEntitlements = { count = 5, lastGrantedAt = now - 100 }
	rec.profile.dungeon = { highestFloor = 18, firstClears = { ["Floor_18"] = true }, bestTimes = { ["Floor_18"] = 42 } }
	rec.profile.achievements = { ["FirstKeepLv5"] = true }
	rec.profile.legacyEntitlements = { ironAccessFromAge3 = false }

	rec.kingdom.generation = 1
	rec.kingdom.keepLevel = 5
	rec.kingdom.plotSize = 14
	rec.kingdom.resources = { Wood = 5000, Stone = 4000, Food = 3000, Gold = 15000, Iron = 250 }
	rec.kingdom.buildings = {
		{ buildingId = "Keep_1", definitionId = "Keep", level = 5, localX = 0, localZ = 0 },
		{ buildingId = "House_1", definitionId = "House", level = 5, localX = 4, localZ = -2 },
		{ buildingId = "Barracks_1", definitionId = "Barracks", level = 4, localX = -6, localZ = 3 },
	}
	rec.kingdom.wall = { level = 5, gates = { { gateId = "NorthGate", open = true } } }
	rec.kingdom.skillTree = { BuildingCapacity = 2, TerritoryCapacity = 1, ExtraConstructionSlot = 1 }
	rec.kingdom.monuments = { { monumentId = "Mon_Alpha", level = 2 } }
	rec.kingdom.constructionJobs = {
		{ jobId = "Job_House_Up", jobType = "BuildingUpgrade", targetBuildingId = "House_1", remainingWorkSeconds = 120 },
	}
	rec.kingdom.trainingJobs = {
		{ jobId = "Train_1", unitType = "Infantry", paidCost = { Food = 50, Gold = 20 }, remainingSeconds = 30 },
	}
	rec.kingdom.workers = {
		{ workerId = "Worker_G1_1", generation = 1, state = "Assigned" },
		{ workerId = "Worker_G1_2", generation = 1, state = "Assigned" },
		{ workerId = "Worker_G1_3", generation = 1, state = "Assigned" },
		{ workerId = "Worker_G1_4", generation = 1, state = "Assigned" },
	}
	rec.kingdom.soldiers = {
		{ soldierId = "Sol_G1_1", generation = 1, class = "Infantry" },
		{ soldierId = "Sol_G1_2", generation = 1, class = "Infantry" },
	}
	rec.kingdom.assignmentTemplates = {
		{ templateId = "TPL_IRON", role = "Worker", resourceType = "Iron", targetId = "Mine_1", desiredCount = 1, resolutionState = "Active", assignedWorkerIds = { "Worker_G1_4" } },
		{ templateId = "TPL_WOOD", role = "Worker", resourceType = "Wood", targetId = "Forest_1", desiredCount = 1, resolutionState = "Active", assignedWorkerIds = { "Worker_G1_2" } },
		{ templateId = "TPL_FOOD_SUSP", role = "Worker", resourceType = "Food", targetId = "Farm_Broken", desiredCount = 1, resolutionState = "Suspended", assignedWorkerIds = {} },
		{ templateId = "TPL_FOOD", role = "Worker", resourceType = "Food", targetId = "Farm_1", desiredCount = 1, resolutionState = "Active", assignedWorkerIds = { "Worker_G1_1" } },
		{ templateId = "TPL_STONE", role = "Worker", resourceType = "Stone", targetId = "Quarry_1", desiredCount = 1, resolutionState = "Active", assignedWorkerIds = { "Worker_G1_3" } },
	}
	rec.kingdom.armyGroups = {
		{ groupId = "AlphaSquad", desiredComposition = { Infantry = 4 } },
	}
	rec.kingdom.buffInventory = { DoubleGather = 3, SpeedBuild = 1 }
	rec.kingdom.activeBuffs = {
		{ buffId = "DoubleGather", remainingSeconds = 420 },
	}
	rec.kingdom.pendingRewards = {
		normal = {
			{
				rewardId = "rew_normal_only",
				source = "Quest",
				category = "NormalResource",
				channel = "normal",
				mergePolicy = "ResetOnMerge",
				items = { resources = { Wood = 500, Gold = 200 } },
				remaining = { resources = { Wood = 500, Gold = 200 } },
				grantedAt = now - 60,
			},
			{
				rewardId = "rew_mixed_split",
				source = "DungeonFirstClear",
				category = "Mixed",
				channel = "normal",
				mergePolicy = "SplitOnMerge",
				items = { resources = { Gold = 1000 }, shards = 50 },
				remaining = { resources = { Gold = 1000 }, shards = 50 },
				grantedAt = now - 50,
			},
			{
				rewardId = "rew_migration_comp",
				source = "V7ToV8Migration",
				channel = "normal",
				category = "ProtectedMigrationCompensation",
				mergePolicy = "PreserveOnMerge",
				items = { resources = { Iron = 90 } },
				remaining = { resources = { Iron = 90 } },
				grantedAt = now - 30,
			},
		},
		paid = {
			{
				rewardId = "rew_paid_entitlement",
				source = "DevProduct",
				category = "PaidEntitlement",
				channel = "paid",
				mergePolicy = "PreserveOnMerge",
				items = { shards = 200 },
				remaining = { shards = 200 },
				grantedAt = now - 40,
			},
		},
	}

	rec.operations.saveRevision = 10
	rec.operations.sessionFence = {
		sessionId = sessionId,
		serverWorldRunId = "srv_run_1",
		sessionLockExpiresAt = now + 180,
	}
	return rec
end

local deps = {
	DurableSettlement = DurableSettlement,
	ProgressionResolver = ProgressionResolver,
	ProgressionConfigV05 = ProgressionConfigV05,
}

-- ============================================================================
-- 1. Provisional U01 Config Guardrails
-- ============================================================================
check("U01_provisional_flag_true", ProgressionConfigV05.PROVISIONAL_UNAPPROVED == true)
check("U01_prod_disabled_false", ProgressionConfigV05.ENABLED_IN_PRODUCTION == false)
check("U01_max_merge_is_3", ProgressionConfigV05.MAX_MERGE == 3 and ProgressionConfigV05.MERGE_TIERS[4] == nil)
check("U01_merge_protection_600s", ProgressionConfigV05.MERGE_PROTECTION_SECONDS == 600)
check("U01_starter_workers_2_soldiers_0", ProgressionConfigV05.POST_MERGE_STARTER_WORKERS == 2 and ProgressionConfigV05.POST_MERGE_SOLDIERS == 0)

-- ============================================================================
-- 2. A05: Age-Free Progression, M0-M3 Class Order, Iron & Legacy Entitlement, Keep Cap & Immutability
-- ============================================================================
do
	local state = makeRichV8Record(101, "sess_101", 1000)
	-- Inject spoofed legacy Age and client-forged unlock fields!
	state.age = 3
	state.v03Age = 3
	state.profile.age = 3
	state.profile.forgedUnlock = true
	state.kingdom.age = 3

	-- At Merge 0 without legacy Iron entitlement: Infantry allowed; Cavalry, Archer, Mage, Iron BLOCKED despite age=3!
	local infAcc = ProgressionResolver.EvaluateAccess(state, "Infantry", ProgressionConfigV05)
	local cavAcc = ProgressionResolver.EvaluateAccess(state, "Cavalry", ProgressionConfigV05)
	local arcAcc = ProgressionResolver.EvaluateAccess(state, "Archer", ProgressionConfigV05)
	local magAcc = ProgressionResolver.EvaluateAccess(state, "Mage", ProgressionConfigV05)
	local ironAcc = ProgressionResolver.EvaluateAccess(state, "Iron", ProgressionConfigV05)

	check("A05_M0_infantry_allowed", infAcc.allowed == true)
	check("A05_M0_cavalry_blocked_despite_age3", cavAcc.allowed == false and string.find(tostring(cavAcc.lockReason), "Merge 1") ~= nil)
	check("A05_M0_archer_blocked_despite_age3", arcAcc.allowed == false and string.find(tostring(arcAcc.lockReason), "Merge 2") ~= nil)
	check("A05_M0_mage_blocked_despite_age3", magAcc.allowed == false and string.find(tostring(magAcc.lockReason), "Merge 3") ~= nil)
	check("A05_M0_iron_blocked_despite_age3", ironAcc.allowed == false)

	-- Legacy Age 3 Iron entitlement (U02 #2) unlocks Iron at Merge 0 without inflating mergeCount!
	state.profile.legacyEntitlements.ironAccessFromAge3 = true
	local ironLeg = ProgressionResolver.EvaluateAccess(state, "Iron", ProgressionConfigV05)
	local hasIron, usedLegacy = ProgressionResolver.HasIronAccess(state, ProgressionConfigV05)
	check("A05_legacy_age3_iron_allowed_at_M0", ironLeg.allowed == true and ironLeg.usedLegacyEntitlement == true)
	check("A05_hasIron_reports_legacy_flag", hasIron == true and usedLegacy == true and state.profile.mergeCount == 0)

	-- M0-M3 class order & Keep caps 5/10/15/20
	check("A05_keep_cap_M0", ProgressionResolver.GetKeepLevelCap(0, ProgressionConfigV05) == 5)
	check("A05_keep_cap_M1", ProgressionResolver.GetKeepLevelCap(1, ProgressionConfigV05) == 10)
	check("A05_keep_cap_M2", ProgressionResolver.GetKeepLevelCap(2, ProgressionConfigV05) == 15)
	check("A05_keep_cap_M3", ProgressionResolver.GetKeepLevelCap(3, ProgressionConfigV05) == 20)
	check("A05_keep_cap_clamped_no_M4", ProgressionResolver.GetKeepLevelCap(99, ProgressionConfigV05) == 20)

	state.profile.mergeCount = 1
	check("A05_M1_cavalry_allowed", ProgressionResolver.EvaluateAccess(state, "Cavalry", ProgressionConfigV05).allowed == true)
	check("A05_M1_archer_blocked", ProgressionResolver.EvaluateAccess(state, "Archer", ProgressionConfigV05).allowed == false)
	state.profile.mergeCount = 2
	check("A05_M2_archer_allowed", ProgressionResolver.EvaluateAccess(state, "Archer", ProgressionConfigV05).allowed == true)
	check("A05_M2_mage_blocked", ProgressionResolver.EvaluateAccess(state, "Mage", ProgressionConfigV05).allowed == false)
	state.profile.mergeCount = 3
	check("A05_M3_mage_allowed", ProgressionResolver.EvaluateAccess(state, "Mage", ProgressionConfigV05).allowed == true)

	-- Building/wall level <= Keep level
	local okLv5 = ProgressionResolver.ValidateBuildingLevelAgainstKeep(5, 5)
	local okLv6, lv6Err = ProgressionResolver.ValidateBuildingLevelAgainstKeep(6, 5)
	check("A05_building_eq_keep_ok", okLv5 == true)
	check("A05_building_gt_keep_blocked", okLv6 == false and string.find(tostring(lv6Err), "ExceedsKeepLevel") ~= nil)

	-- Keep immutability
	local demOk = ProgressionResolver.ValidateKeepImmutability("Demolish", "Keep")
	local movOk = ProgressionResolver.ValidateKeepImmutability("Move", "Keep")
	local losOk = ProgressionResolver.ValidateKeepImmutability("Lose", "Keep")
	local houseDemOk = ProgressionResolver.ValidateKeepImmutability("Demolish", "House")
	check("A05_keep_cannot_demolish_move_lose", not demOk and not movOk and not losOk)
	check("A05_non_keep_can_demolish", houseDemOk == true)

	-- Collection stages 1-4 independent of legacy Age
	check("A05_collection_stage_4_preserved_age_independent", state.profile.collection.King_Legendary_1 == 4)
end

-- ============================================================================
-- 3. Task C: Atomic Keep Upgrade Reservation, Completion, Dedup & Over-Cap Block
-- ============================================================================
do
	local now = 2000
	local rec = makeRichV8Record(102, "sess_102", now)
	rec.kingdom.keepLevel = 4 -- cap at M0 is 5
	rec.kingdom.buildings[1].level = 4
	rec.kingdom.resources = { Wood = 1000, Stone = 1000, Food = 500, Gold = 1000, Iron = 0 }
	local adapter = createAdapter({ ["player_102"] = rec })
	local coord = DurableSettlement.CreateCoordinator()

	-- Start Keep upgrade Lv.4 -> Lv.5
	local startRes = KingdomMergeService.StartKeepUpgrade(adapter, {
		operationId = "keep_up_4_to_5",
		userId = 102,
		expectedSessionId = "sess_102",
		expectedRevision = 10,
		expectedGeneration = 1,
		now = now,
	}, deps, coord)
	check("KeepUp_start_committed", startRes.status == "Committed" and startRes.isDuplicate == false and startRes.job ~= nil)
	local afterStart = adapter:Peek("player_102")
	local lv5Cost = ProgressionConfigV05.KEEP_LEVELS[5].cost
	check("KeepUp_cost_deducted_once", afterStart.kingdom.resources.Wood == 1000 - lv5Cost.Wood and afterStart.kingdom.resources.Stone == 1000 - lv5Cost.Stone)

	-- Retry same operationId -> idempotent duplicate, NO double cost deduction!
	local dupStart = KingdomMergeService.StartKeepUpgrade(adapter, {
		operationId = "keep_up_4_to_5",
		userId = 102,
		expectedSessionId = "sess_102",
		expectedRevision = 10,
		expectedGeneration = 1,
		now = now + 1,
	}, deps, coord)
	check("KeepUp_start_idempotent_dup", dupStart.status == "Committed" and dupStart.isDuplicate == true)
	check("KeepUp_no_double_deduction", adapter:Peek("player_102").kingdom.resources.Wood == 1000 - lv5Cost.Wood)

	-- Second concurrent Keep upgrade blocked
	local secondStart = KingdomMergeService.StartKeepUpgrade(adapter, {
		operationId = "keep_up_concurrent",
		userId = 102,
		expectedSessionId = "sess_102",
		expectedRevision = 11,
		expectedGeneration = 1,
		now = now + 2,
	}, deps, coord)
	check("KeepUp_concurrent_blocked", secondStart.status == "DefinitiveFailure")

	-- Complete Keep upgrade job -> Keep Lv.5 + building synced
	local compRes = KingdomMergeService.CompleteKeepUpgradeJob(adapter, {
		operationId = "keep_comp_4_to_5",
		jobId = startRes.job.jobId,
		userId = 102,
		expectedSessionId = "sess_102",
		expectedRevision = 11,
		expectedGeneration = 1,
		now = now + 60,
	}, deps, coord)
	check("KeepUp_complete_committed", compRes.status == "Committed" and compRes.newKeepLevel == 5)
	local afterComp = adapter:Peek("player_102")
	check("KeepUp_building_level_synced", afterComp.kingdom.keepLevel == 5 and afterComp.kingdom.buildings[1].level == 5)

	-- Attempting Lv.5 -> Lv.6 at Merge 0 blocked by cap (5)!
	local overCapRes = KingdomMergeService.StartKeepUpgrade(adapter, {
		operationId = "keep_up_5_to_6_blocked",
		userId = 102,
		expectedSessionId = "sess_102",
		expectedRevision = 12,
		expectedGeneration = 1,
		now = now + 61,
	}, deps, coord)
	check("KeepUp_over_cap_blocked", overCapRes.status == "DefinitiveFailure" and string.find(tostring(overCapRes.reason), "KeepLevelCapReached") ~= nil)
end

-- ============================================================================
-- 4. A06, A07, A08: Persistent-Kingdom Partial-Reset Merge (Full Contract Verification)
-- ============================================================================
do
	local now = 5000
	local initialRec = makeRichV8Record(200, "sess_200", now)
	local adapter = createAdapter({ ["player_200"] = initialRec })
	local coord = DurableSettlement.CreateCoordinator()
	local extWorld = KingdomMergeService.CreateExternalWorldMergeAdapter({
		conqueredTerritories = { ["T_North"] = { ownerUserId = 200, generation = 1 } },
		externalCamps = { ["C_Iron"] = { ownerUserId = 200, generation = 1 } },
		externalDefenseTowers = { ["TW_1"] = { ownerUserId = 200, generation = 1 } },
		forwardBarracks = { ["FB_1"] = { ownerUserId = 200, generation = 1 } },
		ancientCitadelOwnerUserId = 200,
	})

	-- Preview matches commit preconditions
	local previewOk = KingdomMergeService.BuildMergePreview(initialRec, { confirmed = true }, deps)
	check("A06_preview_can_merge", previewOk.canMerge == true and previewOk.targetMerge == 1 and previewOk.nextKeepLevelCap == 10 and previewOk.goldCost == 10000)

	-- Unconfirmed Merge rejected
	local unconfRes = KingdomMergeService.CommitPersistentMerge(adapter, {
		operationId = "merge_unconf",
		userId = 200,
		expectedSessionId = "sess_200",
		expectedRevision = 10,
		expectedGeneration = 1,
		now = now,
		confirmed = false,
	}, deps, coord)
	check("A06_unconfirmed_rejected", unconfRes.status == "DefinitiveFailure")

	-- Active Raid conflict blocks Merge (A08)
	local raidBlockRes = KingdomMergeService.CommitPersistentMerge(adapter, {
		operationId = "merge_raid_block",
		userId = 200,
		expectedSessionId = "sess_200",
		expectedRevision = 10,
		expectedGeneration = 1,
		now = now,
		confirmed = true,
		activeConflictChecker = function()
			return true, "ActiveNpcRaid"
		end,
	}, deps, coord)
	check("A08_active_raid_blocks_merge", raidBlockRes.status == "DefinitiveFailure" and string.find(tostring(raidBlockRes.reason), "ActiveNpcRaid") ~= nil)

	-- Insufficient Gold rejected
	local lowGoldRec = deepCopy(initialRec)
	lowGoldRec.kingdom.resources.Gold = 9999
	local lowGoldPrev = KingdomMergeService.BuildMergePreview(lowGoldRec, { confirmed = true }, deps)
	check("A06_insufficient_gold_rejected", lowGoldPrev.canMerge == false and string.find(tostring(lowGoldPrev.lockReason), "InsufficientGold") ~= nil)

	-- Missing Keep cap rejected
	local lowKeepRec = deepCopy(initialRec)
	lowKeepRec.kingdom.keepLevel = 4
	local lowKeepPrev = KingdomMergeService.BuildMergePreview(lowKeepRec, { confirmed = true }, deps)
	check("A06_missing_keep_cap_rejected", lowKeepPrev.canMerge == false and string.find(tostring(lowKeepPrev.lockReason), "KeepCapNotReached") ~= nil)

	-- Unsettled pendingIntents blocks Merge
	local intentRec = deepCopy(initialRec)
	intentRec.operations.pendingIntents["op_pending_1"] = { operationId = "op_pending_1" }
	local intentPrev = KingdomMergeService.BuildMergePreview(intentRec, { confirmed = true }, deps)
	check("A06_pending_intents_blocks_merge", intentPrev.canMerge == false and string.find(tostring(intentPrev.lockReason), "PendingIntentsMustBeSettledBeforeMerge") ~= nil)

	-- Merge 3 -> Merge 4 blocked
	local maxMRec = deepCopy(initialRec)
	maxMRec.profile.mergeCount = 3
	maxMRec.kingdom.keepLevel = 20
	local maxMPrev = KingdomMergeService.BuildMergePreview(maxMRec, { confirmed = true }, deps)
	check("A06_merge4_blocked", maxMPrev.canMerge == false and string.find(tostring(maxMPrev.lockReason), "MaxMergeReached") ~= nil)

	-- Stale session rejected
	local staleSessRes = KingdomMergeService.CommitPersistentMerge(adapter, {
		operationId = "merge_stale_sess",
		userId = 200,
		expectedSessionId = "sess_OLD",
		expectedRevision = 10,
		expectedGeneration = 1,
		now = now,
		confirmed = true,
	}, deps, coord)
	check("A06_stale_session_rejected", staleSessRes.status == "DefinitiveFailure" and string.find(tostring(staleSessRes.reason), "SessionFenceMismatch") ~= nil)

	-- Execute valid Merge 0 -> 1!
	local mergeRes = KingdomMergeService.CommitPersistentMerge(adapter, {
		operationId = "merge_0_to_1",
		userId = 200,
		expectedSessionId = "sess_200",
		expectedRevision = 10,
		expectedGeneration = 1,
		now = now,
		confirmed = true,
		externalWorldAdapter = extWorld,
	}, deps, coord)
	check("A06_merge_committed", mergeRes.status == "Committed" and mergeRes.isDuplicate == false and mergeRes.newMergeCount == 1 and mergeRes.newGeneration == 2)

	local after = adapter:Peek("player_200")

	-- A06: 5 resources strictly zeroed (zero starter bundle!)
	check("A06_all_5_resources_zeroed",
		after.kingdom.resources.Wood == 0
		and after.kingdom.resources.Stone == 0
		and after.kingdom.resources.Food == 0
		and after.kingdom.resources.Gold == 0
		and after.kingdom.resources.Iron == 0
	)
	-- A06: Exact 2 starter workers & 0 physical soldiers, trainingJobs cleared (no refund)
	check("A06_exact_2_workers", #after.kingdom.workers == 2 and after.kingdom.workers[1].generation == 2 and after.kingdom.workers[2].generation == 2)
	check("A06_zero_soldiers", #after.kingdom.soldiers == 0)
	check("A06_training_jobs_cleared", #after.kingdom.trainingJobs == 0)

	-- A07: All 20 preserved fields intact!
	check("A07_kingdomId_preserved", after.kingdom.kingdomId == initialRec.kingdom.kingdomId)
	check("A07_keepLevel_preserved", after.kingdom.keepLevel == 5)
	check("A07_buildings_and_coords_preserved", deepEqual(after.kingdom.buildings, initialRec.kingdom.buildings))
	check("A07_plotSize_preserved", after.kingdom.plotSize == 14)
	check("A07_wall_and_gates_preserved", deepEqual(after.kingdom.wall, initialRec.kingdom.wall))
	check("A07_skillTree_preserved", deepEqual(after.kingdom.skillTree, initialRec.kingdom.skillTree))
	check("A07_shards_preserved", after.profile.shards == 777)
	check("A07_collection_stages_preserved", deepEqual(after.profile.collection, initialRec.profile.collection))
	check("A07_race_king_xp_equip_preserved",
		after.profile.activeRaceId == "Dwarf"
		and after.profile.activeKingId == "King_Legendary_1"
		and after.profile.kingLevel == 12
		and after.profile.kingXP == 3450
		and deepEqual(after.profile.equipment, initialRec.profile.equipment)
	)
	check("A07_dungeon_pity_spins_ach_preserved",
		deepEqual(after.profile.dungeon, initialRec.profile.dungeon)
		and deepEqual(after.profile.pity, initialRec.profile.pity)
		and deepEqual(after.profile.royalSpinEntitlements, initialRec.profile.royalSpinEntitlements)
		and deepEqual(after.profile.achievements, initialRec.profile.achievements)
	)
	check("A07_monuments_preserved", deepEqual(after.kingdom.monuments, initialRec.kingdom.monuments))
	check("A07_constructionJobs_preserved", deepEqual(after.kingdom.constructionJobs, initialRec.kingdom.constructionJobs))
	check("A07_armyGroups_preserved", deepEqual(after.kingdom.armyGroups, initialRec.kingdom.armyGroups))
	check("A07_buffs_preserved",
		deepEqual(after.kingdom.buffInventory, initialRec.kingdom.buffInventory)
		and deepEqual(after.kingdom.activeBuffs, initialRec.kingdom.activeBuffs)
	)

	-- A07: Pending rewards policy (U03 #9): normal-only removed (1), mixed split (1, protected remainder kept), paid (1) & migration (1) kept -> preservedCount = 3!
	check("A07_pending_policy_counts",
		mergeRes.pendingPolicyReport.removedCount == 1
		and mergeRes.pendingPolicyReport.splitCount == 1
		and mergeRes.pendingPolicyReport.preservedCount == 3
		and #after.kingdom.pendingRewards.normal == 2
		and #after.kingdom.pendingRewards.paid == 1
	)
	local foundSplit: any = nil
	for _, pr in ipairs(after.kingdom.pendingRewards.normal) do
		if pr.rewardId == "rew_mixed_split" then
			foundSplit = pr
		end
	end
	check("A07_mixed_split_keeps_shards_drops_gold", foundSplit ~= nil and foundSplit.remaining.shards == 50 and foundSplit.remaining.resources == nil)

	-- A07 / Task E: 2 starter workers assigned in strict U03 #12 order (Food -> Wood), skipping Suspended Food template, zero new templates!
	check("A07_template_count_unchanged", #after.kingdom.assignmentTemplates == #initialRec.kingdom.assignmentTemplates)
	check("A07_refill_strict_Food_then_Wood",
		mergeRes.refillReport.assignedCount == 2
		and mergeRes.refillReport.skippedInvalidCount == 1
		and mergeRes.refillReport.assignments[1].templateId == "TPL_FOOD"
		and mergeRes.refillReport.assignments[2].templateId == "TPL_WOOD"
	)

	-- Stale NPC generation guard
	local okOldGen = KingdomMergeService.ValidateNpcGeneration(1, after.kingdom.generation)
	local okNewGen = KingdomMergeService.ValidateNpcGeneration(2, after.kingdom.generation)
	check("A07_stale_npc_gen_rejected", okOldGen == false and okNewGen == true)

	-- R7 hook: AssignNewlyTrainedNpc places 3rd worker into Stone (next priority after Food & Wood!)
	local newWorker3 = { workerId = "Worker_G2_3", generation = 2, state = "Idle" }
	local okAssign3, tplId3 = KingdomMergeService.AssignNewlyTrainedNpc(after, newWorker3, ProgressionConfigV05)
	check("A07_R7_newly_trained_fills_Stone_next", okAssign3 == true and tplId3 == "TPL_STONE" and newWorker3.state == "Assigned")

	-- A06: Duplicate Merge operationId is idempotent (NO second Merge, NO generation 3!)
	local dupMerge = KingdomMergeService.CommitPersistentMerge(adapter, {
		operationId = "merge_0_to_1",
		userId = 200,
		expectedSessionId = "sess_200",
		expectedRevision = 10,
		expectedGeneration = 1,
		now = now + 2,
		confirmed = true,
	}, deps, coord)
	check("A06_duplicate_merge_idempotent", dupMerge.status == "Committed" and dupMerge.isDuplicate == true and adapter:Peek("player_200").profile.mergeCount == 1)

	-- A08: Same-world external ownerships preserved & generation updated
	check("A08_external_ownerships_preserved",
		mergeRes.externalWorldSummary.territoriesPreserved == 1
		and mergeRes.externalWorldSummary.campsPreserved == 1
		and mergeRes.externalWorldSummary.towersPreserved == 1
		and mergeRes.externalWorldSummary.forwardBarracksPreserved == 1
		and mergeRes.externalWorldSummary.citadelPreserved == true
	)
	local extSnap = extWorld:GetSnapshot()
	check("A08_external_generation_synced", extSnap.conqueredTerritories.T_North.generation == 2)

	-- A08: 600s Merge protection persistent timestamp (does NOT restart on logout/login!)
	check("A08_protection_until_now_plus_600", after.kingdom.mergeProtectionUntil == now + 600)
	local protAt300 = KingdomMergeService.EvaluateMergeProtection(after, now + 300)
	local protAt601 = KingdomMergeService.EvaluateMergeProtection(after, now + 601)
	check("A08_protection_active_at_300s", protAt300.active == true and protAt300.remainingSeconds == 300 and protAt300.blocksNewNpcRaids == true and protAt300.blocksNewConquests == true)
	check("A08_protection_expired_at_601s", protAt601.active == false and protAt601.remainingSeconds == 0)
	local canRaidDuring = KingdomMergeService.CanStartNpcRaidOnPlayer(after, now + 100)
	local canConqDuring = KingdomMergeService.CanStartNewConquest(after, now + 100)
	local canRaidAfter = KingdomMergeService.CanStartNpcRaidOnPlayer(after, now + 601)
	check("A08_raid_conquest_hooks_respect_protection", not canRaidDuring and not canConqDuring and canRaidAfter)
end

-- ============================================================================
-- 5. A06: Unknown Merge Freeze & Post-Commit Rebuild Failure Non-Rollback
-- ============================================================================
do
	local now = 7000
	local rec = makeRichV8Record(201, "sess_201", now)
	local adapter = createAdapter({ ["player_201"] = rec })
	local coord = DurableSettlement.CreateCoordinator()

	-- Post-write timeout -> Unknown + coordinator freezes player!
	adapter.failAfterWrite = true
	local unkRes = KingdomMergeService.CommitPersistentMerge(adapter, {
		operationId = "merge_post_write_timeout",
		userId = 201,
		expectedSessionId = "sess_201",
		expectedRevision = 10,
		expectedGeneration = 1,
		now = now,
		confirmed = true,
	}, deps, coord)
	check("A06_post_write_timeout_returns_Unknown", unkRes.status == "Unknown")
	check("A06_unknown_freezes_player_mutations", coord:IsUnknownBlocked(201) == true)

	-- Post-commit RAM rebuild failure does NOT roll back durable DataStore!
	local rec2 = makeRichV8Record(202, "sess_202", now)
	local adapter2 = createAdapter({ ["player_202"] = rec2 })
	local coord2 = DurableSettlement.CreateCoordinator()
	local rbRes = KingdomMergeService.CommitPersistentMerge(adapter2, {
		operationId = "merge_rebuild_fail",
		userId = 202,
		expectedSessionId = "sess_202",
		expectedRevision = 10,
		expectedGeneration = 1,
		now = now,
		confirmed = true,
		onPostCommitRebuild = function()
			return false, "SimulatedWorldRebuildError"
		end,
	}, deps, coord2)
	check("A06_rebuild_failure_keeps_committed_datastore",
		rbRes.status == "Committed"
		and rbRes.rebuildFailed == true
		and rbRes.requiresRebuildFromAuthoritative == true
		and adapter2:Peek("player_202").profile.mergeCount == 1
	)
end

-- ============================================================================
-- 6. Task G: Minimum HUD Snapshot & ProgressionV05PanelHelper
-- ============================================================================
do
	local now = 8000
	local rec = makeRichV8Record(203, "sess_203", now)
	rec.kingdom.mergeProtectionUntil = now + 125
	local snap = KingdomMergeService.BuildProgressionHudSnapshot(rec, { now = now }, deps)
	check("TaskG_snapshot_fields_present",
		snap.keepLevel == 5
		and snap.mergeCount == 0
		and snap.keepLevelCap == 5
		and snap.provisionalBalance == true
		and snap.requiresExplicitMergeConfirmation == true
		and snap.mergePreview.canMerge == true
	)
	local header = ProgressionV05PanelHelper.FormatKeepHeader(snap)
	local nextUp = ProgressionV05PanelHelper.FormatNextKeepUpgrade(snap)
	local mergeSum = ProgressionV05PanelHelper.FormatMergeSummary(snap)
	check("TaskG_helper_formats_header", string.find(header, "Kale Lv.5/5") ~= nil and string.find(header, "Merge 0") ~= nil)
	check("TaskG_helper_formats_keep_cap_reached", string.find(nextUp, "tavan") ~= nil)
	check("TaskG_helper_formats_merge_summary",
		mergeSum.canConfirmMerge == true
		and string.find(mergeSum.title, "Merge 1") ~= nil
		and string.find(mergeSum.costText, "10000") ~= nil
		and string.find(mergeSum.protectionText, "125") ~= nil
	)
end

-- ============================================================================
-- 7. R3.4-F01 Fix: LoadAndMigratePlayer NEVER returns Committed when intent recovery halts on Unknown
-- ============================================================================
do
	local now = 9000
	local rec = makeRichV8Record(300, "sess_old_300", now - 500)
	rec.operations.sessionFence.sessionLockExpiresAt = now - 10 -- expired so new session can acquire
	rec.operations.pendingIntents["op_stuck_intent"] = {
		operationId = "op_stuck_intent",
		operationKind = "DurableReward",
		userId = 300,
		source = "Test",
		createdAt = now - 100,
		fingerprint = "fp_1",
		immutableOutcome = { resources = { Wood = 50 } },
	}
	-- Adapter succeeds on lock acquisition (1st UpdateAsync), then throws timeout on intent recovery (2nd UpdateAsync)
	local store: { [string]: any } = { ["player_300"] = deepCopy(rec) }
	local calls = 0
	local flakyAdapter: any = {}
	function flakyAdapter:GetAsync(key: string)
		return deepCopy(store[key])
	end
	function flakyAdapter:UpdateAsync(key: string, transform: (any) -> any?)
		calls += 1
		local res = transform(deepCopy(store[key]))
		if res ~= nil then
			store[key] = deepCopy(res)
		end
		if calls >= 2 then
			error("InjectedIntentRecoveryTimeout")
		end
		return deepCopy(store[key])
	end

	local harness = SessionFenceRejoin.CreateIsolatedRuntimeHarness({
		adapter = flakyAdapter,
		serverWorldRunId = "srv_f01_test",
		SchemaV8 = SchemaV8,
		DurableSettlement = DurableSettlement,
		clockFn = function()
			return now
		end,
	})
	local loadRes = harness:LoadAndMigratePlayer(300, "sess_new_300")
	check("R34_F01_recovery_unknown_blocks_committed_load",
		loadRes.status == "Unknown"
		and string.find(tostring(loadRes.reason), "IntentRecoveryHaltedOnUnknown") ~= nil
	)
end

print(string.format("r4_progression_merge_tests: %d passed, %d failed", passed, failed))
if failed > 0 then
	process.exit(1)
end
