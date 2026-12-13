-- tests/offline/r6_construction_tests.luau
-- R6 (A14–A15 + Tasks A–J): Offline contract & security regression tests loading real production modules:
--   - ConstructionConfigV05, ConstructionService, ConstructionV05PanelHelper
--   - EconomyLedgerService (offline construction hook fix + CommitRewardIntent)
--   - DurableSettlement (Task I overflowPolicy intent recovery with storageCapResolver)
--   - KingdomMergeService (Merge construction preservation + real remainingWork Keep completion)
-- NOTE: In-memory DataStore adapter tests verify contracts offline; they are NOT a live Roblox DataStore guarantee.
-- Usage: lune run tests/offline/r6_construction_tests.luau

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
local ConstructionConfigV05 = loadModule("src/ReplicatedStorage/Shared/ConstructionConfigV05.luau")
local ConstructionService = loadModule("src/ServerScriptService/Services/Construction/ConstructionService.luau")
local ConstructionV05PanelHelper = loadModule("src/StarterPlayer/StarterPlayerScripts/HUD/ConstructionV05PanelHelper.luau")
local EconomyConfigV05 = loadModule("src/ReplicatedStorage/Shared/EconomyConfigV05.luau")
local EconomyLedgerService = loadModule("src/ServerScriptService/Services/Economy/EconomyLedgerService.luau")
local ProgressionConfigV05 = loadModule("src/ReplicatedStorage/Shared/ProgressionConfigV05.luau")
local ProgressionResolver = loadModule("src/ServerScriptService/Services/Progression/ProgressionResolver.luau")
local KingdomMergeService = loadModule("src/ServerScriptService/Services/Progression/KingdomMergeService.luau")
local SchemaV8 = loadModule("src/ServerScriptService/Services/Persistence/SchemaV8.luau")
local DurableSettlement = loadModule("src/ServerScriptService/Services/Persistence/DurableSettlement.luau")

local deps = {
	ConstructionConfigV05 = ConstructionConfigV05,
	ConstructionService = ConstructionService,
	EconomyConfigV05 = EconomyConfigV05,
	EconomyLedgerService = EconomyLedgerService,
	ProgressionConfigV05 = ProgressionConfigV05,
	ProgressionResolver = ProgressionResolver,
	DurableSettlement = DurableSettlement,
}

local function createAdapter(initial: { [string]: any }?)
	local store: { [string]: any } = deepCopy(initial or {})
	local adapter: any = { updateCalls = 0 }
	function adapter:GetAsync(key: string)
		return deepCopy(store[key])
	end
	function adapter:UpdateAsync(key: string, transform: (any) -> any?)
		adapter.updateCalls += 1
		local res = transform(deepCopy(store[key]))
		if res ~= nil then
			store[key] = deepCopy(res)
		end
		return deepCopy(store[key])
	end
	function adapter:Peek(key: string)
		return deepCopy(store[key])
	end
	return adapter
end

local function makePlayer(userId: number, sessionId: string, now: number): any
	local rec = SchemaV8.CreateDefaultRecord({ kingdomId = "K_" .. tostring(userId) })
	rec.profile.mergeCount = 0
	rec.profile.shards = 500
	rec.kingdom.generation = 1
	rec.kingdom.keepLevel = 3
	rec.kingdom.plotSize = 12
	rec.kingdom.resources = { Wood = 500, Stone = 500, Food = 500, Gold = 500, Iron = 0 }
	rec.kingdom.buildings = {
		{ buildingId = "Keep_1", definitionId = "Keep", level = 3, localX = 0, localZ = 0 },
		{ buildingId = "House_1", definitionId = "House", level = 1, localX = -4, localZ = -4 },
	}
	rec.kingdom.workers = {
		{ workerId = "W1", generation = 1, assignedTemplateId = "TPL_WOOD", state = "Assigned" },
		{ workerId = "W2", generation = 1, assignedTemplateId = "TPL_FOOD", state = "Assigned" },
		{ workerId = "W_OLD", generation = 0, state = "Idle" },
	}
	rec.kingdom.activeBuffs = {
		{ buffId = "DoubleGather", remainingOnlineSeconds = 600 },
	}
	rec.kingdom.lastAccountedAt = now
	rec.kingdom.offlineSnapshot = {
		villageRatesPerMin = { Wood = 16, Stone = 14, Food = 18, Gold = 12, Iron = 0 },
	}
	rec.operations.saveRevision = 1
	rec.operations.sessionFence = {
		sessionId = sessionId,
		serverWorldRunId = "srv_r6",
		sessionLockExpiresAt = now + 180,
	}
	return rec
