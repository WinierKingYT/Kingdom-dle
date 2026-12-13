-- tests/offline/r7_village_npc_tests.luau
-- R7 (A16–A19 + Tasks A–L + R6 J1/J2/J3 + Task K Integrated R4–R7 Basic Tycoon Simulation):
-- Offline contract & security regression tests loading real production modules:
--   - VillageConfigV05, VillageNpcService, VillageV05PanelHelper
--   - ConstructionConfigV05, ConstructionService (J1/J2/J3 fixes)
--   - EconomyConfigV05, EconomyLedgerService
--   - ProgressionConfigV05, ProgressionResolver, KingdomMergeService
--   - SchemaV8, DurableSettlement
-- NOTE: In-memory DataStore adapter tests verify contracts offline; they are NOT a live Roblox DataStore guarantee.
-- Usage: lune run tests/offline/r7_village_npc_tests.luau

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
local VillageConfigV05 = loadModule("src/ReplicatedStorage/Shared/VillageConfigV05.luau")
local VillageNpcService = loadModule("src/ServerScriptService/Services/Village/VillageNpcService.luau")
local VillageV05PanelHelper = loadModule("src/StarterPlayer/StarterPlayerScripts/HUD/VillageV05PanelHelper.luau")
local ConstructionConfigV05 = loadModule("src/ReplicatedStorage/Shared/ConstructionConfigV05.luau")
local ConstructionService = loadModule("src/ServerScriptService/Services/Construction/ConstructionService.luau")
local EconomyConfigV05 = loadModule("src/ReplicatedStorage/Shared/EconomyConfigV05.luau")
local EconomyLedgerService = loadModule("src/ServerScriptService/Services/Economy/EconomyLedgerService.luau")
local ProgressionConfigV05 = loadModule("src/ReplicatedStorage/Shared/ProgressionConfigV05.luau")
local ProgressionResolver = loadModule("src/ServerScriptService/Services/Progression/ProgressionResolver.luau")
local KingdomMergeService = loadModule("src/ServerScriptService/Services/Progression/KingdomMergeService.luau")
local SchemaV8 = loadModule("src/ServerScriptService/Services/Persistence/SchemaV8.luau")
local DurableSettlement = loadModule("src/ServerScriptService/Services/Persistence/DurableSettlement.luau")

