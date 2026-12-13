-- ServerScriptService/Services/Construction/ConstructionService.luau
-- R6 (Tasks A–H, J): Shared V0.5 Timed Construction Engine, Atomic Spend + Plot Cell Reservation,
-- Construction Slots, Worker Acceleration (diminishing returns + R5 Food speed rule), Piecewise remainingWork,
-- Authoritative Atomic Completion (NewBuilding, BuildingUpgrade, KeepUpgrade), Pure Offline Construction,
-- Merge Preservation, Atomic Cancellation + Idempotent Refund, and Minimum HUD Snapshot.
-- Pure standalone module: zero require(), zero direct DataStoreService/MarketplaceService bindings,
-- NEVER imported by active Schema v7 runtime services until v8 activation gate.

local ConstructionService = {}

local NORMAL_RESOURCES = { "Wood", "Stone", "Food", "Gold", "Iron" }

local ACTIVE_JOB_STATUSES: { [string]: boolean } = {
	Queued = true,
	Building = true,
	Recoverable = true,
}

local function isFiniteNumber(v: any): boolean
	return type(v) == "number" and v == v and math.abs(v) ~= math.huge
end

local function isNonNegInt(v: any): boolean
	return isFiniteNumber(v) and v >= 0 and math.floor(v) == v
end

local function isPosInt(v: any): boolean
	return isFiniteNumber(v) and v >= 1 and math.floor(v) == v
end

local function isNonNegNum(v: any): boolean
	return isFiniteNumber(v) and v >= 0
end

local function isInt(v: any): boolean
	return isFiniteNumber(v) and math.floor(v) == v
end

local function deepCopy(val: any, seen: { [any]: any }?): any
	if type(val) ~= "table" then
		return val
	end
	local visited = seen or {}
	if visited[val] ~= nil then
		return visited[val]
	end
	local out = {}
	visited[val] = out
	for k, v in pairs(val) do
		out[deepCopy(k, visited)] = deepCopy(v, visited)
	end
	return out
end

local function getPlayerKey(userId: number): string
	return "player_" .. tostring(userId)
end

local function cellKey(gx: number, gz: number): string
	return tostring(gx) .. "," .. tostring(gz)
end

local function footprintCells(localX: number, localZ: number, w: number, h: number): { { x: number, z: number } }
	local out = {}
	for dx = 0, w - 1 do
		for dz = 0, h - 1 do
			table.insert(out, { x = localX + dx, z = localZ + dz })
		end
	end
	return out
end

local function validateFenceRequest(req: any): (boolean, string?)
	if type(req) ~= "table" then
		return false, "InvalidRequest"
	end
	if type(req.operationId) ~= "string" or req.operationId == "" or #req.operationId > 128 then
		return false, "InvalidOperationId"
	end
	if not isPosInt(req.userId) then
		return false, "InvalidUserId"
	end
	if type(req.expectedSessionId) ~= "string" or req.expectedSessionId == "" then
		return false, "MissingFenceSessionId"
	end
	if not isNonNegInt(req.expectedRevision) then
		return false, "MissingFenceRevision"
	end
	if not isPosInt(req.expectedGeneration) then
		return false, "MissingFenceGeneration"
	end
	if not isNonNegNum(req.now) then
		return false, "MissingFenceTimestamp"
	end
	return true, nil
end

local function validateSessionOwnership(oldData: any, req: { [string]: any }): (boolean, string?)
	if type(oldData) ~= "table" or oldData.schemaVersion ~= 8 then
		return false, "SchemaVersionMismatch: Schema v8 kaydı gerekli"
	end
	if type(oldData.profile) ~= "table" or type(oldData.kingdom) ~= "table" or type(oldData.operations) ~= "table" then
		return false, "CorruptV8Record"
	end
	local fence = oldData.operations.sessionFence
	if type(fence) ~= "table" or type(fence.sessionId) ~= "string" or fence.sessionId ~= req.expectedSessionId then
		return false, "SessionFenceMismatch: aktif oturum sahipliği uyuşmuyor"
	end
	if not isFiniteNumber(fence.sessionLockExpiresAt) or fence.sessionLockExpiresAt <= 0 or req.now > fence.sessionLockExpiresAt then
		return false, "SessionLockExpired: oturum kilidi süresi dolmuş"
	end
	return true, nil
end

local function validateRevisionAndGeneration(oldData: any, req: { [string]: any }): (boolean, string?)
	local curGen = tonumber(oldData.kingdom.generation) or 0
	if curGen ~= req.expectedGeneration then
		return false, string.format("GenerationMismatch: beklenen %d, mevcut %d", req.expectedGeneration, curGen)
	end
	local curRev = tonumber(oldData.operations.saveRevision) or 0
	if curRev ~= req.expectedRevision then
		return false, string.format("RevisionMismatch: beklenen %d, mevcut %d", req.expectedRevision, curRev)
	end
	return true, nil
end

local function findReceiptAcrossLedgers(op: any, opId: string): (string?, any?)
	for _, mapName in ipairs({ "rewardReceipts", "duelReceipts", "purchaseReceipts" }) do
		if type(op[mapName]) == "table" and op[mapName][opId] ~= nil then
			return mapName, op[mapName][opId]
		end
	end
	return nil, nil
end

local function isJobActive(job: any): boolean
	return type(job) == "table" and ACTIVE_JOB_STATUSES[job.status or "Queued"] == true
end

local function buildOccupiedCellMap(record: any, cCfg: any, excludeBuildingId: string?): { [string]: string }
	local occ: { [string]: string } = {}
	local kingdom = if type(record) == "table" and type(record.kingdom) == "table" then record.kingdom else {}

	-- Existing village buildings (P2-F01: reads canonical SchemaV8 gx/gz OR localX/localZ!)
	if type(kingdom.buildings) == "table" then
		for _, b in ipairs(kingdom.buildings) do
			if type(b) == "table" and b.buildingId ~= excludeBuildingId then
				local bx = if isInt(b.gx) then b.gx elseif isInt(b.localX) then b.localX else nil
				local bz = if isInt(b.gz) then b.gz elseif isInt(b.localZ) then b.localZ else nil
				if bx ~= nil and bz ~= nil then
					local def = cCfg.BUILDINGS and cCfg.BUILDINGS[b.definitionId]
					local w = if def then (def.footprintW or 2) else 2
					local h = if def then (def.footprintH or 2) else 2
					for _, c in ipairs(footprintCells(bx, bz, w, h)) do
						occ[cellKey(c.x, c.z)] = "Building:" .. tostring(b.buildingId or b.definitionId)
					end
				end
			end
		end
	end

	-- Active construction job reserved cells
	if type(kingdom.constructionJobs) == "table" then
		for _, j in ipairs(kingdom.constructionJobs) do
			if isJobActive(j) and j.buildingId ~= excludeBuildingId then
				if type(j.reservedCells) == "table" then
					for _, c in ipairs(j.reservedCells) do
						if type(c) == "table" and isInt(c.x) and isInt(c.z) then
							occ[cellKey(c.x, c.z)] = "ReservedJob:" .. tostring(j.jobId)
						end
					end
				end
			end
		end
	end

	return occ
end

-- ============================================================================
-- Task A & H: Active Job Checks & Move/Demolish Safety Guard
-- ============================================================================

function ConstructionService.HasActiveConstructionForBuilding(record: any, buildingId: string): (boolean, any?)
	if type(record) ~= "table" or type(record.kingdom) ~= "table" or type(record.kingdom.constructionJobs) ~= "table" then
		return false, nil
	end
	for _, j in ipairs(record.kingdom.constructionJobs) do
		if isJobActive(j) and j.buildingId == buildingId then
			return true, j
		end
	end
	return false, nil
end