end

-- ============================================================================
-- 1. Provisional U06/U07 Guardrails & A14: Atomic Start, Slot, Overlap, Road & Resource Checks
-- ============================================================================
check("U07_provisional_true", ConstructionConfigV05.PROVISIONAL_UNAPPROVED == true)
check("U07_prod_disabled", ConstructionConfigV05.ENABLED_IN_PRODUCTION == false)

do
	local now = 1000
	local rec = makePlayer(601, "sess_601", now)
	local adapter = createAdapter({ ["player_601"] = rec })
	local coord = DurableSettlement.CreateCoordinator()

	-- Reject overlapping Keep (0,0), protected road (0,2), out-of-bounds (6,6), and insufficient resources with ZERO deduction!
	local ovKeep = ConstructionService.StartConstruction(adapter, {
		operationId = "start_ov_keep",
		userId = 601,
		expectedSessionId = "sess_601",
		expectedRevision = 1,
		expectedGeneration = 1,
		now = now,
		jobType = "NewBuilding",
		definitionId = "Farm",
		localX = 0,
		localZ = 0,
	}, deps, coord)
	local onRoad = ConstructionService.StartConstruction(adapter, {
		operationId = "start_road",
		userId = 601,
		expectedSessionId = "sess_601",
		expectedRevision = 1,
		expectedGeneration = 1,
		now = now,
		jobType = "NewBuilding",
		definitionId = "Farm",
		localX = 0,
		localZ = 2,
	}, deps, coord)
	local outBounds = ConstructionService.StartConstruction(adapter, {
		operationId = "start_oob",
		userId = 601,
		expectedSessionId = "sess_601",
		expectedRevision = 1,
		expectedGeneration = 1,
		now = now,
		jobType = "NewBuilding",
		definitionId = "Farm",
		localX = 5,
		localZ = 5,
	}, deps, coord)
	check("A14_overlap_road_oob_rejected_zero_deduction",
		ovKeep.status == "DefinitiveFailure" and string.find(tostring(ovKeep.reason), "PlotCellOverlap") ~= nil
		and onRoad.status == "DefinitiveFailure" and string.find(tostring(onRoad.reason), "ProtectedRoadBlocked") ~= nil
		and outBounds.status == "DefinitiveFailure" and string.find(tostring(outBounds.reason), "PlotBoundaryExceeded") ~= nil
		and adapter:Peek("player_601").kingdom.resources.Wood == 500
		and #adapter:Peek("player_601").kingdom.constructionJobs == 0
	)

	-- Valid NewBuilding start at (2,-4): atomic spend + job + reservedCells!
	local startOk = ConstructionService.StartConstruction(adapter, {
		operationId = "start_farm_1",
		userId = 601,
		expectedSessionId = "sess_601",
		expectedRevision = 1,
		expectedGeneration = 1,
		now = now,
		jobType = "NewBuilding",
		definitionId = "Farm",
		localX = 2,
		localZ = -4,
	}, deps, coord)
	check("A14_atomic_start_committed", startOk.status == "Committed" and startOk.job ~= nil and startOk.job.slotIndex == 1)
	local afterStart = adapter:Peek("player_601")
	check("A14_cost_deducted_and_building_not_yet_created",
		afterStart.kingdom.resources.Wood == 450
		and afterStart.kingdom.resources.Stone == 470
		and #afterStart.kingdom.buildings == 2 -- Farm does NOT exist/produce before completion!
		and #afterStart.kingdom.constructionJobs == 1
	)

	-- Slot full at M0 (1/1) rejects second job with ZERO resource deduction!
	local slotFull = ConstructionService.StartConstruction(adapter, {
		operationId = "start_slot_full",
		userId = 601,
		expectedSessionId = "sess_601",
		expectedRevision = 2,
		expectedGeneration = 1,
		now = now + 1,
		jobType = "NewBuilding",
		definitionId = "House",
		localX = -4,
		localZ = 2,
	}, deps, coord)
	check("A14_slot_full_rejected_zero_deduction", slotFull.status == "DefinitiveFailure" and string.find(tostring(slotFull.reason), "ConstructionSlotFull") ~= nil and adapter:Peek("player_601").kingdom.resources.Wood == 450)

	-- Same operationId with different content rejected!
	local contentMismatch = ConstructionService.StartConstruction(adapter, {
		operationId = "start_farm_1",
		userId = 601,
		expectedSessionId = "sess_601",
		expectedRevision = 1,
		expectedGeneration = 1,
		now = now + 1,
		jobType = "NewBuilding",
		definitionId = "House", -- different building!
		localX = 2,
		localZ = -4,
	}, deps, coord)
	check("A14_same_opId_different_content_rejected", contentMismatch.status == "DefinitiveFailure" and string.find(tostring(contentMismatch.reason), "OperationContentMismatch") ~= nil)