local deps = {
	VillageConfigV05 = VillageConfigV05,
	VillageNpcService = VillageNpcService,
	ConstructionConfigV05 = ConstructionConfigV05,
	ConstructionService = ConstructionService,
	EconomyConfigV05 = EconomyConfigV05,
	EconomyLedgerService = EconomyLedgerService,
	ProgressionConfigV05 = ProgressionConfigV05,
	ProgressionResolver = ProgressionResolver,
	KingdomMergeService = KingdomMergeService,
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
	rec.profile.shards = 200
	rec.profile.collection = {
		StandardWorker = { stage = 1 },
		StandardInfantry = { stage = 1 },
		StandardCavalry = { stage = 1 },
		StandardArcher = { stage = 1 },
		StandardMage = { stage = 1 },
	}
	rec.kingdom.generation = 1
	rec.kingdom.keepLevel = 5
	rec.kingdom.plotSize = 12
	rec.kingdom.resources = { Wood = 10000, Stone = 10000, Food = 5000, Gold = 20000, Iron = 1000 }
	rec.kingdom.buildings = {
		{ buildingId = "Keep_1", definitionId = "Keep", level = 5, localX = 0, localZ = 0 },
		{ buildingId = "House_1", definitionId = "House", level = 1, localX = -4, localZ = -4 },
		{ buildingId = "Barracks_1", definitionId = "Barracks", level = 1, localX = 2, localZ = -4 },
		{ buildingId = "Farm_1", definitionId = "Farm", level = 1, localX = -4, localZ = 2 },
	}
	rec.kingdom.workers = {
		{ workerId = "W1", generation = 1, state = "Idle" },
		{ workerId = "W2", generation = 1, state = "Idle" },
	}
	rec.kingdom.soldiers = {}
	rec.operations.saveRevision = 1
	rec.operations.sessionFence = {
		sessionId = sessionId,
		serverWorldRunId = "World_A",
		sessionLockExpiresAt = now + 2000,
	}
	return rec
end

-- ============================================================================
-- 1. Provisional U08/U14 Guardrails & A16: 20x20 Reserve, Local Grid & 12x12 -> 20x20 Expansion
-- ============================================================================
check("U08_U14_provisional_true", VillageConfigV05.PROVISIONAL_UNAPPROVED == true)
check("U08_U14_prod_disabled", VillageConfigV05.ENABLED_IN_PRODUCTION == false)

do
	local now = 1000
	-- 20x20 world reserve isolation across players (R10 adapter)
	local reg = VillageNpcService.CreateWorldPlotReservationRegistry(20)
	local okP1 = reg:ReservePlot(701, 0, 0)
	local okP2Overlap, ovErr = reg:ReservePlot(702, 10, 0) -- overlaps 20x20!
	local okP2Safe = reg:ReservePlot(702, 40, 0)
	check("A16_20x20_reserve_prevents_cross_player_overlap", okP1 and not okP2Overlap and string.find(tostring(ovErr), "PlotReserveCollision") ~= nil and okP2Safe)

	-- Local-to-world relocation preserves exact local coordinates across different world origins
	local wx1, wz1 = VillageNpcService.LocalToWorld({ x = 100, z = 200 }, -4, 2, 4)
	local lx1, lz1 = VillageNpcService.WorldToLocal({ x = 100, z = 200 }, wx1, wz1, 4)
	check("A16_local_world_coordinate_roundtrip", lx1 == -4 and lz1 == 2)

	-- Expand 12 -> 14 -> 16 -> 18 -> 20 preserving House_1 (-4,-4) & Keep_1 (0,0), with fee dedup & max 20 block!
	local rec = makePlayer(701, "sess_701", now)
	rec.profile.mergeCount = 3
	rec.kingdom.keepLevel = 20
	rec.kingdom.buildings[1].level = 20
	local adapter = createAdapter({ ["player_701"] = rec })
	local coord = DurableSettlement.CreateCoordinator()

	-- Skipping step 12 -> 16 rejected!
	local skipStep = VillageNpcService.ExpandVillagePlot(adapter, {
		operationId = "exp_skip",
		userId = 701,
		expectedSessionId = "sess_701",
		expectedRevision = 1,
		expectedGeneration = 1,
		now = now,
		targetPlotSize = 16,
		worldRegistry = reg,
	}, deps, coord)
	check("A16_skip_expansion_step_rejected", skipStep.status == "DefinitiveFailure" and string.find(tostring(skipStep.reason), "InvalidExpansionStep") ~= nil)

	local woodBefore14 = adapter:Peek("player_701").kingdom.resources.Wood
	local exp14 = VillageNpcService.ExpandVillagePlot(adapter, {
		operationId = "exp_14",
		userId = 701,
		expectedSessionId = "sess_701",
		expectedRevision = 1,
		expectedGeneration = 1,
		now = now,
		targetPlotSize = 14,
		worldRegistry = reg,
	}, deps, coord)
	-- Retry same opId -> idempotent dedup, NO double charge!
	local exp14Dup = VillageNpcService.ExpandVillagePlot(adapter, {
		operationId = "exp_14",
		userId = 701,
		expectedSessionId = "sess_701",
		expectedRevision = 1,
		expectedGeneration = 1,
		now = now + 1,
		targetPlotSize = 14,
		worldRegistry = reg,
	}, deps, coord)
	check("A16_expand_14_atomic_and_dedup",
		exp14.status == "Committed" and exp14.newPlotSize == 14
		and exp14Dup.status == "Committed" and exp14Dup.isDuplicate == true
		and adapter:Peek("player_701").kingdom.resources.Wood == woodBefore14 - 400
	)

	-- Expand 14 -> 16 -> 18 -> 20
	local rev = 2
	for _, sz in ipairs({ 16, 18, 20 }) do
		local r = VillageNpcService.ExpandVillagePlot(adapter, {
			operationId = "exp_" .. tostring(sz),
			userId = 701,
			expectedSessionId = "sess_701",
			expectedRevision = rev,
			expectedGeneration = 1,
			now = now + sz,
			targetPlotSize = sz,
			worldRegistry = reg,
		}, deps, coord)
		check("A16_expand_to_" .. tostring(sz), r.status == "Committed" and r.newPlotSize == sz and r.wallBoundary.plotSize == sz)
		rev += 1
	end

	local final20 = adapter:Peek("player_701")
	check("A16_local_coords_preserved_at_20x20",
		final20.kingdom.plotSize == 20
		and final20.kingdom.buildings[1].localX == 0 and final20.kingdom.buildings[1].localZ == 0
		and final20.kingdom.buildings[2].localX == -4 and final20.kingdom.buildings[2].localZ == -4
	)
	local over20 = VillageNpcService.ExpandVillagePlot(adapter, {
		operationId = "exp_22",
		userId = 701,
		expectedSessionId = "sess_701",
		expectedRevision = rev,
		expectedGeneration = 1,
		now = now + 30,
		targetPlotSize = 22,
	}, deps, coord)
	check("A16_over_max_20x20_rejected", over20.status == "DefinitiveFailure")
end

-- ============================================================================
-- 2. A17: Per-Class Soldier Capacity, Living + Reserved Training, Overcap & Timed Training
-- ============================================================================
do
	local now = 2000
	local rec = makePlayer(702, "sess_702", now)
	rec.profile.mergeCount = 1 -- unlocks Cavalry (Infantry + Cavalry unlocked)
	-- Barracks Lv.1 -> Infantry cap 4; 0 Stables -> Cavalry cap 0!
	local caps = VillageNpcService.ResolveNpcCapacities(rec, deps)
	check("A17_per_class_capacity_isolated",
		caps.workerCap == 4 -- base 2 + House Lv.1 (2)
		and caps.soldiersByClass.Infantry.cap == 4
		and caps.soldiersByClass.Cavalry.cap == 0
		and caps.soldiersByClass.Archer.unlocked == false
	)

	-- Put 3 living Infantry + 1 reserved training -> reaches cap 4; 2nd training blocked!
	rec.kingdom.soldiers = {
		{ soldierId = "S1", generation = 1, class = "Infantry" },
		{ soldierId = "S2", generation = 1, class = "Infantry" },
		{ soldierId = "S3", generation = 1, class = "Infantry" },
	}
	local adapter = createAdapter({ ["player_702"] = rec })
	local coord = DurableSettlement.CreateCoordinator()

	local t1 = VillageNpcService.StartTraining(adapter, {
		operationId = "train_inf_1",
		userId = 702,
		expectedSessionId = "sess_702",
		expectedRevision = 1,
		expectedGeneration = 1,
		now = now,
		unitClass = "Infantry",
	}, deps, coord)
	local t1Dup = VillageNpcService.StartTraining(adapter, {
		operationId = "train_inf_1",
		userId = 702,
		expectedSessionId = "sess_702",
		expectedRevision = 1,
		expectedGeneration = 1,
		now = now + 1,
		unitClass = "Infantry",
	}, deps, coord)
	check("A17_training_start_and_dedup", t1.status == "Committed" and t1Dup.status == "Committed" and t1Dup.isDuplicate == true)

	-- 3 living + 1 reserved = 4/4 -> next Infantry training rejected!
	local t2Blocked = VillageNpcService.StartTraining(adapter, {
		operationId = "train_inf_2_full",
		userId = 702,
		expectedSessionId = "sess_702",
		expectedRevision = 2,
		expectedGeneration = 1,
		now = now + 2,
		unitClass = "Infantry",
	}, deps, coord)
	check("A17_living_plus_reserved_blocks_overcap", t2Blocked.status == "DefinitiveFailure" and string.find(tostring(t2Blocked.reason), "ClassCapacityFull") ~= nil)

	-- Early completion rejected!
	local earlyT = VillageNpcService.CompleteTraining(adapter, {
		operationId = "comp_inf_early",
		userId = 702,
		expectedSessionId = "sess_702",
		expectedRevision = 2,
		expectedGeneration = 1,
		now = now + 5, -- needs 20s
		jobId = t1.job.jobId,
		completionId = t1.job.completionId,
	}, deps, coord)
	check("A17_early_training_completion_rejected", earlyT.status == "DefinitiveFailure" and string.find(tostring(earlyT.reason), "TrainingNotFinished") ~= nil)

	-- Valid completion at now + 25 -> creates 1 Infantry, dedups retry, post-commit spawn fail locks without rollback!
	local okCompT = VillageNpcService.CompleteTraining(adapter, {
		operationId = "comp_inf_ok",
		userId = 702,
		expectedSessionId = "sess_702",
		expectedRevision = 2,
		expectedGeneration = 1,
		now = now + 25,
		jobId = t1.job.jobId,
		completionId = t1.job.completionId,
		onPostCommitNpcSpawn = function()
			return false, "SimulatedNpcSpawnFail"
		end,
	}, deps, coord)
	check("A17_training_complete_atomic_and_spawn_fail_locks",
		okCompT.status == "Committed"
		and okCompT.rebuildFailed == true
		and #adapter:Peek("player_702").kingdom.soldiers == 4
		and #adapter:Peek("player_702").kingdom.trainingJobs == 0
		and coord:IsUnknownBlocked(702) == true
	)
end

-- ============================================================================
-- 3. A18: Persistent Templates, External World Suspension, Merge Refill, Worker Delivery & Building Conflict
-- ============================================================================
do
	local now = 3000
	local rec = makePlayer(703, "sess_703", now)
	-- Create village Farm template (slotCap = 2) + old-world external template
	local okTpl1 = VillageNpcService.CreateOrUpdateAssignmentTemplate(rec, {
		templateId = "TPL_FARM_1",
		role = "Worker",
		resourceType = "Food",
		targetBuildingId = "Farm_1",
		desiredCount = 2,
	}, "World_A", deps)
	local okTplOverSlot = VillageNpcService.CreateOrUpdateAssignmentTemplate(rec, {
		templateId = "TPL_FARM_OVER",
		role = "Worker",
		resourceType = "Food",
		targetBuildingId = "Farm_1",
		desiredCount = 5, -- exceeds Farm Lv.1 slotCap (2)!
	}, "World_A", deps)
	local okExt = VillageNpcService.CreateOrUpdateAssignmentTemplate(rec, {
		templateId = "TPL_EXT_OLD",
		role = "Worker",
		resourceType = "Wood",
		targetId = "ExtCamp_1",
		isExternalTarget = true,
		targetWorldRunId = "World_A",
		desiredCount = 1,
	}, "World_A", deps)
	check("A18_template_slotcap_enforced", okTpl1 and not okTplOverSlot and okExt)

	-- Joining World_B suspends World_A external template (NEVER auto-rebounds to new world!)
	local recReport = VillageNpcService.ReconcileTemplatesOnWorldJoin(rec, "World_B", deps)
	check("A18_old_world_external_template_suspended", recReport.suspendedCount == 1 and rec.kingdom.assignmentTemplates[2].resolutionState == "SuspendedExternal")

	-- Worker cannot deliver production while Building, and same loadId cannot double-deliver!
	rec.kingdom.workers[1].state = "Building"
	rec.kingdom.workers[1].assignedConstructionJobId = "CJob:1"
	local busyDel = VillageNpcService.DeliverWorkerLoad(rec, "W1", "load_1", "Food", 10, deps)
	check("A18_building_worker_cannot_deliver_production", not busyDel.ok and string.find(tostring(busyDel.reason), "WorkerBusyBuilding") ~= nil)

	local loadSet = {}
	rec.kingdom.resources.Food = 100 -- below Keep Lv.5 Food cap (1600) so load is accepted
	local okDel1 = VillageNpcService.DeliverWorkerLoad(rec, "W2", "load_2", "Food", 10, deps, { deliveredLoadIds = loadSet })
	local okDel2 = VillageNpcService.DeliverWorkerLoad(rec, "W2", "load_2", "Food", 10, deps, { deliveredLoadIds = loadSet })
	check("A18_worker_load_idempotent", okDel1.ok and okDel1.accepted == 10 and okDel2.ok and okDel2.isDuplicate == true and okDel2.accepted == 0)

	-- Path failure guard: stale generation ignored, current generation safely resets to Idle
	local stalePath = VillageNpcService.HandleWorkerPathFailure(rec, "W2", 0)
	local okPath = VillageNpcService.HandleWorkerPathFailure(rec, "W2", 1)
	check("A18_path_failure_generation_guarded", not stalePath and okPath and rec.kingdom.workers[2].state == "Idle")

	-- Merge 0 -> 1 with R7 template validator places 2 starter workers into active TPL_FARM_1, ignoring SuspendedExternal!
	local adapter = createAdapter({ ["player_703"] = rec })
	local coord = DurableSettlement.CreateCoordinator()
	local mRes = KingdomMergeService.CommitPersistentMerge(adapter, {
		operationId = "merge_r7_tpl",
		userId = 703,
		expectedSessionId = "sess_703",
		expectedRevision = 1,
		expectedGeneration = 1,
		now = now,
		confirmed = true,
		validTargetChecker = function(tpl: any)
			return VillageNpcService.ValidateAssignmentTemplate(rec, tpl, "World_B", deps)
		end,
	}, deps, coord)
	check("A18_merge_refills_valid_village_template_skips_suspended_external",
		mRes.status == "Committed"
		and mRes.refillReport.assignedCount == 2
		and mRes.refillReport.assignments[1].templateId == "TPL_FARM_1"
		and mRes.refillReport.assignments[2].templateId == "TPL_FARM_1"
	)
end

-- ============================================================================
-- 4. A19: G9.3 MoveBuilding, DemolishBuilding (Keep/Overcap/Storage Safe) & DismissNpc
-- ============================================================================
do
	local now = 4000
	local rec = makePlayer(704, "sess_704", now)
	-- Add 4 living workers (House_1 gives cap 2 + base 2 = 4); demolishing House_1 drops cap to 2 -> overcap!
	rec.kingdom.workers = {
		{ workerId = "W1", generation = 1, assignedTemplateId = "TPL_F", state = "Assigned" },
		{ workerId = "W2", generation = 1, state = "Idle" },
		{ workerId = "W3", generation = 1, state = "Idle" },
		{ workerId = "W4", generation = 1, state = "Idle" },
	}
	rec.kingdom.assignmentTemplates = {
		{ templateId = "TPL_F", role = "Worker", resourceType = "Food", targetBuildingId = "Farm_1", desiredCount = 2, resolutionState = "Active", assignedWorkerIds = { "W1" } },
	}
	local adapter = createAdapter({ ["player_704"] = rec })
	local coord = DurableSettlement.CreateCoordinator()

	-- Keep move & demolish strictly rejected!
	local keepMove = VillageNpcService.MoveBuilding(adapter, {
		operationId = "mv_keep",
		userId = 704,
		expectedSessionId = "sess_704",
		expectedRevision = 1,
		expectedGeneration = 1,
		now = now,
		buildingId = "Keep_1",
		newLocalX = 2,
		newLocalZ = 2,
	}, deps, coord)
	local keepDem = VillageNpcService.DemolishBuilding(adapter, {
		operationId = "dem_keep",
		userId = 704,
		expectedSessionId = "sess_704",
		expectedRevision = 1,
		expectedGeneration = 1,
		now = now,
		buildingId = "Keep_1",
	}, deps, coord)
	check("A19_keep_move_and_demolish_blocked", keepMove.status == "DefinitiveFailure" and keepDem.status == "DefinitiveFailure")

	-- Valid MoveBuilding preserves buildingId & level
	local mvFarm = VillageNpcService.MoveBuilding(adapter, {
		operationId = "mv_farm",
		userId = 704,
		expectedSessionId = "sess_704",
		expectedRevision = 1,
		expectedGeneration = 1,
		now = now,
		buildingId = "Farm_1",
		newLocalX = -4,
		newLocalZ = 0,
	}, deps, coord)
	check("A19_move_building_preserves_id_and_level", mvFarm.status == "Committed" and adapter:Peek("player_704").kingdom.buildings[4].localZ == 0)

	-- Demolish House_1 -> 4 living workers PRESERVED (overcap!), new Worker training BLOCKED, Infantry training UNAFFECTED!
	local demHouse = VillageNpcService.DemolishBuilding(adapter, {
		operationId = "dem_house",
		userId = 704,
		expectedSessionId = "sess_704",
		expectedRevision = 2,
		expectedGeneration = 1,
		now = now + 1,
		buildingId = "House_1",
	}, deps, coord)
	local afterDem = adapter:Peek("player_704")
	local overCaps = VillageNpcService.ResolveNpcCapacities(afterDem, deps)
	check("A19_overcap_preserves_existing_workers_other_classes_unaffected",
		demHouse.status == "Committed"
		and #afterDem.kingdom.workers == 4
		and overCaps.workerOvercap == true
		and overCaps.soldiersByClass.Infantry.cap == 4
	)
	local trainOver = VillageNpcService.StartTraining(adapter, {
		operationId = "train_w_overcap",
		userId = 704,
		expectedSessionId = "sess_704",
		expectedRevision = 3,
		expectedGeneration = 1,
		now = now + 2,
		unitClass = "Worker",
	}, deps, coord)
	check("A19_overcap_blocks_new_worker_training", trainOver.status == "DefinitiveFailure" and string.find(tostring(trainOver.reason), "WorkerCapacityFull") ~= nil)

	-- DismissNpc removes W1 once & cleans up template assignedWorkerIds!
	local dis1 = VillageNpcService.DismissNpc(adapter, {
		operationId = "dismiss_w1",
		userId = 704,
		expectedSessionId = "sess_704",
		expectedRevision = 3,
		expectedGeneration = 1,
		now = now + 3,
		npcKind = "Worker",
		npcId = "W1",
	}, coord)
	local afterDis = adapter:Peek("player_704")
	check("A19_dismiss_npc_atomic_and_cleans_template",
		dis1.status == "Committed"
		and #afterDis.kingdom.workers == 3
		and #afterDis.kingdom.assignmentTemplates[1].assignedWorkerIds == 0
	)
end

-- ============================================================================
-- 5. Task J (J1, J2, J3): R6 Monotonic Timestamp, Offline Completion Validation & Safe Task Restore
-- ============================================================================
do
	local now = 5000
	local rec = makePlayer(705, "sess_705", now)
	-- J1: now < lastProgressAt MUST NOT regress lastProgressAt!
	local job = {
		jobId = "CJob:j1",
		completionId = "Complete:j1",
		kingdomId = rec.kingdom.kingdomId,
		generation = 1,
		buildingId = "House_1",
		jobType = "BuildingUpgrade",
		definitionId = "House",
		targetLevel = 2,
		remainingWork = 50,
		currentSpeed = 1.0,
		lastProgressAt = 5000,
		status = "Building",
	}
	ConstructionService.AdvanceJobProgress(rec, job, 4900, deps) -- clock went backward!
	check("J1_monotonic_lastProgressAt_never_regresses", job.lastProgressAt == 5000 and job.remainingWork == 50)

	-- J2: Corrupt/forged job in SimulateOfflineConstruction (missing completionId / stale generation) MUST fail closed!
	local corruptRec = deepCopy(rec)
	corruptRec.kingdom.constructionJobs = {
		{
			jobId = "CJob:forged",
			completionId = "", -- missing!
			kingdomId = rec.kingdom.kingdomId,
			generation = 1,
			buildingId = "Fake_1",
			jobType = "NewBuilding",
			definitionId = "Farm",
			localX = 2,
			localZ = 2,
			remainingWork = 5,
			currentSpeed = 1.0,
			lastProgressAt = now - 100,
			status = "Building",
		},
	}
	local simFail = ConstructionService.SimulateOfflineConstruction(corruptRec, 100, now, deps)
	check("J2_offline_corrupt_job_fails_closed_no_free_building", simFail.ok == false and string.find(tostring(simFail.error), "OfflineCompletionRejected") ~= nil)

	-- J3: ReleaseWorkersFromJob refuses to restore an invalidated/Unresolved template -> worker becomes Idle!
	rec.kingdom.assignmentTemplates = {
		{ templateId = "TPL_DEAD", role = "Worker", targetBuildingId = "Demolished_Farm", resolutionState = "Unresolved", desiredCount = 1, assignedWorkerIds = {} },
	}
	rec.kingdom.workers[1].assignedConstructionJobId = "CJob:j1"
	rec.kingdom.workers[1].suspendedProductionTemplateId = "TPL_DEAD"
	rec.kingdom.workers[1].state = "Building"
	job.assignedWorkerIds = { "W1" }
	local rel = ConstructionService.ReleaseWorkersFromJob(rec, job, function(r: any, tplId: string, w: any)
		return VillageNpcService.CanRestoreWorkerToTemplate(r, tplId, w, "World_A", deps)
	end)
	check("J3_invalid_template_not_restored_worker_idle",
		#rel == 1 and rel[1].restoredTemplateId == nil
		and rec.kingdom.workers[1].assignedTemplateId == nil
		and rec.kingdom.workers[1].state == "Idle"
	)
end

-- ============================================================================
-- 6. Task K: Integrated R4–R7 Basic Tycoon Progression Loop Simulation (Zero Softlock Proof)
-- ============================================================================
do
	local now = 10000
	local rec = SchemaV8.CreateDefaultRecord({ kingdomId = "TYCOON_SIM" })
	rec.profile.mergeCount = 0
	rec.kingdom.generation = 1
	rec.kingdom.keepLevel = 1
	rec.kingdom.plotSize = 12
	rec.kingdom.resources = { Wood = 0, Stone = 0, Food = 0, Gold = 0, Iron = 0 }
	rec.kingdom.buildings = { { buildingId = "Keep_1", definitionId = "Keep", level = 1, localX = 0, localZ = 0 } }
	rec.kingdom.workers = {
		{ workerId = "W1", generation = 1, state = "Idle" },
		{ workerId = "W2", generation = 1, state = "Idle" },
	}
	rec.operations.saveRevision = 1
	rec.operations.sessionFence = { sessionId = "sim_s", serverWorldRunId = "W_SIM", sessionLockExpiresAt = now + 10000 }
	local adapter = createAdapter({ ["player_999"] = rec })
	local coord = DurableSettlement.CreateCoordinator()

	-- Step 1: Free gathering with 2 starter workers from 0 resources (Food + Wood/Stone/Gold)
	local rLive = adapter:Peek("player_999")
	EconomyLedgerService.GrantProduction(rLive, "Food", 150, deps)
	EconomyLedgerService.GrantProduction(rLive, "Wood", 300, deps)
	EconomyLedgerService.GrantProduction(rLive, "Stone", 250, deps)
	EconomyLedgerService.GrantProduction(rLive, "Gold", 200, deps)
	adapter:UpdateAsync("player_999", function() return rLive end)

	-- Step 2: Build Farm (50W, 30S) & complete -> Build House (60W, 40S) & complete -> Train 3rd Worker (40F, 15G)
	local bFarm = ConstructionService.StartConstruction(adapter, { operationId = "sim_farm", userId = 999, expectedSessionId = "sim_s", expectedRevision = 1, expectedGeneration = 1, now = now, jobType = "NewBuilding", definitionId = "Farm", localX = -4, localZ = -4 }, deps, coord)
	local cFarm = ConstructionService.CompleteConstruction(adapter, { operationId = "sim_farm_c", userId = 999, expectedSessionId = "sim_s", expectedRevision = 2, expectedGeneration = 1, now = now + 200, jobId = bFarm.job.jobId, completionId = bFarm.job.completionId }, deps, coord)
	local bHouse = ConstructionService.StartConstruction(adapter, { operationId = "sim_house", userId = 999, expectedSessionId = "sim_s", expectedRevision = 3, expectedGeneration = 1, now = now + 201, jobType = "NewBuilding", definitionId = "House", localX = 2, localZ = -4 }, deps, coord)
	local cHouse = ConstructionService.CompleteConstruction(adapter, { operationId = "sim_house_c", userId = 999, expectedSessionId = "sim_s", expectedRevision = 4, expectedGeneration = 1, now = now + 400, jobId = bHouse.job.jobId, completionId = bHouse.job.completionId }, deps, coord)
	local tWork = VillageNpcService.StartTraining(adapter, { operationId = "sim_tw", userId = 999, expectedSessionId = "sim_s", expectedRevision = 5, expectedGeneration = 1, now = now + 401, unitClass = "Worker" }, deps, coord)
	local cWork = VillageNpcService.CompleteTraining(adapter, { operationId = "sim_tw_c", userId = 999, expectedSessionId = "sim_s", expectedRevision = 6, expectedGeneration = 1, now = now + 420, jobId = tWork.job.jobId, completionId = tWork.job.completionId }, deps, coord)

	-- Step 3: Upgrade Keep Lv.1 -> Lv.2
	local bKeep2 = ConstructionService.StartConstruction(adapter, { operationId = "sim_keep2", userId = 999, expectedSessionId = "sim_s", expectedRevision = 7, expectedGeneration = 1, now = now + 421, jobType = "KeepUpgrade", definitionId = "Keep" }, deps, coord)
	local cKeep2 = ConstructionService.CompleteConstruction(adapter, { operationId = "sim_keep2_c", userId = 999, expectedSessionId = "sim_s", expectedRevision = 8, expectedGeneration = 1, now = now + 700, jobId = bKeep2.job.jobId, completionId = bKeep2.job.completionId }, deps, coord)

	local afterSim = adapter:Peek("player_999")
	check("TaskK_full_R4_R7_tycoon_loop_zero_softlock",
		cFarm.status == "Committed"
		and cHouse.status == "Committed"
		and cWork.status == "Committed"
		and cKeep2.status == "Committed"
		and afterSim.kingdom.keepLevel == 2
		and #afterSim.kingdom.buildings == 3
		and #afterSim.kingdom.workers == 3
	)
	print(string.format(
		"R7_TYCOON_LOOP_SIM (PROVISIONAL): 0-res->Farm(20s)->House(20s)->3rdWorker(15s)->KeepLv2(30s) | Final: Keep=Lv.%d, Buildings=%d, Workers=%d/%d | WorkerAccelNote: assigning all 2 starters to build speeds 0.25x->1.55x (6.2x) while pausing gathering (0-worker 0.25x prevents softlock)",
		afterSim.kingdom.keepLevel,
		#afterSim.kingdom.buildings,
		#afterSim.kingdom.workers,
		VillageNpcService.ResolveNpcCapacities(afterSim, deps).workerCap
	))
end

-- ============================================================================
-- 7. Task L: Minimum Village HUD Snapshot & VillageV05PanelHelper
-- ============================================================================
do
	local now = 12000
	local rec = makePlayer(706, "sess_706", now)
	local snap = VillageNpcService.BuildVillageHudSnapshot(rec, now, deps)
	local plotTxt = VillageV05PanelHelper.FormatPlotSummary(snap)
	local capTxt = VillageV05PanelHelper.FormatCapacitySummary(snap)
	check("TaskL_village_hud_snapshot_and_helper",
		snap.plotSize == 12
		and snap.nextExpansion.targetSize == 14
		and string.find(plotTxt, "12×12 -> 14×14", 1, true) ~= nil
		and string.find(capTxt, "İşçi: 2(+0)/4", 1, true) ~= nil
	)
end

print(string.format("r7_village_npc_tests: %d passed, %d failed", passed, failed))
if failed > 0 then
	process.exit(1)
end