function ConstructionService.CanMoveOrDemolishBuilding(
	record: any,
	buildingId: string,
	action: string,
	deps: { ProgressionResolver: any?, ConstructionConfigV05: any? }?
): (boolean, string?)
	if type(record) ~= "table" or type(record.kingdom) ~= "table" then
		return false, "InvalidRecord"
	end
	local targetDefId: string? = nil
	if type(record.kingdom.buildings) == "table" then
		for _, b in ipairs(record.kingdom.buildings) do
			if type(b) == "table" and b.buildingId == buildingId then
				targetDefId = b.definitionId
				break
			end
		end
	end
	if targetDefId == "Keep" then
		return false, "KeepImmutableProtected: Kale taşınamaz veya yıkılamaz"
	end
	local hasActive, job = ConstructionService.HasActiveConstructionForBuilding(record, buildingId)
	if hasActive then
		return false, string.format("ActiveConstructionBlocksAction: aktif inşaat (%s) varken '%s' engellendi", tostring(job and job.jobId), tostring(action))
	end
	return true, nil
end

-- ============================================================================
-- Task C & D: Slots, Worker Speed Curve, Food Penalty & Piecewise Progress
-- ============================================================================

function ConstructionService.GetConstructionSlotCap(
	record: any,
	deps: { ConstructionConfigV05: any, ProgressionResolver: any?, ProgressionConfigV05: any? },
	verifiedEntitlements: { paidExtraConstructionSlots: number? }?
): number
	local cCfg = deps.ConstructionConfigV05
	local mergeCount = if type(record) == "table" and type(record.profile) == "table"
		then math.clamp(math.floor(tonumber(record.profile.mergeCount) or 0), 0, 3)
		else 0
	local baseSlots = (cCfg.SLOTS_BY_MERGE and cCfg.SLOTS_BY_MERGE[mergeCount]) or 1
	local skillTree = if type(record) == "table" and type(record.kingdom) == "table" and type(record.kingdom.skillTree) == "table"
		then record.kingdom.skillTree
		else {}
	local skillExtra = math.max(0, math.floor(tonumber(skillTree.ExtraConstructionSlot) or 0))
	local paidExtra = 0
	if type(verifiedEntitlements) == "table" and isPosInt(verifiedEntitlements.paidExtraConstructionSlots) then
		paidExtra = math.min(verifiedEntitlements.paidExtraConstructionSlots, cCfg.MAX_PAID_EXTRA_SLOTS or 2)
	end
	return baseSlots + skillExtra + paidExtra
end

local function findLowestFreeSlot(jobs: { any }, totalSlots: number): number?
	local used: { [number]: boolean } = {}
	local activeCount = 0
	for _, j in ipairs(jobs) do
		if isJobActive(j) then
			activeCount += 1
			if isPosInt(j.slotIndex) then
				used[j.slotIndex] = true
			end
		end
	end
	if activeCount >= totalSlots then
		return nil
	end
	for s = 1, totalSlots do
		if not used[s] then
			return s
		end
	end
	return nil
end

local function countValidAssignedWorkers(record: any, job: any): number
	if type(job) ~= "table" or type(job.assignedWorkerIds) ~= "table" then
		return 0
	end
	local kingdom = if type(record) == "table" and type(record.kingdom) == "table" then record.kingdom else {}
	local curGen = tonumber(kingdom.generation) or 1
	local workersById: { [string]: any } = {}
	if type(kingdom.workers) == "table" then
		for _, w in ipairs(kingdom.workers) do
			if type(w) == "table" and type(w.workerId) == "string" then
				workersById[w.workerId] = w
			end
		end
	end
	local validCount = 0
	local seen: { [string]: boolean } = {}
	for _, wid in ipairs(job.assignedWorkerIds) do
		if type(wid) == "string" and not seen[wid] then
			seen[wid] = true
			local w = workersById[wid]
			if w ~= nil and (tonumber(w.generation) or 0) == curGen and w.dead ~= true then
				validCount += 1
			end
		end
	end
	return validCount
end