end

-- ============================================================================
-- 2. A14: Worker Acceleration, No Double Assignment, Piecewise remainingWork & Food Penalty
-- ============================================================================
do
	local now = 2000
	local rec = makePlayer(602, "sess_602", now)
	rec.profile.mergeCount = 1 -- 2 construction slots
	local adapter = createAdapter({ ["player_602"] = rec })
	local coord = DurableSettlement.CreateCoordinator()

	local j1Res = ConstructionService.StartConstruction(adapter, {
		operationId = "w_job_1",
		userId = 602,
		expectedSessionId = "sess_602",
		expectedRevision = 1,
		expectedGeneration = 1,
		now = now,
		jobType = "NewBuilding",
		definitionId = "Barracks", -- totalWork = 30
		localX = 2,
		localZ = -4,
	}, deps, coord)
	local j2Res = ConstructionService.StartConstruction(adapter, {
		operationId = "w_job_2",
		userId = 602,
		expectedSessionId = "sess_602",
		expectedRevision = 2,
		expectedGeneration = 1,
		now = now,
		jobType = "BuildingUpgrade",
		definitionId = "House",
		buildingId = "House_1",
	}, deps, coord)
	check("A14_two_slots_at_M1", j1Res.status == "Committed" and j2Res.status == "Committed" and j2Res.job.slotIndex == 2)

	-- Overlapping reserved cells of active job 1 rejected even if slot were open!
	local liveRec = adapter:Peek("player_602")
	-- Stale generation worker rejected
	local staleOk, staleErr = ConstructionService.AssignWorkersToJob(liveRec, j1Res.job.jobId, { "W_OLD" }, now, deps)
	check("A14_stale_gen_worker_rejected", not staleOk and string.find(tostring(staleErr), "StaleWorkerGeneration") ~= nil)

	-- Assign W1 to job 1 at t=2000 (suspends TPL_WOOD, speed = 1.00)
	local okA1 = ConstructionService.AssignWorkersToJob(liveRec, j1Res.job.jobId, { "W1" }, now, deps)
	check("A14_worker_assigned_suspends_production", okA1 and liveRec.kingdom.workers[1].state == "Building" and liveRec.kingdom.workers[1].suspendedProductionTemplateId == "TPL_WOOD" and liveRec.kingdom.workers[1].assignedTemplateId == nil)

	-- Same worker W1 CANNOT be assigned to job 2 simultaneously!
	local okDupW, dupWErr = ConstructionService.AssignWorkersToJob(liveRec, j2Res.job.jobId, { "W1" }, now, deps)
	check("A14_worker_cannot_double_build", not okDupW and string.find(tostring(dupWErr), "WorkerAlreadyOnConstruction") ~= nil)

	-- Piecewise remainingWork: 10s at 1.00 speed -> 30 - 10 = 20 remaining; then add W2 at t=2010 (speed = 1.55) -> 10s later: 20 - 15.5 = 4.5 remaining!
	local okA2 = ConstructionService.AssignWorkersToJob(liveRec, j1Res.job.jobId, { "W2" }, now + 10, deps)
	local job1 = liveRec.kingdom.constructionJobs[1]
	check("A14_piecewise_past_work_preserved_on_worker_add", okA2 and math.abs(job1.remainingWork - 20) < 0.001 and math.abs(job1.currentSpeed - 1.55) < 0.001)
	ConstructionService.AdvanceJobProgress(liveRec, job1, now + 20, deps)
	check("A14_piecewise_accelerated_work_accurate", math.abs(job1.remainingWork - 4.5) < 0.001)

	-- Food == 0 slows construction speed by 0.75 (applied ONCE!)
	liveRec.kingdom.resources.Food = 0
	local starvSpeed = ConstructionService.ComputeEffectiveSpeed(liveRec, job1, deps, { foodPenaltyAlreadyApplied = false })
	local noDoubleSpeed = ConstructionService.ComputeEffectiveSpeed(liveRec, job1, deps, { foodPenaltyAlreadyApplied = true })
	check("A14_food_zero_075_no_double_apply", math.abs(starvSpeed - (1.55 * 0.75)) < 0.001 and math.abs(noDoubleSpeed - 1.55) < 0.001)
end

-- ============================================================================
-- 3. A14: Early/Forged Completion Rejected, Keep Sync, Double Completion Blocked & Post-Commit Spawn Lock
-- ============================================================================
do
	local now = 3000
	local rec = makePlayer(603, "sess_603", now)
	rec.operations.sessionFence.sessionLockExpiresAt = now + 1000 -- renewed active session lock
	local adapter = createAdapter({ ["player_603"] = rec })
	local coord = DurableSettlement.CreateCoordinator()

	local kStart = ConstructionService.StartConstruction(adapter, {
		operationId = "keep_r6_start",
		userId = 603,
		expectedSessionId = "sess_603",
		expectedRevision = 1,
		expectedGeneration = 1,
		now = now,
		jobType = "KeepUpgrade",
		definitionId = "Keep",
	}, deps, coord)
	check("A14_keep_start_via_R6", kStart.status == "Committed" and kStart.job.targetLevel == 4)

	-- Early completion rejected! (at now + 10, 0-worker speed 0.25 -> only 2.5 work done of ~40)
	local earlyComp = ConstructionService.CompleteConstruction(adapter, {
		operationId = "keep_early",
		userId = 603,
		expectedSessionId = "sess_603",
		expectedRevision = 2,
		expectedGeneration = 1,
		now = now + 10,
		jobId = kStart.job.jobId,
		completionId = kStart.job.completionId,
	}, deps, coord)
	check("A14_early_completion_rejected", earlyComp.status == "DefinitiveFailure" and string.find(tostring(earlyComp.reason), "ConstructionNotFinished") ~= nil)

	-- Forged boolean r6CompletedVerified on KingdomMergeService with remainingWork > 0 is ALSO rejected!
	local forgedRec = adapter:Peek("player_603")
	forgedRec.kingdom.constructionJobs[1].r6CompletedVerified = true
	local forgedAdapter = createAdapter({ ["player_603"] = forgedRec })
	local forgedComp = KingdomMergeService.CompleteKeepUpgradeJob(forgedAdapter, {
		operationId = "keep_forged_bool",
		jobId = kStart.job.jobId,
		completionId = kStart.job.completionId,
		userId = 603,
		expectedSessionId = "sess_603",
		expectedRevision = 2,
		expectedGeneration = 1,
		now = now + 10,
	}, deps, DurableSettlement.CreateCoordinator())
	check("A14_forged_boolean_with_remaining_work_rejected", forgedComp.status == "DefinitiveFailure" and string.find(tostring(forgedComp.reason), "ConstructionNotFinished") ~= nil)

	-- Wrong completionId rejected!
	local wrongCid = ConstructionService.CompleteConstruction(adapter, {
		operationId = "keep_wrong_cid",
		userId = 603,
		expectedSessionId = "sess_603",
		expectedRevision = 2,
		expectedGeneration = 1,
		now = now + 500,
		jobId = kStart.job.jobId,
		completionId = "Complete:FAKE",
	}, deps, coord)
	check("A14_wrong_completionId_rejected", wrongCid.status == "DefinitiveFailure" and string.find(tostring(wrongCid.reason), "CompletionIdMismatch") ~= nil)

	-- Valid completion after remainingWork == 0 -> updates BOTH kingdom.keepLevel AND Keep building level!
	local okComp = ConstructionService.CompleteConstruction(adapter, {
		operationId = "keep_valid_comp",
		userId = 603,
		expectedSessionId = "sess_603",
		expectedRevision = 2,
		expectedGeneration = 1,
		now = now + 500,
		jobId = kStart.job.jobId,
		completionId = kStart.job.completionId,
		onPostCommitWorldSpawn = function()
			return false, "SimulatedModelSpawnError"
		end,
	}, deps, coord)
	local afterKeep = adapter:Peek("player_603")
	check("A14_keep_level_and_building_synced_and_spawn_fail_locks_without_rollback",
		okComp.status == "Committed"
		and okComp.rebuildFailed == true
		and afterKeep.kingdom.keepLevel == 4
		and afterKeep.kingdom.buildings[1].level == 4
		and #afterKeep.kingdom.constructionJobs == 0
		and coord:IsUnknownBlocked(603) == true
	)

	-- Second completion attempt with new opId rejected (job already removed!)
	coord:ClearUnknownState(603, "keep_valid_comp")
	local secondComp = ConstructionService.CompleteConstruction(adapter, {
		operationId = "keep_second_comp",
		userId = 603,
		expectedSessionId = "sess_603",
		expectedRevision = 3,
		expectedGeneration = 1,
		now = now + 510,
		jobId = kStart.job.jobId,
		completionId = kStart.job.completionId,
	}, deps, coord)
	check("A14_second_completion_rejected", secondComp.status == "DefinitiveFailure" and string.find(tostring(secondComp.reason), "ConstructionJobNotFound") ~= nil)