function ConstructionService.ComputeEffectiveSpeed(
	record: any,
	job: any,
	deps: { ConstructionConfigV05: any, EconomyLedgerService: any?, EconomyConfigV05: any? },
	context: {
		verifiedGamePasses: { [string]: boolean }?,
		constructionPassMult: number?,
		foodPenaltyAlreadyApplied: boolean?,
	}?,
	modifierHook: ((any, string, number) -> number)?
): number
	local cCfg = deps.ConstructionConfigV05
	local ctx = context or {}
	local validWorkers = countValidAssignedWorkers(record, job)

	local baseSpeed = 0
	if validWorkers <= 0 then
		if cCfg.ZERO_WORKER_PROGRESS_ENABLED == true then
			baseSpeed = tonumber(cCfg.ZERO_WORKER_BASE_SPEED) or 0.25
		else
			baseSpeed = 0
		end
	else
		local curve = cCfg.WORKER_SPEED_CURVE or { 1.00, 1.55, 1.95, 2.25, 2.50 }
		local idx = math.min(validWorkers, #curve)
		baseSpeed = tonumber(curve[idx]) or 1.00
	end

	-- Apply R5 Food speed penalty ONCE (never double-apply!)
	local foodMult = 1.00
	if type(deps.EconomyLedgerService) == "table" and type(deps.EconomyLedgerService.EvaluateFoodWorkSpeed) == "function" then
		local foodBal = deps.EconomyLedgerService.GetBalance(record, "Food")
		foodMult = deps.EconomyLedgerService.EvaluateFoodWorkSpeed(
			foodBal,
			"Construction",
			deps.EconomyConfigV05,
			ctx.foodPenaltyAlreadyApplied == true
		)
	end

	-- Verified Construction Game Pass hook (entitlement only; sales disabled)
	local passMult = 1.00
	if type(ctx.verifiedGamePasses) == "table" and ctx.verifiedGamePasses.ConstructionSpeedPass == true then
		if isFiniteNumber(ctx.constructionPassMult) and ctx.constructionPassMult >= 1.0 and ctx.constructionPassMult <= 2.5 then
			passMult = ctx.constructionPassMult
		else
			passMult = 1.50
		end
	end

	local speed = baseSpeed * foodMult * passMult

	-- Future R9 modifier pipeline hook
	if type(modifierHook) == "function" then
		local okMod, modVal = pcall(modifierHook, record, "ConstructionSpeed", speed)
		if okMod and isFiniteNumber(modVal) and modVal >= 0 then
			speed = modVal
		end
	end

	local maxSpeed = tonumber(cCfg.MAX_CONSTRUCTION_SPEED) or 3.00
	return math.clamp(speed, 0, maxSpeed)
end

-- Strictly applies elapsed time at PREVIOUS job.currentSpeed BEFORE updating speed!
function ConstructionService.AdvanceJobProgress(
	record: any,
	job: any,
	now: number,
	deps: { ConstructionConfigV05: any, EconomyLedgerService: any?, EconomyConfigV05: any? },
	context: { [string]: any }?,
	modifierHook: ((any, string, number) -> number)?
): number
	if not isJobActive(job) or not isNonNegNum(now) then
		return 0
	end
	local lastAt = tonumber(job.lastProgressAt) or tonumber(job.createdAt) or now
	local elapsed = math.max(0, now - lastAt)
	local prevSpeed = if isNonNegNum(job.currentSpeed)
		then job.currentSpeed
		else ConstructionService.ComputeEffectiveSpeed(record, job, deps, context, modifierHook)
	local workDone = elapsed * prevSpeed
	local curRem = tonumber(job.remainingWork) or 0
	job.remainingWork = math.max(0, curRem - workDone)
	-- R7 J1: Monotonic timestamp — now < lastProgressAt MUST NEVER move lastProgressAt backward!
	job.lastProgressAt = math.max(lastAt, now)
	if job.remainingWork > 0 and prevSpeed > 0 and job.status == "Queued" then
		job.status = "Building"
	end
	return workDone
end

-- Task C: Assign valid workers to a construction job (prevents double-assignment & simultaneous gathering!)
function ConstructionService.AssignWorkersToJob(
	record: any,
	jobId: string,
	workerIds: { string },
	now: number,
	deps: { ConstructionConfigV05: any, EconomyLedgerService: any?, EconomyConfigV05: any? },
	context: { [string]: any }?,
	modifierHook: ((any, string, number) -> number)?
): (boolean, string?)
	if type(record) ~= "table" or type(record.kingdom) ~= "table" then
		return false, "InvalidRecord"
	end
	local job: any = nil
	for _, j in ipairs(record.kingdom.constructionJobs or {}) do
		if isJobActive(j) and j.jobId == jobId then
			job = j
			break
		end
	end
	if not job then
		return false, "ConstructionJobNotFound"
	end

	local curGen = tonumber(record.kingdom.generation) or 1
	local workersById: { [string]: any } = {}
	for _, w in ipairs(record.kingdom.workers or {}) do
		if type(w) == "table" and type(w.workerId) == "string" then
			workersById[w.workerId] = w
		end
	end

	-- Validate ALL requested workers BEFORE mutating anything!
	local toAssign: { any } = {}
	local seen: { [string]: boolean } = {}
	for _, wid in ipairs(workerIds) do
		if type(wid) ~= "string" or wid == "" or seen[wid] then
			return false, "InvalidOrDuplicateWorkerId"
		end
		seen[wid] = true
		local w = workersById[wid]
		if not w or w.dead == true then
			return false, "WorkerNotFoundOrDead: " .. wid
		end
		if (tonumber(w.generation) or 0) ~= curGen then
			return false, string.format("StaleWorkerGeneration: eski nesil işçi atanamaz (%s)", wid)
		end
		if w.assignedConstructionJobId ~= nil and w.assignedConstructionJobId ~= jobId then
			return false, string.format("WorkerAlreadyOnConstruction: işçi '%s' başka inşaatta (%s)", wid, tostring(w.assignedConstructionJobId))
		end
		table.insert(toAssign, w)
	end

	-- Process elapsed work at OLD speed BEFORE changing worker count!
	ConstructionService.AdvanceJobProgress(record, job, now, deps, context, modifierHook)

	if type(job.assignedWorkerIds) ~= "table" then
		job.assignedWorkerIds = {}
	end
	local alreadyInJob: { [string]: boolean } = {}
	for _, wid in ipairs(job.assignedWorkerIds) do
		alreadyInJob[wid] = true
	end

	for _, w in ipairs(toAssign) do
		if not alreadyInJob[w.workerId] then
			-- Safely suspend previous production assignment (worker cannot gather AND build simultaneously!)
			if w.assignedTemplateId ~= nil and w.suspendedProductionTemplateId == nil then
				w.suspendedProductionTemplateId = w.assignedTemplateId
			end
			w.assignedTemplateId = nil
			w.assignedConstructionJobId = jobId
			w.state = "Building"
			table.insert(job.assignedWorkerIds, w.workerId)
			alreadyInJob[w.workerId] = true
		end
	end

	job.status = "Building"
	job.currentSpeed = ConstructionService.ComputeEffectiveSpeed(record, job, deps, context, modifierHook)
	return true, nil
end

-- R7 J3: Validates whether a worker's suspended production template is still valid & has open capacity before restoring!
local function canRestoreSuspendedTemplate(
	record: any,
	tplId: string,
	worker: any,
	templateValidator: ((any, string, any) -> boolean)?
): boolean
	if type(templateValidator) == "function" then
		local okCall, valid = pcall(templateValidator, record, tplId, worker)
		return okCall and valid == true
	end
	local templates = if type(record) == "table" and type(record.kingdom) == "table" and type(record.kingdom.assignmentTemplates) == "table"
		then record.kingdom.assignmentTemplates
		else {}
	for _, tpl in ipairs(templates) do
		if type(tpl) == "table" and tpl.templateId == tplId then
			local isActive = (tpl.resolutionState == nil or tpl.resolutionState == "Active")
			local desired = tonumber(tpl.desiredCount) or 1
			local assigned = if type(tpl.assignedWorkerIds) == "table" then #tpl.assignedWorkerIds else 0
			return isActive and assigned < desired
		end
	end
	return false
end

function ConstructionService.UnassignWorkerFromJob(
	record: any,
	jobId: string,
	workerId: string,
	now: number,
	deps: { ConstructionConfigV05: any, EconomyLedgerService: any?, EconomyConfigV05: any? },
	context: { [string]: any }?,
	modifierHook: ((any, string, number) -> number)?,
	templateValidator: ((any, string, any) -> boolean)?
): (boolean, string?)
	if type(record) ~= "table" or type(record.kingdom) ~= "table" then
		return false, "InvalidRecord"
	end
	local job: any = nil
	for _, j in ipairs(record.kingdom.constructionJobs or {}) do
		if isJobActive(j) and j.jobId == jobId then
			job = j
			break
		end
	end
	if not job then
		return false, "ConstructionJobNotFound"
	end

	-- Process elapsed work at OLD speed BEFORE removing worker!
	ConstructionService.AdvanceJobProgress(record, job, now, deps, context, modifierHook)

	local removed = false
	if type(job.assignedWorkerIds) == "table" then
		for i = #job.assignedWorkerIds, 1, -1 do
			if job.assignedWorkerIds[i] == workerId then
				table.remove(job.assignedWorkerIds, i)
				removed = true
			end
		end
	end
	if not removed then
		return false, "WorkerNotAssignedToJob"
	end

	for _, w in ipairs(record.kingdom.workers or {}) do
		if type(w) == "table" and w.workerId == workerId then
			w.assignedConstructionJobId = nil
			local suspendedId = w.suspendedProductionTemplateId
			w.suspendedProductionTemplateId = nil
			if type(suspendedId) == "string" and canRestoreSuspendedTemplate(record, suspendedId, w, templateValidator) then
				w.assignedTemplateId = suspendedId
				w.state = "Assigned"
			else
				w.assignedTemplateId = nil
				w.state = "Idle"
			end
			break
		end
	end

	job.currentSpeed = ConstructionService.ComputeEffectiveSpeed(record, job, deps, context, modifierHook)
	return true, nil
end

function ConstructionService.ReleaseWorkersFromJob(
	record: any,
	job: any,
	templateValidator: ((any, string, any) -> boolean)?
): { { workerId: string, restoredTemplateId: string? } }
	local released = {}
	if type(record) ~= "table" or type(record.kingdom) ~= "table" or type(job) ~= "table" then
		return released
	end
	local assignedSet: { [string]: boolean } = {}
	if type(job.assignedWorkerIds) == "table" then
		for _, wid in ipairs(job.assignedWorkerIds) do
			assignedSet[wid] = true
		end
	end
	for _, w in ipairs(record.kingdom.workers or {}) do
		if type(w) == "table" and (assignedSet[w.workerId] or w.assignedConstructionJobId == job.jobId) then
			w.assignedConstructionJobId = nil
			local suspendedId = w.suspendedProductionTemplateId
			w.suspendedProductionTemplateId = nil
			local restoredTpl: string? = nil
			if type(suspendedId) == "string" and canRestoreSuspendedTemplate(record, suspendedId, w, templateValidator) then
				w.assignedTemplateId = suspendedId
				w.state = "Assigned"
				restoredTpl = suspendedId
			else
				w.assignedTemplateId = nil
				w.state = "Idle"
			end
			table.insert(released, { workerId = w.workerId, restoredTemplateId = restoredTpl })
		end
	end
	job.assignedWorkerIds = {}
	return released
end

-- ============================================================================
-- Task B: Atomic Construction Start (Spend + Slot + Plot Cell Reservation in ONE UpdateAsync)
-- ============================================================================

function ConstructionService.StartConstruction(
	adapter: any,
	req: {
		operationId: string,
		userId: number,
		expectedSessionId: string,
		expectedRevision: number,
		expectedGeneration: number,
		now: number,
		jobType: string, -- "NewBuilding" | "BuildingUpgrade" | "KeepUpgrade"
		definitionId: string,
		buildingId: string?, -- required for BuildingUpgrade; optional/auto for NewBuilding/KeepUpgrade
		localX: number?, -- required for NewBuilding
		localZ: number?, -- required for NewBuilding
		verifiedEntitlements: { paidExtraConstructionSlots: number? }?,
		context: { [string]: any }?,
	},
	deps: {
		ConstructionConfigV05: any,
		EconomyLedgerService: any,
		EconomyConfigV05: any,
		ProgressionResolver: any,
		ProgressionConfigV05: any,
	},
	coordinator: any?,
	modifierHook: ((any, string, number) -> number)?
): any
	local okReq, reqErr = validateFenceRequest(req)
	if not okReq then
		return { status = "DefinitiveFailure", reason = reqErr }
	end
	local cCfg = deps.ConstructionConfigV05
	local Eco = deps.EconomyLedgerService
	local Resolver = deps.ProgressionResolver
	local pCfg = deps.ProgressionConfigV05

	if req.jobType ~= "NewBuilding" and req.jobType ~= "BuildingUpgrade" and req.jobType ~= "KeepUpgrade" then
		return { status = "DefinitiveFailure", reason = "UnsupportedConstructionJobType: " .. tostring(req.jobType) }
	end
	local bDef = cCfg.BUILDINGS and cCfg.BUILDINGS[req.definitionId]
	if type(bDef) ~= "table" then
		return { status = "DefinitiveFailure", reason = "UnknownBuildingDefinition: " .. tostring(req.definitionId) }
	end
	if req.jobType == "KeepUpgrade" and req.definitionId ~= "Keep" then
		return { status = "DefinitiveFailure", reason = "KeepUpgradeRequiresKeepDefinition" }
	end
	if req.jobType == "NewBuilding" and req.definitionId == "Keep" then
		return { status = "DefinitiveFailure", reason = "CannotBuildSecondKeep" }
	end

	local fp = string.format(
		"ConstructionStart|%s|%s|%s|%s|%s",
		tostring(req.jobType),
		tostring(req.definitionId),
		tostring(req.buildingId or ""),
		tostring(req.localX or ""),
		tostring(req.localZ or "")
	)

	local function execute(): any
		local key = getPlayerKey(req.userId)
		local abortReason: string? = nil
		local isDup = false
		local dupRec: any = nil
		local createdJob: any = nil

		local ok, updated = pcall(function()
			return adapter:UpdateAsync(key, function(oldData: any): any?
				abortReason = nil
				isDup = false
				dupRec = nil
				createdJob = nil
				local okSess, sessErr = validateSessionOwnership(oldData, req)
				if not okSess then
					abortReason = sessErr
					return nil
				end
				local rec = deepCopy(oldData)
				local op = rec.operations

				local foundLedger, existing = findReceiptAcrossLedgers(op, req.operationId)
				if existing ~= nil then
					if foundLedger == "rewardReceipts" and existing.kind == "ConstructionStart" and existing.fingerprint == fp then
						isDup = true
						dupRec = rec
						return nil
					end
					abortReason = if foundLedger ~= "rewardReceipts"
						then "OperationIdLedgerCollision: aynı operationId farklı makbuz defterinde kayıtlı"
						else "OperationContentMismatch: aynı operationId farklı inşaat türü veya içerikle tekrarlandı"
					return nil
				end
				if type(op.pendingIntents) == "table" and op.pendingIntents[req.operationId] ~= nil then
					abortReason = "IntentOperationIdCollision: operationId bekleyen bir intent ile çakışıyor"
					return nil
				end

				local okRevGen, rgErr = validateRevisionAndGeneration(oldData, req)
				if not okRevGen then
					abortReason = rgErr
					return nil
				end

				-- Access check (Age-free Merge + Keep + legacy Iron entitlement)
				if pCfg.CONTENT_ACCESS and pCfg.CONTENT_ACCESS[req.definitionId] ~= nil then
					local acc = Resolver.EvaluateAccess(rec, req.definitionId, pCfg)
					if not acc.allowed then
						abortReason = acc.lockReason or "ContentAccessDenied"
						return nil
					end
				end

				-- Free construction slot check
				local totalSlots = ConstructionService.GetConstructionSlotCap(rec, deps, req.verifiedEntitlements)
				local freeSlot = findLowestFreeSlot(rec.kingdom.constructionJobs or {}, totalSlots)
				if not freeSlot then
					abortReason = string.format("ConstructionSlotFull: tüm inşaat slotları dolu (%d/%d)", totalSlots, totalSlots)
					return nil
				end

				local caps = Resolver.ResolveCapacities(rec, pCfg)
				local targetBuildingId: string
				local targetLevel: number
				local lx: number
				local lz: number
				local reservedCells: { { x: number, z: number } } = {}

				if req.jobType == "NewBuilding" then
					-- Check building count cap (existing buildings + active NewBuilding jobs)
					local totalPlanned = #(rec.kingdom.buildings or {})
					for _, j in ipairs(rec.kingdom.constructionJobs or {}) do
						if isJobActive(j) and j.jobType == "NewBuilding" then
							totalPlanned += 1
						end
					end
					if totalPlanned >= caps.buildingCountCap then
						abortReason = string.format("BuildingCountCapReached: bina sınırı dolu (%d/%d)", totalPlanned, caps.buildingCountCap)
						return nil
					end

					if not isInt(req.localX) or not isInt(req.localZ) then
						abortReason = "InvalidPlotCoordinates: geçerli yerel koordinat gerekli"
						return nil
					end
					lx = req.localX
					lz = req.localZ
					local plotSize = math.max(12, math.floor(tonumber(rec.kingdom.plotSize) or 12))
					local half = math.floor(plotSize / 2)
					local cells = footprintCells(lx, lz, bDef.footprintW or 2, bDef.footprintH or 2)
					local roadCells = cCfg.GetProtectedRoadCells(plotSize)
					local occ = buildOccupiedCellMap(rec, cCfg, nil)

					for _, c in ipairs(cells) do
						if c.x < -half or c.x >= half or c.z < -half or c.z >= half then
							abortReason = "PlotBoundaryExceeded: koordinat köy alanı dışında"
							return nil
						end
						local k = cellKey(c.x, c.z)
						if roadCells[k] then
							abortReason = "ProtectedRoadBlocked: ana yol hücresi üzerine inşaat yapılamaz"
							return nil
						end
						if occ[k] ~= nil then
							abortReason = "PlotCellOverlap: alan başka bina veya aktif inşaat ile çakışıyor (" .. occ[k] .. ")"
							return nil
						end
					end
					reservedCells = cells
					targetLevel = 1
					targetBuildingId = if type(req.buildingId) == "string" and req.buildingId ~= ""
						then req.buildingId
						else (req.definitionId .. "_" .. req.operationId)
				else
					-- BuildingUpgrade or KeepUpgrade
					local targetB: any = nil
					for _, b in ipairs(rec.kingdom.buildings or {}) do
						if type(b) == "table" then
							if req.jobType == "KeepUpgrade" and b.definitionId == "Keep" then
								targetB = b
								break
							elseif req.jobType == "BuildingUpgrade" and b.buildingId == req.buildingId then
								targetB = b
								break
							end
						end
					end
					if not targetB then
						abortReason = "TargetBuildingNotFound"
						return nil
					end
					if req.jobType == "BuildingUpgrade" and targetB.definitionId ~= req.definitionId then
						abortReason = "TargetBuildingDefinitionMismatch"
						return nil
					end
					targetBuildingId = tostring(targetB.buildingId)
					if ConstructionService.HasActiveConstructionForBuilding(rec, targetBuildingId) then
						abortReason = "TargetBuildingAlreadyConstructing: bu binada aktif bir inşaat işi zaten var"
						return nil
					end

					if req.jobType == "KeepUpgrade" then
						local curKeep = tonumber(rec.kingdom.keepLevel) or 1
						local keepCap = Resolver.GetKeepLevelCap(rec.profile.mergeCount, pCfg)
						if curKeep >= keepCap then
							abortReason = string.format("KeepLevelCapReached: Kale tavanına (Lv.%d) ulaşıldı", keepCap)
							return nil
						end
						targetLevel = curKeep + 1
					else
						local curLv = math.max(1, math.floor(tonumber(targetB.level) or 1))
						targetLevel = curLv + 1
						local okLv, lvErr = Resolver.ValidateBuildingLevelAgainstKeep(targetLevel, rec.kingdom.keepLevel)
						if not okLv then
							abortReason = lvErr
							return nil
						end
					end

					lx = tonumber(targetB.localX) or 0
					lz = tonumber(targetB.localZ) or 0
					reservedCells = footprintCells(lx, lz, bDef.footprintW or 2, bDef.footprintH or 2)
				end

				-- Server-authoritative cost & work time (client CANNOT supply cost or duration!)
				local cost = cCfg.GetBuildingCost(req.definitionId, targetLevel, pCfg)
				if type(cost) ~= "table" then
					abortReason = "MissingBuildingCostConfig"
					return nil
				end
				-- Verify Iron access if cost includes Iron
				if isFiniteNumber(cost.Iron) and cost.Iron > 0 then
					local okIron, ironErr = Eco.CanAccessResource(rec, "Iron", deps)
					if not okIron then
						abortReason = ironErr
						return nil
					end
				end

				local totalWork = cCfg.GetBuildingWorkSeconds(req.definitionId, targetLevel, pCfg)

				-- Atomic spend INSIDE the SAME UpdateAsync as job creation & cell reservation!
				local okSpend, spendErr = Eco.TrySpend(rec, cost, deps.EconomyConfigV05)
				if not okSpend then
					abortReason = spendErr
					return nil
				end

				local job: any = {
					jobId = "CJob:" .. req.operationId,
					completionId = "Complete:" .. req.operationId,
					kingdomId = rec.kingdom.kingdomId,
					generation = rec.kingdom.generation,
					buildingId = targetBuildingId,
					jobType = req.jobType,
					definitionId = req.definitionId,
					targetLevel = targetLevel,
					slotIndex = freeSlot,
					localX = lx,
					localZ = lz,
					footprintW = bDef.footprintW or 2,
					footprintH = bDef.footprintH or 2,
					reservedCells = reservedCells,
					paidCost = deepCopy(cost),
					totalWork = totalWork,
					remainingWork = totalWork,
					assignedWorkerIds = {},
					assignedWorkerTemplates = {},
					currentSpeed = 0,
					lastProgressAt = req.now,
					status = "Queued",
					createdAt = req.now,
				}
				job.currentSpeed = ConstructionService.ComputeEffectiveSpeed(rec, job, deps, req.context, modifierHook)
				if job.currentSpeed > 0 then
					job.status = "Building"
				end

				table.insert(rec.kingdom.constructionJobs, job)
				op.saveRevision = (tonumber(op.saveRevision) or 0) + 1
				op.rewardReceipts[req.operationId] = {
					operationId = req.operationId,
					kind = "ConstructionStart",
					status = "Committed",
					source = "ConstructionService",
					fingerprint = fp,
					committedAt = req.now,
					revision = op.saveRevision,
				}
				createdJob = deepCopy(job)
				return rec
			end)
		end)

		if isDup then
			return {
				status = "Committed",
				isDuplicate = true,
				newRevision = dupRec and dupRec.operations.saveRevision or req.expectedRevision,
				authoritativeRecord = dupRec,
			}
		end
		if abortReason ~= nil then
			return { status = "DefinitiveFailure", reason = abortReason }
		end
		if not ok or type(updated) ~= "table" then
			if coordinator then
				coordinator:SetUnknownState(req.userId, req.operationId, "DurableReward", tostring(updated))
			end
			return { status = "Unknown", reason = tostring(updated) }
		end
		return {
			status = "Committed",
			isDuplicate = false,
			newRevision = updated.operations.saveRevision,
			job = createdJob,
			authoritativeRecord = deepCopy(updated),
		}
	end

	if coordinator then
		return coordinator:Run(req.userId, "DurableReward", req.operationId, execute)
	end
	return execute()
end

-- ============================================================================
-- Task E: Authoritative Atomic Construction Completion (NEVER trusts bare boolean!)
-- ============================================================================

local function applyCompletedJobToRecord(rec: any, jobIdx: number, job: any): {
	buildingId: string,
	definitionId: string,
	jobType: string,
	newLevel: number,
	releasedWorkers: { any },
}
	if job.jobType == "NewBuilding" then
		table.insert(rec.kingdom.buildings, {
			buildingId = job.buildingId,
			definitionId = job.definitionId,
			level = 1,
			gx = job.localX,
			gz = job.localZ,
			localX = job.localX,
			localZ = job.localZ,
		})
	elseif job.jobType == "BuildingUpgrade" then
		for _, b in ipairs(rec.kingdom.buildings or {}) do
			if type(b) == "table" and b.buildingId == job.buildingId then
				b.level = job.targetLevel
				break
			end
		end
	elseif job.jobType == "KeepUpgrade" then
		rec.kingdom.keepLevel = job.targetLevel
		for _, b in ipairs(rec.kingdom.buildings or {}) do
			if type(b) == "table" and b.definitionId == "Keep" then
				b.level = job.targetLevel
			end
		end
	end

	local released = ConstructionService.ReleaseWorkersFromJob(rec, job)
	table.remove(rec.kingdom.constructionJobs, jobIdx)

	return {
		buildingId = tostring(job.buildingId),
		definitionId = tostring(job.definitionId),
		jobType = tostring(job.jobType),
		newLevel = tonumber(job.targetLevel) or 1,
		releasedWorkers = released,
	}
end

function ConstructionService.CompleteConstruction(
	adapter: any,
	req: {
		operationId: string,
		userId: number,
		expectedSessionId: string,
		expectedRevision: number,
		expectedGeneration: number,
		now: number,
		jobId: string,
		completionId: string,
		context: { [string]: any }?,
		onPostCommitWorldSpawn: ((any, any) -> (boolean, string?))?,
	},
	deps: {
		ConstructionConfigV05: any,
		EconomyLedgerService: any?,
		EconomyConfigV05: any?,
		ProgressionResolver: any,
		ProgressionConfigV05: any,
	},
	coordinator: any?,
	modifierHook: ((any, string, number) -> number)?
): any
	local okReq, reqErr = validateFenceRequest(req)
	if not okReq then
		return { status = "DefinitiveFailure", reason = reqErr }
	end
	if type(req.jobId) ~= "string" or req.jobId == "" then
		return { status = "DefinitiveFailure", reason = "MissingJobId" }
	end
	if type(req.completionId) ~= "string" or req.completionId == "" then
		return { status = "DefinitiveFailure", reason = "MissingCompletionId" }
	end

	local Resolver = deps.ProgressionResolver
	local pCfg = deps.ProgressionConfigV05
	local fp = string.format("ConstructionComplete|%s|%s", req.jobId, req.completionId)

	local function execute(): any
		local key = getPlayerKey(req.userId)
		local abortReason: string? = nil
		local isDup = false
		local dupRec: any = nil
		local completedSummary: any = nil

		local ok, updated = pcall(function()
			return adapter:UpdateAsync(key, function(oldData: any): any?
				abortReason = nil
				isDup = false
				dupRec = nil
				completedSummary = nil
				local okSess, sessErr = validateSessionOwnership(oldData, req)
				if not okSess then
					abortReason = sessErr
					return nil
				end
				local rec = deepCopy(oldData)
				local op = rec.operations

				local foundLedger, existing = findReceiptAcrossLedgers(op, req.operationId)
				if existing ~= nil then
					if foundLedger == "rewardReceipts" and existing.kind == "ConstructionComplete" and existing.fingerprint == fp then
						isDup = true
						dupRec = rec
						return nil
					end
					abortReason = if foundLedger ~= "rewardReceipts"
						then "OperationIdLedgerCollision"
						else "OperationContentMismatch"
					return nil
				end
				if type(op.pendingIntents) == "table" and op.pendingIntents[req.operationId] ~= nil then
					abortReason = "IntentOperationIdCollision"
					return nil
				end

				local okRevGen, rgErr = validateRevisionAndGeneration(oldData, req)
				if not okRevGen then
					abortReason = rgErr
					return nil
				end

				local jobIdx: number? = nil
				local job: any = nil
				for idx, j in ipairs(rec.kingdom.constructionJobs or {}) do
					if isJobActive(j) and j.jobId == req.jobId then
						jobIdx = idx
						job = j
						break
					end
				end
				if not jobIdx or not job then
					abortReason = "ConstructionJobNotFound: aktif inşaat işi bulunamadı"
					return nil
				end
				if job.completionId ~= req.completionId then
					abortReason = "CompletionIdMismatch: geçersiz veya sahte completionId"
					return nil
				end
				if job.generation ~= nil and job.generation ~= rec.kingdom.generation then
					abortReason = "StaleJobGeneration: eski nesil inşaat işi tamamlanamaz"
					return nil
				end

				-- Authoritative remainingWork check (NEVER trusts a bare boolean!)
				ConstructionService.AdvanceJobProgress(rec, job, req.now, deps, req.context, modifierHook)
				if (tonumber(job.remainingWork) or 0) > 0 then
					abortReason = string.format("ConstructionNotFinished: kalan iş %.2f > 0", tonumber(job.remainingWork) or 0)
					return nil
				end

				-- Final level cap guard before committing
				if job.jobType == "KeepUpgrade" then
					local keepCap = Resolver.GetKeepLevelCap(rec.profile.mergeCount, pCfg)
					if job.targetLevel > keepCap or job.targetLevel ~= (tonumber(rec.kingdom.keepLevel) or 1) + 1 then
						abortReason = "InvalidKeepUpgradeTargetLevel"
						return nil
					end
				elseif job.jobType == "BuildingUpgrade" then
					local okLv, lvErr = Resolver.ValidateBuildingLevelAgainstKeep(job.targetLevel, rec.kingdom.keepLevel)
					if not okLv then
						abortReason = lvErr
						return nil
					end
				end

				completedSummary = applyCompletedJobToRecord(rec, jobIdx, job)
				op.saveRevision = (tonumber(op.saveRevision) or 0) + 1
				op.rewardReceipts[req.operationId] = {
					operationId = req.operationId,
					kind = "ConstructionComplete",
					status = "Committed",
					source = "ConstructionService",
					fingerprint = fp,
					committedAt = req.now,
					revision = op.saveRevision,
				}
				return rec
			end)
		end)

		if isDup then
			return {
				status = "Committed",
				isDuplicate = true,
				newRevision = dupRec and dupRec.operations.saveRevision or req.expectedRevision,
				authoritativeRecord = dupRec,
			}
		end
		if abortReason ~= nil then
			return { status = "DefinitiveFailure", reason = abortReason }
		end
		if not ok or type(updated) ~= "table" then
			if coordinator then
				coordinator:SetUnknownState(req.userId, req.operationId, "DurableReward", tostring(updated))
			end
			return { status = "Unknown", reason = tostring(updated) }
		end

		-- Post-commit world spawn failure NEVER rolls back durable DataStore; lock conflicting mutations until rebuilt!
		local rebuildFailed = false
		local rebuildError: string? = nil
		if type(req.onPostCommitWorldSpawn) == "function" then
			local spOk, spRes, spErr = pcall(req.onPostCommitWorldSpawn, deepCopy(updated), completedSummary)
			if not spOk or spRes ~= true then
				rebuildFailed = true
				rebuildError = tostring(if not spOk then spRes else (spErr or "PostCommitWorldSpawnFailed"))
				if coordinator then
					coordinator:SetUnknownState(req.userId, req.operationId, "ConstructionPostCommitSpawn", rebuildError)
				end
			end
		end

		return {
			status = "Committed",
			isDuplicate = false,
			newRevision = updated.operations.saveRevision,
			completed = completedSummary,
			rebuildFailed = rebuildFailed,
			rebuildError = rebuildError,
			requiresRebuildFromAuthoritative = rebuildFailed,
			authoritativeRecord = deepCopy(updated),
		}
	end

	if coordinator then
		return coordinator:Run(req.userId, "DurableReward", req.operationId, execute)
	end
	return execute()
end

-- ============================================================================
-- Task F: Pure Offline Construction Simulation (Side-Effect Free, Atomic with Offline Economy)
-- ============================================================================

function ConstructionService.BuildOfflineConstructionSnapshot(
	record: any,
	deps: { ConstructionConfigV05: any, EconomyLedgerService: any?, EconomyConfigV05: any? },
	context: { [string]: any }?,
	modifierHook: ((any, string, number) -> number)?
): { { jobId: string, speed: number, remainingWork: number } }
	local out = {}
	if type(record) ~= "table" or type(record.kingdom) ~= "table" then
		return out
	end
	for _, j in ipairs(record.kingdom.constructionJobs or {}) do
		if isJobActive(j) then
			table.insert(out, {
				jobId = tostring(j.jobId),
				speed = ConstructionService.ComputeEffectiveSpeed(record, j, deps, context, modifierHook),
				remainingWork = tonumber(j.remainingWork) or 0,
			})
		end
	end
	return out
end

-- R7 J2: Shared completion validation used identically by online CompleteConstruction AND offline SimulateOfflineConstruction!
local function validateJobForCompletion(rec: any, job: any, deps: any): (boolean, string?)
	if type(job) ~= "table" or type(job.jobId) ~= "string" or job.jobId == "" then
		return false, "CorruptConstructionJob: eksik jobId"
	end
	if type(job.completionId) ~= "string" or job.completionId == "" then
		return false, "CorruptConstructionJob: eksik completionId"
	end
	if job.kingdomId ~= nil and job.kingdomId ~= rec.kingdom.kingdomId then
		return false, "KingdomIdMismatch: farklı krallığa ait inşaat işi tamamlanamaz"
	end
	if job.generation ~= nil and job.generation ~= rec.kingdom.generation then
		return false, "StaleJobGeneration: eski nesil inşaat işi tamamlanamaz"
	end
	if not isFiniteNumber(job.remainingWork) or job.remainingWork < 0 then
		return false, "CorruptRemainingWork: geçersiz remainingWork"
	end
	if job.remainingWork > 0 then
		return false, string.format("ConstructionNotFinished: kalan iş %.2f > 0", job.remainingWork)
	end

	local cCfg = deps and deps.ConstructionConfigV05
	local Resolver = deps and deps.ProgressionResolver
	local pCfg = deps and deps.ProgressionConfigV05

	if job.jobType == "KeepUpgrade" then
		local curKeep = tonumber(rec.kingdom.keepLevel) or 1
		local keepCap = if Resolver and pCfg then Resolver.GetKeepLevelCap(rec.profile.mergeCount, pCfg) else 20
		if not isPosInt(job.targetLevel) or job.targetLevel ~= curKeep + 1 or job.targetLevel > keepCap then
			return false, "InvalidKeepUpgradeTargetLevel"
		end
	elseif job.jobType == "BuildingUpgrade" then
		local found = false
		for _, b in ipairs(rec.kingdom.buildings or {}) do
			if type(b) == "table" and b.buildingId == job.buildingId then
				found = true
				break
			end
		end
		if not found then
			return false, "TargetBuildingNotFoundForUpgrade"
		end
		if Resolver then
			local okLv, lvErr = Resolver.ValidateBuildingLevelAgainstKeep(job.targetLevel, rec.kingdom.keepLevel)
			if not okLv then
				return false, lvErr
			end
		end
	elseif job.jobType == "NewBuilding" then
		if type(job.definitionId) ~= "string" or (cCfg and cCfg.BUILDINGS and cCfg.BUILDINGS[job.definitionId] == nil) then
			return false, "UnknownBuildingDefinition"
		end
		if not isInt(job.localX) or not isInt(job.localZ) then
			return false, "InvalidNewBuildingCoordinates"
		end
		-- Check non-overlap against existing buildings
		if cCfg then
			local occ = buildOccupiedCellMap(rec, cCfg, job.buildingId)
			local bDef = cCfg.BUILDINGS[job.definitionId]
			for _, c in ipairs(footprintCells(job.localX, job.localZ, bDef.footprintW or 2, bDef.footprintH or 2)) do
				local existing = occ[cellKey(c.x, c.z)]
				if existing ~= nil and string.sub(existing, 1, 9) == "Building:" then
					return false, "CompletionCellOverlap: hedef alan dolu (" .. existing .. ")"
				end
			end
		end
	else
		return false, "UnsupportedJobTypeForCompletion"
	end

	return true, nil
end

-- Pure function operating on a deep copy; NEVER mutates caller record!
-- Active timed potion remainingOnlineSeconds is NEVER decremented!
function ConstructionService.SimulateOfflineConstruction(
	recordInput: any,
	elapsedSeconds: number,
	now: number,
	deps: { ConstructionConfigV05: any, EconomyLedgerService: any?, EconomyConfigV05: any?, ProgressionResolver: any?, ProgressionConfigV05: any? },
	context: { [string]: any }?,
	modifierHook: ((any, string, number) -> number)?
): {
	ok: boolean,
	error: string?,
	nextRecord: any?,
	completedJobs: { any },
	progressedJobs: number,
}
	if type(recordInput) ~= "table" or type(recordInput.kingdom) ~= "table" then
		return { ok = false, error = "InvalidRecordForOfflineConstruction", nextRecord = nil, completedJobs = {}, progressedJobs = 0 }
	end
	if not isNonNegNum(elapsedSeconds) or not isNonNegNum(now) then
		return { ok = false, error = "InvalidOfflineTimestamp", nextRecord = nil, completedJobs = {}, progressedJobs = 0 }
	end

	local rec = deepCopy(recordInput)
	local cCfg = deps.ConstructionConfigV05
	local offEff = tonumber(cCfg.OFFLINE_CONSTRUCTION_EFFICIENCY) or 1.00
	local effectiveElapsed = elapsedSeconds * offEff
	local completedJobs = {}
	local progressed = 0

	-- Iterate backwards so completing & removing jobs keeps indices valid
	local jobs = rec.kingdom.constructionJobs or {}
	local completedIds: { [string]: boolean } = {}
	local templateValidator = context and context.templateValidator

	for idx = #jobs, 1, -1 do
		local job = jobs[idx]
		if isJobActive(job) then
			if not isFiniteNumber(job.remainingWork) or job.remainingWork < 0 then
				return { ok = false, error = "CorruptOfflineConstructionJob: geçersiz remainingWork", nextRecord = nil, completedJobs = {}, progressedJobs = 0 }
			end
			local lastAt = tonumber(job.lastProgressAt) or tonumber(job.createdAt) or now
			local speed = if isNonNegNum(job.currentSpeed)
				then job.currentSpeed
				else ConstructionService.ComputeEffectiveSpeed(rec, job, deps, context, modifierHook)
			local workDone = effectiveElapsed * speed
			job.remainingWork = math.max(0, job.remainingWork - workDone)
			-- R7 J1: Monotonic timestamp
			job.lastProgressAt = math.max(lastAt, now)
			progressed += 1

			if job.remainingWork <= 0 then
				-- R7 J2: Enforce shared online completion validation before granting any offline building/upgrade!
				local okVal, valErr = validateJobForCompletion(rec, job, deps)
				if not okVal then
					return { ok = false, error = "OfflineCompletionRejected: " .. tostring(valErr), nextRecord = nil, completedJobs = {}, progressedJobs = 0 }
				end
				local cid = tostring(job.completionId)
				if not completedIds[cid] then
					completedIds[cid] = true
					local summary = applyCompletedJobToRecord(rec, idx, job)
					-- R7 J3: If custom templateValidator provided, re-check released workers
					if type(templateValidator) == "function" then
						ConstructionService.ReleaseWorkersFromJob(rec, job, templateValidator)
					end
					summary.completionId = cid
					summary.offlineCompleted = true
					table.insert(completedJobs, summary)
				end
			end
		end
	end

	return {
		ok = true,
		error = nil,
		nextRecord = rec,
		completedJobs = completedJobs,
		progressedJobs = progressed,
	}
end

-- ============================================================================
-- Task G: Merge Preservation Helper (Advances Pre-Merge Work, Clears Stale Workers, Updates Gen)
-- ============================================================================

function ConstructionService.PreserveConstructionOnMerge(
	record: any,
	now: number,
	nextGeneration: number,
	deps: { ConstructionConfigV05: any, EconomyLedgerService: any?, EconomyConfigV05: any? }?
): { preservedCount: number, advancedWorkTotal: number }
	local preserved = 0
	local advancedTotal = 0
	if type(record) ~= "table" or type(record.kingdom) ~= "table" or type(record.kingdom.constructionJobs) ~= "table" then
		return { preservedCount = 0, advancedWorkTotal = 0 }
	end
	local cCfg = deps and deps.ConstructionConfigV05
	for _, job in ipairs(record.kingdom.constructionJobs) do
		if isJobActive(job) then
			-- Process elapsed work BEFORE workers are wiped by Merge!
			local lastAt = tonumber(job.lastProgressAt) or tonumber(job.createdAt) or now
			local elapsed = math.max(0, now - lastAt)
			local prevSpeed = tonumber(job.currentSpeed) or 0
			local done = elapsed * prevSpeed
			job.remainingWork = math.max(0, (tonumber(job.remainingWork) or 0) - done)
			-- R7 J1: Monotonic timestamp
			job.lastProgressAt = math.max(lastAt, now)
			advancedTotal += done

			-- Clear stale physical worker IDs (old workers deleted on Merge); preserve templates, paidCost, reservedCells!
			job.assignedWorkerIds = {}
			job.generation = nextGeneration
			-- Recompute speed for 0 workers under new generation
			if cCfg ~= nil then
				job.currentSpeed = if cCfg.ZERO_WORKER_PROGRESS_ENABLED == true
					then (tonumber(cCfg.ZERO_WORKER_BASE_SPEED) or 0.25)
					else 0
			end
			preserved += 1
		end
	end
	return { preservedCount = preserved, advancedWorkTotal = advancedTotal }
end

-- ============================================================================
-- Task H: Atomic Cancellation & Server-Authoritative Idempotent Refund
-- ============================================================================

function ConstructionService.CancelConstruction(
	adapter: any,
	req: {
		operationId: string,
		userId: number,
		expectedSessionId: string,
		expectedRevision: number,
		expectedGeneration: number,
		now: number,
		jobId: string,
	},
	deps: {
		ConstructionConfigV05: any,
		EconomyLedgerService: any,
		EconomyConfigV05: any,
		ProgressionResolver: any?,
		ProgressionConfigV05: any?,
	},
	coordinator: any?,
	modifierHook: ((any, string, number) -> number)?
): any
	local okReq, reqErr = validateFenceRequest(req)
	if not okReq then
		return { status = "DefinitiveFailure", reason = reqErr }
	end
	if type(req.jobId) ~= "string" or req.jobId == "" then
		return { status = "DefinitiveFailure", reason = "MissingJobId" }
	end

	local cCfg = deps.ConstructionConfigV05
	local Eco = deps.EconomyLedgerService
	local fp = "ConstructionCancel|" .. req.jobId

	local function execute(): any
		local key = getPlayerKey(req.userId)
		local abortReason: string? = nil
		local isDup = false
		local dupRec: any = nil
		local refundedMap: { [string]: number } = {}

		local ok, updated = pcall(function()
			return adapter:UpdateAsync(key, function(oldData: any): any?
				abortReason = nil
				isDup = false
				dupRec = nil
				refundedMap = {}
				local okSess, sessErr = validateSessionOwnership(oldData, req)
				if not okSess then
					abortReason = sessErr
					return nil
				end
				local rec = deepCopy(oldData)
				local op = rec.operations

				local foundLedger, existing = findReceiptAcrossLedgers(op, req.operationId)
				if existing ~= nil then
					if foundLedger == "rewardReceipts" and existing.kind == "ConstructionCancel" and existing.fingerprint == fp then
						isDup = true
						dupRec = rec
						return nil
					end
					abortReason = if foundLedger ~= "rewardReceipts"
						then "OperationIdLedgerCollision"
						else "OperationContentMismatch"
					return nil
				end
				if type(op.pendingIntents) == "table" and op.pendingIntents[req.operationId] ~= nil then
					abortReason = "IntentOperationIdCollision"
					return nil
				end

				local okRevGen, rgErr = validateRevisionAndGeneration(oldData, req)
				if not okRevGen then
					abortReason = rgErr
					return nil
				end

				local jobIdx: number? = nil
				local job: any = nil
				for idx, j in ipairs(rec.kingdom.constructionJobs or {}) do
					if type(j) == "table" and j.jobId == req.jobId then
						jobIdx = idx
						job = j
						break
					end
				end
				if not jobIdx or not job then
					abortReason = "ConstructionJobNotFound: iptal edilecek aktif inşaat bulunamadı"
					return nil
				end
				if not isJobActive(job) then
					abortReason = "JobNotCancellable: tamamlanmış veya iptal edilmiş iş tekrar iptal edilemez"
					return nil
				end

				-- Server-authoritative refund (provisional U07 ratio), never double-refunds!
				local ratio = math.clamp(tonumber(cCfg.CANCEL_REFUND_RATIO) or 0.50, 0, 1)
				if type(job.paidCost) == "table" and ratio > 0 then
					for _, resId in ipairs(NORMAL_RESOURCES) do
						local paid = tonumber(job.paidCost[resId]) or 0
						local ref = math.floor(paid * ratio)
						if ref > 0 then
							local cap = Eco.GetCapacity(rec, resId, deps, modifierHook)
							local cur = Eco.GetBalance(rec, resId)
							local addAmt = math.min(ref, math.max(0, cap - cur))
							if addAmt > 0 then
								rec.kingdom.resources[resId] = cur + addAmt
							end
							refundedMap[resId] = addAmt
						end
					end
				end

				-- Release workers, slot, and reserved cells; existing building & Keep are NEVER deleted!
				ConstructionService.ReleaseWorkersFromJob(rec, job)
				table.remove(rec.kingdom.constructionJobs, jobIdx)

				op.saveRevision = (tonumber(op.saveRevision) or 0) + 1
				op.rewardReceipts[req.operationId] = {
					operationId = req.operationId,
					kind = "ConstructionCancel",
					status = "Committed",
					source = "ConstructionService",
					fingerprint = fp,
					committedAt = req.now,
					revision = op.saveRevision,
				}
				return rec
			end)
		end)

		if isDup then
			return {
				status = "Committed",
				isDuplicate = true,
				newRevision = dupRec and dupRec.operations.saveRevision or req.expectedRevision,
				authoritativeRecord = dupRec,
			}
		end
		if abortReason ~= nil then
			return { status = "DefinitiveFailure", reason = abortReason }
		end
		if not ok or type(updated) ~= "table" then
			if coordinator then
				coordinator:SetUnknownState(req.userId, req.operationId, "DurableReward", tostring(updated))
			end
			return { status = "Unknown", reason = tostring(updated) }
		end
		return {
			status = "Committed",
			isDuplicate = false,
			newRevision = updated.operations.saveRevision,
			refunded = refundedMap,
			authoritativeRecord = deepCopy(updated),
		}
	end

	if coordinator then
		return coordinator:Run(req.userId, "DurableReward", req.operationId, execute)
	end
	return execute()
end

-- ============================================================================
-- Task J: Minimum Server-Authoritative Construction HUD Snapshot
-- ============================================================================

function ConstructionService.BuildConstructionHudSnapshot(
	record: any,
	now: number,
	deps: { ConstructionConfigV05: any, EconomyLedgerService: any?, EconomyConfigV05: any? },
	context: {
		verifiedEntitlements: { paidExtraConstructionSlots: number? }?,
		offlineCompletedJobs: { any }?,
	}?,
	modifierHook: ((any, string, number) -> number)?
): { [string]: any }
	local ctx = context or {}
	local totalSlots = ConstructionService.GetConstructionSlotCap(record, deps, ctx.verifiedEntitlements)
	local jobsOut = {}
	local usedSlots = 0
	local zeroBase = tonumber(deps.ConstructionConfigV05.ZERO_WORKER_BASE_SPEED) or 0.25

	for _, j in ipairs((type(record) == "table" and type(record.kingdom) == "table" and record.kingdom.constructionJobs) or {}) do
		if isJobActive(j) then
			usedSlots += 1
			local totalW = math.max(1, tonumber(j.totalWork) or 1)
			local lastAt = tonumber(j.lastProgressAt) or tonumber(j.createdAt) or now
			local speed = tonumber(j.currentSpeed) or ConstructionService.ComputeEffectiveSpeed(record, j, deps, ctx, modifierHook)
			local elapsed = math.max(0, now - lastAt)
			local estRemWork = math.max(0, (tonumber(j.remainingWork) or 0) - (elapsed * speed))
			local progressPct = math.clamp(1 - (estRemWork / totalW), 0, 1)
			local estRemSec = if speed > 0 then (estRemWork / speed) else math.huge
			local workerCount = countValidAssignedWorkers(record, j)
			local boostPct = if zeroBase > 0 and speed > zeroBase then ((speed / zeroBase) - 1) * 100 else 0

			table.insert(jobsOut, {
				jobId = j.jobId,
				buildingId = j.buildingId,
				definitionId = j.definitionId,
				jobType = j.jobType,
				targetLevel = j.targetLevel,
				slotIndex = j.slotIndex,
				status = j.status,
				progressPct = progressPct,
				estimatedRemainingSeconds = estRemSec,
				assignedWorkerCount = workerCount,
				assignedWorkerIds = deepCopy(j.assignedWorkerIds or {}),
				currentSpeed = speed,
				speedBoostPct = boostPct,
			})
		end
	end

	return {
		configVersion = deps.ConstructionConfigV05.CONFIG_VERSION,
		provisionalBalance = deps.ConstructionConfigV05.PROVISIONAL_UNAPPROVED == true,
		usedSlots = usedSlots,
		totalSlots = totalSlots,
		jobs = jobsOut,
		offlineCompletedJobs = deepCopy(ctx.offlineCompletedJobs or {}),
	}
end

return ConstructionService