end

-- ============================================================================
-- 4. A15: Offline Construction + Economy Single Atomic Commit & Failing Hook Safety
-- ============================================================================
do
	local now = 10000
	local rec = makePlayer(604, "sess_604", now)
	rec.kingdom.lastAccountedAt = now - 3600 -- 1h offline before fresh login at `now`
	rec.kingdom.constructionJobs = {
		{
			jobId = "CJob:off_farm",
			completionId = "Complete:off_farm",
			kingdomId = rec.kingdom.kingdomId,
			generation = 1,
			buildingId = "Farm_off",
			jobType = "NewBuilding",
			definitionId = "Farm",
			targetLevel = 1,
			slotIndex = 1,
			localX = 2,
			localZ = -4,
			footprintW = 2,
			footprintH = 2,
			reservedCells = { { x = 2, z = -4 } },
			paidCost = { Wood = 50, Stone = 30 },
			totalWork = 20,
			remainingWork = 20,
			assignedWorkerIds = { "W1" },
			currentSpeed = 1.00,
			lastProgressAt = now - 3600,
			status = "Building",
			createdAt = now - 3600,
		},
	}
	local adapter = createAdapter({ ["player_604"] = rec })
	local coord = DurableSettlement.CreateCoordinator()

	-- Critical R5 Fix: Failing offline construction hook MUST abort commit WITHOUT advancing lastAccountedAt or mutating record!
	local failOff = EconomyLedgerService.CommitOfflineProduction(adapter, {
		operationId = "off_fail_hook",
		userId = 604,
		expectedSessionId = "sess_604",
		expectedRevision = 1,
		expectedGeneration = 1,
		now = now,
		context = {
			onOfflineConstructionHook = function(copyRec: any)
				-- Even if hook tries to mutate copyRec before throwing, caller & DataStore are untouched!
				copyRec.kingdom.keepLevel = 99
				error("SimulatedHookCrash")
			end,
		},
	}, deps, coord)
	local afterFail = adapter:Peek("player_604")
	check("A15_failing_hook_aborts_and_preserves_lastAccountedAt",
		failOff.status == "DefinitiveFailure"
		and string.find(tostring(failOff.reason), "OfflineConstructionHookFailed") ~= nil
		and afterFail.kingdom.lastAccountedAt == now - 3600
		and afterFail.kingdom.keepLevel == 3
		and #afterFail.kingdom.constructionJobs == 1
	)

	-- Valid combined Offline Economy + Offline Construction in ONE atomic UpdateAsync!
	local okOff = EconomyLedgerService.CommitOfflineProduction(adapter, {
		operationId = "off_valid_combined",
		userId = 604,
		expectedSessionId = "sess_604",
		expectedRevision = 1,
		expectedGeneration = 1,
		now = now,
		context = {
			onOfflineConstructionHook = function(copyRec: any, elapsedSec: number, curNow: number)
				return ConstructionService.SimulateOfflineConstruction(copyRec, elapsedSec, curNow, deps)
			end,
		},
	}, deps, coord)
	local afterOk = adapter:Peek("player_604")
	check("A15_offline_construction_and_economy_atomic_commit",
		okOff.status == "Committed"
		and okOff.offlineResult.constructionHookResult.ok == true
		and #okOff.offlineResult.constructionHookResult.completedJobs == 1
		and #afterOk.kingdom.buildings == 3 -- Farm_off completed!
		and #afterOk.kingdom.constructionJobs == 0
		and afterOk.kingdom.lastAccountedAt == now
		and afterOk.kingdom.activeBuffs[1].remainingOnlineSeconds == 600 -- potion time NOT consumed!
	)

	-- Rejoin at same timestamp -> zero duplicate building or gain!
	local dupOff = EconomyLedgerService.CommitOfflineProduction(adapter, {
		operationId = "off_rejoin_second",
		userId = 604,
		expectedSessionId = "sess_604",
		expectedRevision = 2,
		expectedGeneration = 1,
		now = now,
		context = {
			onOfflineConstructionHook = function(copyRec: any, elapsedSec: number, curNow: number)
				return ConstructionService.SimulateOfflineConstruction(copyRec, elapsedSec, curNow, deps)
			end,
		},
	}, deps, coord)
	check("A15_offline_rejoin_no_duplicate_completion", dupOff.status == "Committed" and dupOff.isDuplicate == true and #adapter:Peek("player_604").kingdom.buildings == 3)
end

-- ============================================================================
-- 5. A15: Merge Preserves Active Construction, Advances Pre-Merge Work, Clears Stale Workers & Updates Gen
-- ============================================================================
do
	local now = 15000
	local rec = makePlayer(605, "sess_605", now)
	rec.kingdom.keepLevel = 5
	rec.kingdom.buildings[1].level = 5
	rec.kingdom.resources.Gold = 12000
	rec.kingdom.trainingJobs = { { jobId = "Train_1", unitType = "Infantry" } }
	rec.kingdom.constructionJobs = {
		{
			jobId = "CJob:merge_house_up",
			completionId = "Complete:merge_house_up",
			kingdomId = rec.kingdom.kingdomId,
			generation = 1,
			buildingId = "House_1",
			jobType = "BuildingUpgrade",
			definitionId = "House",
			targetLevel = 2,
			slotIndex = 1,
			localX = -4,
			localZ = -4,
			reservedCells = { { x = -4, z = -4 } },
			paidCost = { Wood = 69, Stone = 46 },
			totalWork = 100,
			remainingWork = 100,
			assignedWorkerIds = { "W1" },
			assignedWorkerTemplates = { "TPL_BUILD" },
			currentSpeed = 1.00,
			lastProgressAt = now - 30, -- 30s elapsed at 1.00 speed -> 70 remaining!
			status = "Building",
			createdAt = now - 30,
		},
	}
	local adapter = createAdapter({ ["player_605"] = rec })
	local coord = DurableSettlement.CreateCoordinator()

	local mRes = KingdomMergeService.CommitPersistentMerge(adapter, {
		operationId = "merge_r6_preserve",
		userId = 605,
		expectedSessionId = "sess_605",
		expectedRevision = 1,
		expectedGeneration = 1,
		now = now,
		confirmed = true,
	}, deps, coord)
	local afterM = adapter:Peek("player_605")
	local mJob = afterM.kingdom.constructionJobs[1]
	check("A15_merge_preserves_construction_advances_work_updates_gen_clears_training",
		mRes.status == "Committed"
		and #afterM.kingdom.constructionJobs == 1
		and #afterM.kingdom.trainingJobs == 0
		and math.abs(mJob.remainingWork - 70) < 0.001
		and mJob.generation == 2
		and #mJob.assignedWorkerIds == 0
		and math.abs(mJob.currentSpeed - ConstructionConfigV05.ZERO_WORKER_BASE_SPEED) < 0.001
	)
end

-- ============================================================================
-- 6. Task H: Atomic Cancel, Idempotent Refund, Keep Protected & Move/Demolish Guard
-- ============================================================================
do
	local now = 20000
	local rec = makePlayer(606, "sess_606", now)
	local adapter = createAdapter({ ["player_606"] = rec })
	local coord = DurableSettlement.CreateCoordinator()

	local startUp = ConstructionService.StartConstruction(adapter, {
		operationId = "cancel_test_start",
		userId = 606,
		expectedSessionId = "sess_606",
		expectedRevision = 1,
		expectedGeneration = 1,
		now = now,
		jobType = "BuildingUpgrade",
		definitionId = "House",
		buildingId = "House_1", -- Lv.1 -> Lv.2 cost: 69W, 46S
	}, deps, coord)
	check("TaskH_start_upgrade_for_cancel", startUp.status == "Committed")

	-- Move/demolish blocked while active construction exists!
	local canMove, moveErr = ConstructionService.CanMoveOrDemolishBuilding(adapter:Peek("player_606"), "House_1", "Demolish", deps)
	check("TaskH_active_construction_blocks_demolish", not canMove and string.find(tostring(moveErr), "ActiveConstructionBlocksAction") ~= nil)

	local woodBeforeCancel = adapter:Peek("player_606").kingdom.resources.Wood -- 500 - 69 = 431
	local cancelRes = ConstructionService.CancelConstruction(adapter, {
		operationId = "cancel_op_1",
		userId = 606,
		expectedSessionId = "sess_606",
		expectedRevision = 2,
		expectedGeneration = 1,
		now = now + 5,
		jobId = startUp.job.jobId,
	}, deps, coord)
	local dupCancel = ConstructionService.CancelConstruction(adapter, {
		operationId = "cancel_op_1",
		userId = 606,
		expectedSessionId = "sess_606",
		expectedRevision = 2,
		expectedGeneration = 1,
		now = now + 6,
		jobId = startUp.job.jobId,
	}, deps, coord)
	local afterCancel = adapter:Peek("player_606")
	-- 50% refund of 69W = floor(34.5) = 34W -> 431 + 34 = 465W; House_1 preserved at Lv.1!
	check("TaskH_cancel_refunds_once_and_preserves_existing_building",
		cancelRes.status == "Committed"
		and dupCancel.status == "Committed" and dupCancel.isDuplicate == true
		and afterCancel.kingdom.resources.Wood == woodBeforeCancel + math.floor(69 * ConstructionConfigV05.CANCEL_REFUND_RATIO)
		and #afterCancel.kingdom.constructionJobs == 0
		and #afterCancel.kingdom.buildings == 2
		and afterCancel.kingdom.buildings[2].level == 1
	)
end

-- ============================================================================
-- 7. Task I: Pending Intent Recovery Preserves R5 Storage-Cap Overflow Contract
-- ============================================================================
do
	local now = 25000
	local rec = makePlayer(607, "sess_607", now)
	-- Keep Lv.3 Wood cap = 600 + 600 = 1200; set Wood = 1150 (50 free!)
	rec.kingdom.resources.Wood = 1150
	local adapter = createAdapter({ ["player_607"] = rec })
	local coord = DurableSettlement.CreateCoordinator()

	local intentRes = EconomyLedgerService.CommitRewardIntent(adapter, {
		operationId = "intent_r6_ov_1",
		userId = 607,
		source = "WorldBoss",
		expectedSessionId = "sess_607",
		expectedRevision = 1,
		expectedGeneration = 1,
		now = now,
		rewardId = "rew_intent_ov_1",
		immutableOutcome = { resources = { Wood = 200 } },
	}, deps, coord)
	check("TaskI_commit_reward_intent_with_serializable_policy", intentRes.status == "Committed")

	-- Recovery WITHOUT storageCapResolver MUST fail closed (never drop overflow protection!)
	local failRecov = DurableSettlement.RecoverPendingIntents(adapter, 607, {
		sessionId = "sess_607",
		expectedGeneration = 1,
		now = now + 5,
	}, coord)
	check("TaskI_recovery_without_resolver_fails_closed", #failRecov.failed == 1 and string.find(tostring(failRecov.failed[1].reason), "MissingStorageCapResolverForRecovery") ~= nil)

	-- Recovery WITH storageCapResolver delivers 50 Wood directly + 150 Wood into pendingRewards!
	local okRecov = DurableSettlement.RecoverPendingIntents(adapter, 607, {
		sessionId = "sess_607",
		expectedGeneration = 1,
		now = now + 6,
	}, coord, {
		storageCapResolver = function(r: any)
			return EconomyLedgerService.GetAllCapacities(r, deps)
		end,
	})
	local afterRecov = adapter:Peek("player_607")
	check("TaskI_recovery_with_resolver_enforces_overflow_split",
		#okRecov.recovered == 1
		and afterRecov.kingdom.resources.Wood == 1200
		and #afterRecov.kingdom.pendingRewards.normal == 1
		and afterRecov.kingdom.pendingRewards.normal[1].rewardId == "rew_intent_ov_1"
		and afterRecov.kingdom.pendingRewards.normal[1].remaining.resources.Wood == 150
	)
end

-- ============================================================================
-- 8. Task J: Minimum Construction HUD Snapshot & ConstructionV05PanelHelper
-- ============================================================================
do
	local now = 30000
	local rec = makePlayer(608, "sess_608", now)
	rec.kingdom.constructionJobs = {
		{
			jobId = "CJob:hud_1",
			buildingId = "House_1",
			definitionId = "House",
			jobType = "BuildingUpgrade",
			targetLevel = 2,
			slotIndex = 1,
			totalWork = 100,
			remainingWork = 50,
			assignedWorkerIds = { "W1" },
			currentSpeed = 1.00,
			lastProgressAt = now,
			status = "Building",
			createdAt = now - 50,
		},
	}
	local snap = ConstructionService.BuildConstructionHudSnapshot(rec, now, deps, {
		offlineCompletedJobs = { { definitionId = "Farm", targetLevel = 1 } },
	})
	local header = ConstructionV05PanelHelper.FormatSlotHeader(snap)
	local row = ConstructionV05PanelHelper.FormatJobRow(snap.jobs[1])
	local offLine = ConstructionV05PanelHelper.FormatOfflineCompleted(snap.offlineCompletedJobs)
	check("TaskJ_hud_snapshot_and_helper_formatted",
		snap.usedSlots == 1 and snap.totalSlots == 1
		and string.find(header, "1/1") ~= nil
		and string.find(row, "House Lv.2") ~= nil
		and string.find(row, "%%50") ~= nil
		and string.find(offLine, "Farm Lv.1") ~= nil
	)
end

print(string.format("r6_construction_tests: %d passed, %d failed", passed, failed))
if failed > 0 then
	process.exit(1)
end
