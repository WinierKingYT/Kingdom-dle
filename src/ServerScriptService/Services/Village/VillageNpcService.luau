-- ServerScriptService/Services/Village/VillageNpcService.luau
-- R7 (Tasks A–I, L): V0.5 Village Local Grid & 20x20 World Allocation Adapter (R10/R13 ready),
-- Atomic Plot Expansion (12x12 -> 20x20), Single-Authority Building/Worker/Per-Class Soldier Capacity
-- & Overcap Policy, Durable Timed NPC Training, Persistent Assignment Templates & Merge Refill Validator,
-- Worker Production Delivery / Path Failure Guard, G9.3 Move/Demolish/Dismiss, and Minimum HUD Snapshot.
-- Pure standalone module: zero require(), zero direct DataStoreService/MarketplaceService bindings,
-- NEVER imported by active Schema v7 runtime services until v8 activation gate.

local VillageNpcService = {}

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

-- ============================================================================
-- Task A: Village Local Grid, 20x20 World Reserve Registry (R10) & Wall Geometry (R13)
-- ============================================================================

function VillageNpcService.LocalToWorld(origin: { x: number, z: number }, localX: number, localZ: number, cellStuds: number?): (number, number)
	local step = if isFiniteNumber(cellStuds) and cellStuds > 0 then cellStuds else 1
	return origin.x + (localX * step), origin.z + (localZ * step)
end

function VillageNpcService.WorldToLocal(origin: { x: number, z: number }, worldX: number, worldZ: number, cellStuds: number?): (number, number)
	local step = if isFiniteNumber(cellStuds) and cellStuds > 0 then cellStuds else 1
	return math.floor(((worldX - origin.x) / step) + 0.5), math.floor(((worldZ - origin.z) / step) + 0.5)
end

-- R13 Sur/Kapı entegrasyon sözleşmesi (tam sur sistemi geliştirmez)
function VillageNpcService.BuildWallBoundaryContract(plotSize: number): {
	plotSize: number,
	minCoord: number,
	maxCoord: number,
	southGateCell: { x: number, z: number },
}
	local sz = math.clamp(math.floor(tonumber(plotSize) or 12), 12, 20)
	local half = math.floor(sz / 2)
	return {
		plotSize = sz,
		minCoord = -half,
		maxCoord = half - 1,
		southGateCell = { x = 0, z = half - 1 },
	}
end

-- R10 Dinamik Dünya tahsis adaptörü: ilk tahsiste 20x20 rezerv alanı ayırır; başka oyuncunun alanını ihlal etmez
function VillageNpcService.CreateWorldPlotReservationRegistry(reserveSize: number?)
	local rSize = math.max(20, math.floor(tonumber(reserveSize) or 20))
	local half = math.floor(rSize / 2)
	local reserves: { [number]: { userId: number, originX: number, originZ: number, minX: number, maxX: number, minZ: number, maxZ: number } } = {}

	local registry = {}

	function registry:ReservePlot(userId: number, originX: number, originZ: number): (boolean, string?)
		if not isPosInt(userId) or not isInt(originX) or not isInt(originZ) then
			return false, "InvalidPlotReserveRequest"
		end
		local minX, maxX = originX - half, originX + half - 1
		local minZ, maxZ = originZ - half, originZ + half - 1
		for otherUid, other in pairs(reserves) do
			if otherUid ~= userId then
				local overlapX = (minX <= other.maxX) and (maxX >= other.minX)
				local overlapZ = (minZ <= other.maxZ) and (maxZ >= other.minZ)
				if overlapX and overlapZ then
					return false, string.format("PlotReserveCollision: 20x20 rezerv alanı oyuncu %d ile çakışıyor", otherUid)
				end
			end
		end
		reserves[userId] = {
			userId = userId,
			originX = originX,
			originZ = originZ,
			minX = minX,
			maxX = maxX,
			minZ = minZ,
			maxZ = maxZ,
		}
		return true, nil
	end

	function registry:CanExpandWithinReserve(userId: number, targetPlotSize: number): (boolean, string?)
		local r = reserves[userId]
		if not r then
			return false, "PlotReserveNotFound"
		end
		if targetPlotSize > rSize then
			return false, "ExceedsReservedWorldFootprint"
		end
		return true, nil
	end

	function registry:GetReserve(userId: number)
		return deepCopy(reserves[userId])
	end

	function registry:ReleasePlot(userId: number)
		reserves[userId] = nil
	end

	return registry
end

-- ============================================================================
-- Task B: Atomic Village Plot Expansion (12x12 -> 14 -> 16 -> 18 -> 20)
-- ============================================================================

function VillageNpcService.ExpandVillagePlot(
	adapter: any,
	req: {
		operationId: string,
		userId: number,
		expectedSessionId: string,
		expectedRevision: number,
		expectedGeneration: number,
		now: number,
		targetPlotSize: number,
		worldRegistry: any?,
	},
	deps: {
		VillageConfigV05: any,
		EconomyLedgerService: any,
		EconomyConfigV05: any,
		ProgressionResolver: any,
		ProgressionConfigV05: any,
	},
	coordinator: any?
): any
	local okReq, reqErr = validateFenceRequest(req)
	if not okReq then
		return { status = "DefinitiveFailure", reason = reqErr }
	end
	local vCfg = deps.VillageConfigV05
	local Eco = deps.EconomyLedgerService
	local Resolver = deps.ProgressionResolver
	local pCfg = deps.ProgressionConfigV05

	local targetSz = tonumber(req.targetPlotSize)
	if not isPosInt(targetSz) or targetSz > (vCfg.MAX_PLOT_SIZE or 20) then
		return { status = "DefinitiveFailure", reason = "InvalidOrExceedsMaxPlotSize: maksimum köy boyutu 20x20" }
	end
	local tier = vCfg.EXPANSION_TIERS and vCfg.EXPANSION_TIERS[targetSz]
	if type(tier) ~= "table" or tier.contentId == nil then
		return { status = "DefinitiveFailure", reason = "UnknownExpansionTier: " .. tostring(targetSz) }
	end

	local fp = string.format("PlotExpand|%d", targetSz)

	local function execute(): any
		local key = getPlayerKey(req.userId)
		local abortReason: string? = nil
		local isDup = false
		local dupRec: any = nil

		local ok, updated = pcall(function()
			return adapter:UpdateAsync(key, function(oldData: any): any?
				abortReason = nil
				isDup = false
				dupRec = nil
				local okSess, sessErr = validateSessionOwnership(oldData, req)
				if not okSess then
					abortReason = sessErr
					return nil
				end
				local rec = deepCopy(oldData)
				local op = rec.operations

				local foundLedger, existing = findReceiptAcrossLedgers(op, req.operationId)
				if existing ~= nil then
					if foundLedger == "rewardReceipts" and existing.kind == "PlotExpand" and existing.fingerprint == fp then
						isDup = true
						dupRec = rec
						return nil
					end
					abortReason = if foundLedger ~= "rewardReceipts" then "OperationIdLedgerCollision" else "OperationContentMismatch"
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

				local curSize = math.max(12, math.floor(tonumber(rec.kingdom.plotSize) or 12))
				local curTier = vCfg.EXPANSION_TIERS[curSize]
				if not curTier or curTier.nextSize ~= targetSz then
					abortReason = string.format("InvalidExpansionStep: mevcut %dx%d alanından yalnız %sx%s kademesine geçilebilir", curSize, curSize, tostring(curTier and curTier.nextSize or "YOK"), tostring(curTier and curTier.nextSize or "YOK"))
					return nil
				end

				-- Check world 20x20 reserve if provided
				if type(req.worldRegistry) == "table" and type(req.worldRegistry.CanExpandWithinReserve) == "function" then
					local okRes, resErr = req.worldRegistry:CanExpandWithinReserve(req.userId, targetSz)
					if not okRes then
						abortReason = resErr
						return nil
					end
				end

				-- ProgressionResolver access check (Age-free Keep + Merge!)
				local acc = Resolver.EvaluateAccess(rec, tier.contentId, pCfg)
				if not acc.allowed then
					abortReason = acc.lockReason or "PlotExpansionLocked"
					return nil
				end

				-- Atomic spend + plotSize update in ONE UpdateAsync; existing localX/localZ & Keep untouched!
				local okSpend, spendErr = Eco.TrySpend(rec, tier.cost, deps.EconomyConfigV05)
				if not okSpend then
					abortReason = spendErr
					return nil
				end

				rec.kingdom.plotSize = targetSz
				op.saveRevision = (tonumber(op.saveRevision) or 0) + 1
				op.rewardReceipts[req.operationId] = {
					operationId = req.operationId,
					kind = "PlotExpand",
					status = "Committed",
					source = "VillageNpcService",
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
				wallBoundary = VillageNpcService.BuildWallBoundaryContract(dupRec and dupRec.kingdom.plotSize or targetSz),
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
			newPlotSize = updated.kingdom.plotSize,
			wallBoundary = VillageNpcService.BuildWallBoundaryContract(updated.kingdom.plotSize),
			newRevision = updated.operations.saveRevision,
			authoritativeRecord = deepCopy(updated),
		}
	end

	if coordinator then
		return coordinator:Run(req.userId, "DurableReward", req.operationId, execute)
	end
	return execute()
end

-- ============================================================================
-- Task C & D: Single-Authority Building, Worker, Per-Class Soldier & Production Capacities
-- ============================================================================

function VillageNpcService.ResolveProductionBuildingStats(
	building: any,
	deps: { VillageConfigV05: any },
	modifierHook: ((any, string, number) -> number)?,
	record: any?
): {
	buildingId: string,
	definitionId: string,
	resourceType: string,
	slotCap: number,
	gatherRatePerMin: number,
	carryCapacity: number,
}?
	if type(building) ~= "table" then
		return nil
	end
	local vCfg = deps.VillageConfigV05
	local def = vCfg.PRODUCTION_BUILDINGS and vCfg.PRODUCTION_BUILDINGS[building.definitionId]
	if type(def) ~= "table" then
		return nil
	end
	local lv = math.max(1, math.floor(tonumber(building.level) or 1))
	local slotCap = (def.baseSlots or 2) + math.floor((lv - 1) / 2) * (def.slotsPer2Levels or 1)
	local gatherRate = (def.baseGatherRatePerMin or 10) * (1 + (lv - 1) * (def.rateBonusPerLevel or 0.15))
	local carryCap = (def.baseCarryCapacity or 10) + (lv - 1) * (def.carryPerLevel or 3)

	if type(modifierHook) == "function" and record ~= nil then
		local okR, modR = pcall(modifierHook, record, "GatherRate_" .. tostring(def.resourceType), gatherRate)
		if okR and isFiniteNumber(modR) and modR >= 0 then
			gatherRate = modR
		end
	end

	return {
		buildingId = tostring(building.buildingId or ""),
		definitionId = tostring(building.definitionId),
		resourceType = tostring(def.resourceType),
		slotCap = slotCap,
		gatherRatePerMin = gatherRate,
		carryCapacity = carryCap,
	}
end

function VillageNpcService.ResolveNpcCapacities(
	record: any,
	deps: { VillageConfigV05: any, ProgressionResolver: any, ProgressionConfigV05: any },
	modifierHook: ((any, string, number) -> number)?
): {
	buildingCountUsed: number,
	buildingCountCap: number,
	specialBuildingCap: number,
	workerLiving: number,
	workerReservedTraining: number,
	workerCap: number,
	workerOvercap: boolean,
	soldiersByClass: { [string]: { living: number, reservedTraining: number, cap: number, overcap: boolean, unlocked: boolean } },
}
	local vCfg = deps.VillageConfigV05
	local progCaps = deps.ProgressionResolver.ResolveCapacities(record, deps.ProgressionConfigV05)
	local kingdom = if type(record) == "table" and type(record.kingdom) == "table" then record.kingdom else {}
	local keepLv = math.max(1, math.floor(tonumber(kingdom.keepLevel) or 1))

	local buildings = if type(kingdom.buildings) == "table" then kingdom.buildings else {}
	local cJobs = if type(kingdom.constructionJobs) == "table" then kingdom.constructionJobs else {}
	local tJobs = if type(kingdom.trainingJobs) == "table" then kingdom.trainingJobs else {}
	local workers = if type(kingdom.workers) == "table" then kingdom.workers else {}
	local soldiers = if type(kingdom.soldiers) == "table" then kingdom.soldiers else {}

	-- Building count includes active NewBuilding reservations
	local activeNewBuilds = 0
	for _, j in ipairs(cJobs) do
		if type(j) == "table" and j.jobType == "NewBuilding" and (j.status == "Queued" or j.status == "Building" or j.status == "Recoverable") then
			activeNewBuilds += 1
		end
	end

	-- Worker cap: BASE + Houses (bounded by keepLevel)
	local workerCap = tonumber(vCfg.BASE_WORKER_CAPACITY) or 2
	for _, b in ipairs(buildings) do
		if type(b) == "table" and b.definitionId == "House" then
			local lv = math.clamp(math.floor(tonumber(b.level) or 1), 1, keepLv)
			workerCap += (vCfg.HOUSE_WORKER_CAP_BASE or 2) + ((lv - 1) * (vCfg.HOUSE_WORKER_CAP_PER_LEVEL or 1))
		end
	end
	if type(modifierHook) == "function" then
		local okM, mVal = pcall(modifierHook, record, "WorkerCapacity", workerCap)
		if okM and isFiniteNumber(mVal) and mVal >= 0 then
			workerCap = math.floor(mVal)
		end
	end

	local workerLiving = 0
	for _, w in ipairs(workers) do
		if type(w) == "table" and w.dead ~= true then
			workerLiving += 1
		end
	end

	local workerReserved = 0
	local soldierReservedByClass: { [string]: number } = { Infantry = 0, Cavalry = 0, Archer = 0, Mage = 0 }
	for _, tj in ipairs(tJobs) do
		if type(tj) == "table" then
			local cls = tj.unitClass or tj.unitType
			if cls == "Worker" then
				workerReserved += 1
			elseif soldierReservedByClass[cls] ~= nil then
				soldierReservedByClass[cls] += 1
			end
		end
	end

	-- Per-class soldier capacity (strictly isolated: each military building adds ONLY to its own class!)
	local soldiersByClass: { [string]: { living: number, reservedTraining: number, cap: number, overcap: boolean, unlocked: boolean } } = {}
	for _, cls in ipairs(vCfg.SOLDIER_CLASSES or { "Infantry", "Cavalry", "Archer", "Mage" }) do
		local mDef = vCfg.MILITARY_BUILDINGS_BY_CLASS[cls]
		local clsCap = 0
		if type(mDef) == "table" then
			for _, b in ipairs(buildings) do
				if type(b) == "table" and b.definitionId == mDef.buildingId then
					local lv = math.clamp(math.floor(tonumber(b.level) or 1), 1, keepLv)
					clsCap += (mDef.baseCap or 4) + ((lv - 1) * (mDef.perLevel or 2))
				end
			end
		end
		local living = 0
		for _, s in ipairs(soldiers) do
			if type(s) == "table" and s.dead ~= true and (s.class == cls or s.unitType == cls) then
				living += 1
			end
		end
		local acc = deps.ProgressionResolver.EvaluateAccess(record, cls, deps.ProgressionConfigV05)
		local resv = soldierReservedByClass[cls] or 0
		soldiersByClass[cls] = {
			living = living,
			reservedTraining = resv,
			cap = clsCap,
			overcap = living > clsCap,
			unlocked = acc.allowed == true,
		}
	end

	return {
		buildingCountUsed = #buildings + activeNewBuilds,
		buildingCountCap = progCaps.buildingCountCap,
		specialBuildingCap = progCaps.specialBuildingCap,
		workerLiving = workerLiving,
		workerReservedTraining = workerReserved,
		workerCap = workerCap,
		workerOvercap = workerLiving > workerCap,
		soldiersByClass = soldiersByClass,
	}
end

-- ============================================================================
-- Task E: Durable Timed NPC Training (StartTraining & CompleteTraining)
-- ============================================================================

local function isVariantOwned(record: any, variantId: string, defaultVariantId: string): boolean
	if variantId == defaultVariantId then
		return true
	end
	local col = type(record) == "table" and type(record.profile) == "table" and record.profile.collection
	if type(col) ~= "table" then
		return false
	end
	local entry = col[variantId]
	if type(entry) == "table" then
		return isPosInt(entry.stage)
	end
	return entry == true or isPosInt(entry)
end

function VillageNpcService.StartTraining(
	adapter: any,
	req: {
		operationId: string,
		userId: number,
		expectedSessionId: string,
		expectedRevision: number,
		expectedGeneration: number,
		now: number,
		unitClass: string, -- "Worker" | "Infantry" | "Cavalry" | "Archer" | "Mage"
		variantId: string?,
		sourceBuildingId: string?,
	},
	deps: {
		VillageConfigV05: any,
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
	local vCfg = deps.VillageConfigV05
	local Eco = deps.EconomyLedgerService
	local Resolver = deps.ProgressionResolver
	local pCfg = deps.ProgressionConfigV05

	local tDef = vCfg.TRAINING_DEFS and vCfg.TRAINING_DEFS[req.unitClass]
	if type(tDef) ~= "table" then
		return { status = "DefinitiveFailure", reason = "UnknownTrainingClass: " .. tostring(req.unitClass) }
	end
	local variantId = if type(req.variantId) == "string" and req.variantId ~= "" then req.variantId else tDef.defaultVariantId
	local fp = string.format("TrainingStart|%s|%s|%s", req.unitClass, variantId, tostring(req.sourceBuildingId or ""))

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
					if foundLedger == "rewardReceipts" and existing.kind == "TrainingStart" and existing.fingerprint == fp then
						isDup = true
						dupRec = rec
						return nil
					end
					abortReason = if foundLedger ~= "rewardReceipts" then "OperationIdLedgerCollision" else "OperationContentMismatch"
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

				-- 1. Merge/class access via ProgressionResolver (Age-free!)
				if req.unitClass ~= "Worker" then
					local acc = Resolver.EvaluateAccess(rec, req.unitClass, pCfg)
					if not acc.allowed then
						abortReason = acc.lockReason or "SoldierClassLocked"
						return nil
					end
				end

				-- 2. Required military building check
				local trainingBuildingId = req.sourceBuildingId
				if type(tDef.requiredBuilding) == "string" then
					local foundB: any = nil
					for _, b in ipairs(rec.kingdom.buildings or {}) do
						if type(b) == "table" and b.definitionId == tDef.requiredBuilding then
							if trainingBuildingId == nil or b.buildingId == trainingBuildingId then
								foundB = b
								break
							end
						end
					end
					if not foundB then
						abortReason = "RequiredTrainingBuildingMissing: " .. tDef.requiredBuilding
						return nil
					end
					trainingBuildingId = tostring(foundB.buildingId)
				end

				-- 3. Server-authoritative variant ownership check (collection stage independent of legacy Age!)
				if not isVariantOwned(rec, variantId, tDef.defaultVariantId) then
					abortReason = "VariantNotOwned: sahip olunmayan varyant '" .. variantId .. "'"
					return nil
				end

				-- 4. Living + reserved training capacity & overcap check (per-class isolated!)
				local caps = VillageNpcService.ResolveNpcCapacities(rec, deps, modifierHook)
				if req.unitClass == "Worker" then
					if caps.workerLiving + caps.workerReservedTraining >= caps.workerCap then
						abortReason = string.format("WorkerCapacityFull: işçi kapasitesi dolu (%d+%d/%d)", caps.workerLiving, caps.workerReservedTraining, caps.workerCap)
						return nil
					end
				else
					local sc = caps.soldiersByClass[req.unitClass]
					if not sc or (sc.living + sc.reservedTraining >= sc.cap) then
						abortReason = string.format("ClassCapacityFull: %s kapasitesi dolu (%d+%d/%d)", req.unitClass, sc and sc.living or 0, sc and sc.reservedTraining or 0, sc and sc.cap or 0)
						return nil
					end
				end

				-- 5. Atomic cost spend + trainingJobs reservation in ONE UpdateAsync!
				local okSpend, spendErr = Eco.TrySpend(rec, tDef.cost, deps.EconomyConfigV05)
				if not okSpend then
					abortReason = spendErr
					return nil
				end

				local job: any = {
					jobId = "TJob:" .. req.operationId,
					completionId = "TComplete:" .. req.operationId,
					generation = rec.kingdom.generation,
					unitClass = req.unitClass,
					unitType = req.unitClass,
					variantId = variantId,
					sourceBuildingId = trainingBuildingId,
					paidCost = deepCopy(tDef.cost),
					startedAt = req.now,
					trainSeconds = tDef.trainSeconds,
					completesAt = req.now + tDef.trainSeconds,
					status = "Training",
				}
				table.insert(rec.kingdom.trainingJobs, job)
				op.saveRevision = (tonumber(op.saveRevision) or 0) + 1
				op.rewardReceipts[req.operationId] = {
					operationId = req.operationId,
					kind = "TrainingStart",
					status = "Committed",
					source = "VillageNpcService",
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

function VillageNpcService.CompleteTraining(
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
		currentWorldRunId: string?,
		onPostCommitNpcSpawn: ((any, any) -> (boolean, string?))?,
	},
	deps: {
		VillageConfigV05: any,
		KingdomMergeService: any?,
		ProgressionConfigV05: any?,
	},
	coordinator: any?
): any
	local okReq, reqErr = validateFenceRequest(req)
	if not okReq then
		return { status = "DefinitiveFailure", reason = reqErr }
	end
	if type(req.jobId) ~= "string" or req.jobId == "" or type(req.completionId) ~= "string" or req.completionId == "" then
		return { status = "DefinitiveFailure", reason = "MissingTrainingJobOrCompletionId" }
	end
	local fp = string.format("TrainingComplete|%s|%s", req.jobId, req.completionId)

	local function execute(): any
		local key = getPlayerKey(req.userId)
		local abortReason: string? = nil
		local isDup = false
		local dupRec: any = nil
		local createdNpc: any = nil
		local assignedTemplateId: string? = nil

		local ok, updated = pcall(function()
			return adapter:UpdateAsync(key, function(oldData: any): any?
				abortReason = nil
				isDup = false
				dupRec = nil
				createdNpc = nil
				assignedTemplateId = nil
				local okSess, sessErr = validateSessionOwnership(oldData, req)
				if not okSess then
					abortReason = sessErr
					return nil
				end
				local rec = deepCopy(oldData)
				local op = rec.operations

				local foundLedger, existing = findReceiptAcrossLedgers(op, req.operationId)
				if existing ~= nil then
					if foundLedger == "rewardReceipts" and existing.kind == "TrainingComplete" and existing.fingerprint == fp then
						isDup = true
						dupRec = rec
						return nil
					end
					abortReason = if foundLedger ~= "rewardReceipts" then "OperationIdLedgerCollision" else "OperationContentMismatch"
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
				for idx, j in ipairs(rec.kingdom.trainingJobs or {}) do
					if type(j) == "table" and j.jobId == req.jobId then
						jobIdx = idx
						job = j
						break
					end
				end
				if not jobIdx or not job then
					abortReason = "TrainingJobNotFound"
					return nil
				end
				if job.completionId ~= req.completionId then
					abortReason = "CompletionIdMismatch"
					return nil
				end
				if job.generation ~= nil and job.generation ~= rec.kingdom.generation then
					abortReason = "StaleTrainingGeneration"
					return nil
				end
				if req.now < (tonumber(job.completesAt) or 0) then
					abortReason = string.format("TrainingNotFinished: %d sn kaldı", math.ceil((tonumber(job.completesAt) or 0) - req.now))
					return nil
				end

				-- Create ONE physical NPC (ephemeral ID tied to current generation)
				local gen = rec.kingdom.generation
				if job.unitClass == "Worker" then
					local npc: any = {
						workerId = string.format("Worker_G%d_%s", gen, req.operationId),
						generation = gen,
						workerVariantId = job.variantId or "StandardWorker",
						state = "Idle",
					}
					table.insert(rec.kingdom.workers, npc)
					-- Task G: Auto-place newly trained worker into valid open saved template (zero free NPCs!)
					if type(deps.KingdomMergeService) == "table" and type(deps.KingdomMergeService.AssignNewlyTrainedNpc) == "function" then
						local okAsg, tplId = deps.KingdomMergeService.AssignNewlyTrainedNpc(
							rec,
							npc,
							deps.ProgressionConfigV05,
							function(tpl: any)
								return VillageNpcService.ValidateAssignmentTemplate(rec, tpl, req.currentWorldRunId, deps)
							end
						)
						if okAsg then
							assignedTemplateId = tplId
						end
					end
					createdNpc = deepCopy(npc)
				else
					local npc: any = {
						soldierId = string.format("Sol_G%d_%s", gen, req.operationId),
						generation = gen,
						class = job.unitClass,
						unitType = job.unitClass,
						soldierVariantId = job.variantId,
						autoEnabled = true,
						state = "Idle",
					}
					table.insert(rec.kingdom.soldiers, npc)
					createdNpc = deepCopy(npc)
				end

				table.remove(rec.kingdom.trainingJobs, jobIdx)
				op.saveRevision = (tonumber(op.saveRevision) or 0) + 1
				op.rewardReceipts[req.operationId] = {
					operationId = req.operationId,
					kind = "TrainingComplete",
					status = "Committed",
					source = "VillageNpcService",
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

		-- Physical NPC spawn failure NEVER rolls back durable DataStore commit!
		local rebuildFailed = false
		local rebuildError: string? = nil
		if type(req.onPostCommitNpcSpawn) == "function" then
			local spOk, spRes, spErr = pcall(req.onPostCommitNpcSpawn, deepCopy(updated), createdNpc)
			if not spOk or spRes ~= true then
				rebuildFailed = true
				rebuildError = tostring(if not spOk then spRes else (spErr or "PostCommitNpcSpawnFailed"))
				if coordinator then
					coordinator:SetUnknownState(req.userId, req.operationId, "TrainingPostCommitSpawn", rebuildError)
				end
			end
		end

		return {
			status = "Committed",
			isDuplicate = false,
			newRevision = updated.operations.saveRevision,
			npc = createdNpc,
			assignedTemplateId = assignedTemplateId,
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
-- Task F & G: Persistent Assignment Templates, World Validation & J3 Restoration Validator
-- ============================================================================

function VillageNpcService.ValidateAssignmentTemplate(
	record: any,
	tpl: any,
	currentWorldRunId: string?,
	deps: { VillageConfigV05: any }
): (boolean, string?)
	if type(tpl) ~= "table" or type(tpl.templateId) ~= "string" or tpl.templateId == "" then
		return false, "InvalidTemplate"
	end
	if tpl.resolutionState ~= nil and tpl.resolutionState ~= "Active" then
		return false, "TemplateNotActive: " .. tostring(tpl.resolutionState)
	end
	-- Reject cross-player targets
	if tpl.targetOwnerUserId ~= nil and record.userId ~= nil and tpl.targetOwnerUserId ~= record.userId then
		return false, "ForeignTargetOwnerRejected"
	end
	-- External world target: MUST match currentWorldRunId; NEVER silently rebind old world targets!
	if tpl.isExternalTarget == true then
		if type(currentWorldRunId) ~= "string" or currentWorldRunId == "" or tpl.targetWorldRunId ~= currentWorldRunId then
			return false, "ExternalWorldTargetMismatch"
		end
	end
	-- Village building target: verify building exists AND slotCap is not exceeded
	if type(tpl.targetBuildingId) == "string" and tpl.targetBuildingId ~= "" then
		local foundB: any = nil
		for _, b in ipairs((record.kingdom and record.kingdom.buildings) or {}) do
			if type(b) == "table" and b.buildingId == tpl.targetBuildingId then
				foundB = b
				break
			end
		end
		if not foundB then
			return false, "TargetBuildingMissing"
		end
		local pStats = VillageNpcService.ResolveProductionBuildingStats(foundB, deps)
		if pStats ~= nil then
			-- P2-F03: Aggregate ALL active templates + living workers targeting this same building!
			local totalAssignedOnBuilding = 0
			local seenWorkers: { [string]: boolean } = {}
			for _, otherTpl in ipairs((record.kingdom and record.kingdom.assignmentTemplates) or {}) do
				if type(otherTpl) == "table" and otherTpl.targetBuildingId == tpl.targetBuildingId and (otherTpl.resolutionState == nil or otherTpl.resolutionState == "Active") then
					for _, wid in ipairs(otherTpl.assignedWorkerIds or {}) do
						if not seenWorkers[wid] then
							seenWorkers[wid] = true
							totalAssignedOnBuilding += 1
						end
					end
				end
			end
			local desired = tonumber(tpl.desiredCount) or 1
			if desired > pStats.slotCap then
				return false, "DesiredExceedsProductionSlotCap"
			end
			if totalAssignedOnBuilding >= pStats.slotCap then
				return false, "ProductionBuildingSlotsFull"
			end
		end
	end
	return true, nil
end

function VillageNpcService.CreateOrUpdateAssignmentTemplate(
	record: any,
	spec: {
		templateId: string,
		role: string?,
		resourceType: string?,
		targetBuildingId: string?,
		targetId: string?,
		isExternalTarget: boolean?,
		targetWorldRunId: string?,
		unitClass: string?,
		variantPreference: string?,
		desiredCount: number?,
		autoRefill: boolean?,
	},
	currentWorldRunId: string?,
	deps: { VillageConfigV05: any }
): (boolean, string?)
	if type(record) ~= "table" or type(record.kingdom) ~= "table" or type(spec) ~= "table" or type(spec.templateId) ~= "string" or spec.templateId == "" then
		return false, "InvalidTemplateSpec"
	end
	local candidate = {
		templateId = spec.templateId,
		role = spec.role or "Worker",
		resourceType = spec.resourceType,
		targetBuildingId = spec.targetBuildingId,
		targetId = spec.targetId or spec.targetBuildingId,
		isExternalTarget = spec.isExternalTarget == true,
		targetWorldRunId = spec.targetWorldRunId,
		unitClass = spec.unitClass or "Worker",
		variantPreference = spec.variantPreference,
		desiredCount = math.max(1, math.floor(tonumber(spec.desiredCount) or 1)),
		autoRefill = spec.autoRefill ~= false,
		resolutionState = "Active",
		assignedWorkerIds = {},
	}
	local okVal, valErr = VillageNpcService.ValidateAssignmentTemplate(record, candidate, currentWorldRunId, deps)
	if not okVal then
		return false, valErr
	end

	record.kingdom.assignmentTemplates = record.kingdom.assignmentTemplates or {}
	for idx, existing in ipairs(record.kingdom.assignmentTemplates) do
		if type(existing) == "table" and existing.templateId == spec.templateId then
			candidate.assignedWorkerIds = deepCopy(existing.assignedWorkerIds or {})
			record.kingdom.assignmentTemplates[idx] = candidate
			return true, nil
		end
	end
	table.insert(record.kingdom.assignmentTemplates, candidate)
	return true, nil
end

function VillageNpcService.ReconcileTemplatesOnWorldJoin(
	record: any,
	currentWorldRunId: string,
	deps: { VillageConfigV05: any }
): { suspendedCount: number }
	local suspended = 0
	for _, tpl in ipairs((record.kingdom and record.kingdom.assignmentTemplates) or {}) do
		if type(tpl) == "table" and tpl.isExternalTarget == true and tpl.targetWorldRunId ~= currentWorldRunId then
			tpl.resolutionState = "SuspendedExternal"
			tpl.assignedWorkerIds = {}
			suspended += 1
		end
	end
	return { suspendedCount = suspended }
end

-- R7 J3 validator for R6 ConstructionService.ReleaseWorkersFromJob / UnassignWorkerFromJob
function VillageNpcService.CanRestoreWorkerToTemplate(
	record: any,
	templateId: string,
	worker: any,
	currentWorldRunId: string?,
	deps: { VillageConfigV05: any }
): boolean
	if type(record) ~= "table" or type(record.kingdom) ~= "table" or type(templateId) ~= "string" then
		return false
	end
	for _, tpl in ipairs(record.kingdom.assignmentTemplates or {}) do
		if type(tpl) == "table" and tpl.templateId == templateId then
			local okVal = VillageNpcService.ValidateAssignmentTemplate(record, tpl, currentWorldRunId, deps)
			if not okVal then
				return false
			end
			local desired = tonumber(tpl.desiredCount) or 1
			local assigned = if type(tpl.assignedWorkerIds) == "table" then #tpl.assignedWorkerIds else 0
			return assigned < desired
		end
	end
	return false
end

-- R12 paid-training auto-replenish contract hook (NEVER grants free NPCs!)
function VillageNpcService.BuildAutoReplenishTrainingRequest(record: any, template: any, deps: { VillageConfigV05: any }): (any?, string?)
	if type(template) ~= "table" or template.autoRefill ~= true then
		return nil, "AutoReplenishDisabled"
	end
	local unitClass = template.unitClass or "Worker"
	local tDef = deps.VillageConfigV05.TRAINING_DEFS and deps.VillageConfigV05.TRAINING_DEFS[unitClass]
	if type(tDef) ~= "table" then
		return nil, "UnknownUnitClass"
	end
	return {
		unitClass = unitClass,
		variantId = template.variantPreference or tDef.defaultVariantId,
		requiresPaidTraining = true,
		cost = deepCopy(tDef.cost),
		trainSeconds = tDef.trainSeconds,
	}, nil
end

-- ============================================================================
-- Task H: Worker Production Delivery (No Double-Deliver, No Gather While Building) & Path Guard
-- ============================================================================

function VillageNpcService.DeliverWorkerLoad(
	record: any,
	workerId: string,
	loadId: string,
	resourceId: string,
	rawAmount: number,
	deps: { EconomyLedgerService: any, EconomyConfigV05: any, ProgressionResolver: any, ProgressionConfigV05: any },
	opts: {
		deliveredLoadIds: { [string]: boolean }?,
		maxCarryCapacity: number?,
		worldContext: {
			worldRunId: string?,
			expectedWorldRunId: string?,
			chunkGeneration: number?,
			expectedChunkGeneration: number?,
			territoryOwnerUserId: number?,
			playerUserId: number?,
		}?,
	}?
): { ok: boolean, reason: string?, accepted: number, overflowLost: number, isDuplicate: boolean }
	if type(record) ~= "table" or type(record.kingdom) ~= "table" then
		return { ok = false, reason = "InvalidRecord", accepted = 0, overflowLost = 0, isDuplicate = false }
	end
	-- P2-F02: Mandatory loadId & mandatory dedup (NEVER bypass dedup when opts is omitted!)
	if type(loadId) ~= "string" or loadId == "" then
		return { ok = false, reason = "MissingLoadId", accepted = 0, overflowLost = 0, isDuplicate = false }
	end
	local dedupMap: { [string]: boolean }
	if type(opts) == "table" and type(opts.deliveredLoadIds) == "table" then
		dedupMap = opts.deliveredLoadIds
	else
		if type(record._deliveredLoadIds) ~= "table" then
			record._deliveredLoadIds = {}
		end
		dedupMap = record._deliveredLoadIds
	end
	if dedupMap[loadId] == true then
		return { ok = true, reason = nil, accepted = 0, overflowLost = 0, isDuplicate = true }
	end

	-- P2-F02: Carry capacity & R10/R11 world/chunk/territory ownership validation
	if type(opts) == "table" then
		if isFiniteNumber(opts.maxCarryCapacity) and rawAmount > opts.maxCarryCapacity then
			return { ok = false, reason = "LoadExceedsCarryCapacity", accepted = 0, overflowLost = 0, isDuplicate = false }
		end
		local wc = opts.worldContext
		if type(wc) == "table" then
			if wc.expectedWorldRunId ~= nil and wc.worldRunId ~= wc.expectedWorldRunId then
				return { ok = false, reason = "WorldRunIdMismatch", accepted = 0, overflowLost = 0, isDuplicate = false }
			end
			if wc.expectedChunkGeneration ~= nil and wc.chunkGeneration ~= wc.expectedChunkGeneration then
				return { ok = false, reason = "StaleChunkGenerationLoadRejected", accepted = 0, overflowLost = 0, isDuplicate = false }
			end
			if wc.territoryOwnerUserId ~= nil and wc.playerUserId ~= nil and wc.territoryOwnerUserId ~= wc.playerUserId then
				return { ok = false, reason = "ForeignTerritoryHarvestForbidden", accepted = 0, overflowLost = 0, isDuplicate = false }
			end
		end
	end

	local worker: any = nil
	for _, w in ipairs(record.kingdom.workers or {}) do
		if type(w) == "table" and w.workerId == workerId then
			worker = w
			break
		end
	end
	if not worker or worker.dead == true then
		return { ok = false, reason = "WorkerNotFoundOrDead", accepted = 0, overflowLost = 0, isDuplicate = false }
	end
	if (tonumber(worker.generation) or 0) ~= (tonumber(record.kingdom.generation) or 1) then
		return { ok = false, reason = "StaleWorkerGeneration", accepted = 0, overflowLost = 0, isDuplicate = false }
	end
	if worker.state == "Building" or worker.assignedConstructionJobId ~= nil then
		return { ok = false, reason = "WorkerBusyBuilding: inşaat işçisi aynı anda kaynak teslim edemez", accepted = 0, overflowLost = 0, isDuplicate = false }
	end

	local grant = deps.EconomyLedgerService.GrantProduction(record, resourceId, rawAmount, deps)
	if not grant.ok then
		return { ok = false, reason = grant.reason, accepted = 0, overflowLost = 0, isDuplicate = false }
	end

	dedupMap[loadId] = true
	return { ok = true, reason = nil, accepted = grant.accepted, overflowLost = grant.overflowLost, isDuplicate = false }
end

function VillageNpcService.HandleWorkerPathFailure(record: any, workerId: string, callbackGeneration: number): (boolean, string?)
	if type(record) ~= "table" or type(record.kingdom) ~= "table" then
		return false, "InvalidRecord"
	end
	if callbackGeneration ~= (tonumber(record.kingdom.generation) or 1) then
		return false, "StalePathCallbackIgnored"
	end
	for _, w in ipairs(record.kingdom.workers or {}) do
		if type(w) == "table" and w.workerId == workerId then
			w.state = "Idle"
			w.moveTarget = nil
			return true, nil
		end
	end
	return false, "WorkerNotFound"
end

-- ============================================================================
-- Task I: G9.3 Adapted Atomic MoveBuilding, DemolishBuilding & DismissNpc
-- ============================================================================

function VillageNpcService.MoveBuilding(
	adapter: any,
	req: {
		operationId: string,
		userId: number,
		expectedSessionId: string,
		expectedRevision: number,
		expectedGeneration: number,
		now: number,
		buildingId: string,
		newLocalX: number,
		newLocalZ: number,
	},
	deps: { ConstructionService: any, ConstructionConfigV05: any },
	coordinator: any?
): any
	local okReq, reqErr = validateFenceRequest(req)
	if not okReq then
		return { status = "DefinitiveFailure", reason = reqErr }
	end
	if type(req.buildingId) ~= "string" or req.buildingId == "" or not isInt(req.newLocalX) or not isInt(req.newLocalZ) then
		return { status = "DefinitiveFailure", reason = "InvalidMoveRequest" }
	end
	local fp = string.format("MoveBuilding|%s|%d|%d", req.buildingId, req.newLocalX, req.newLocalZ)

	local function execute(): any
		local key = getPlayerKey(req.userId)
		local abortReason: string? = nil
		local isDup = false
		local dupRec: any = nil

		local ok, updated = pcall(function()
			return adapter:UpdateAsync(key, function(oldData: any): any?
				abortReason = nil
				isDup = false
				dupRec = nil
				local okSess, sessErr = validateSessionOwnership(oldData, req)
				if not okSess then
					abortReason = sessErr
					return nil
				end
				local rec = deepCopy(oldData)
				local op = rec.operations

				local foundLedger, existing = findReceiptAcrossLedgers(op, req.operationId)
				if existing ~= nil then
					if foundLedger == "rewardReceipts" and existing.kind == "MoveBuilding" and existing.fingerprint == fp then
						isDup = true
						dupRec = rec
						return nil
					end
					abortReason = if foundLedger ~= "rewardReceipts" then "OperationIdLedgerCollision" else "OperationContentMismatch"
					return nil
				end
				local okRevGen, rgErr = validateRevisionAndGeneration(oldData, req)
				if not okRevGen then
					abortReason = rgErr
					return nil
				end

				local canMove, moveErr = deps.ConstructionService.CanMoveOrDemolishBuilding(rec, req.buildingId, "Move", deps)
				if not canMove then
					abortReason = moveErr
					return nil
				end

				local targetB: any = nil
				for _, b in ipairs(rec.kingdom.buildings or {}) do
					if type(b) == "table" and b.buildingId == req.buildingId then
						targetB = b
						break
					end
				end
				if not targetB then
					abortReason = "BuildingNotFound"
					return nil
				end

				local cCfg = deps.ConstructionConfigV05
				local bDef = cCfg.BUILDINGS and cCfg.BUILDINGS[targetB.definitionId]
				local w, h = if bDef then (bDef.footprintW or 2) else 2, if bDef then (bDef.footprintH or 2) else 2
				local plotSize = math.max(12, math.floor(tonumber(rec.kingdom.plotSize) or 12))
				local half = math.floor(plotSize / 2)
				local roadCells = cCfg.GetProtectedRoadCells(plotSize)

				-- Build occupied cell map excluding targetB itself (P2-F01: supports gx/gz AND localX/localZ!)
				local occ: { [string]: boolean } = {}
				for _, b in ipairs(rec.kingdom.buildings or {}) do
					if type(b) == "table" and b.buildingId ~= req.buildingId then
						local bx = if isInt(b.gx) then b.gx elseif isInt(b.localX) then b.localX else nil
						local bz = if isInt(b.gz) then b.gz elseif isInt(b.localZ) then b.localZ else nil
						if bx ~= nil and bz ~= nil then
							local oDef = cCfg.BUILDINGS and cCfg.BUILDINGS[b.definitionId]
							for _, c in ipairs(footprintCells(bx, bz, oDef and oDef.footprintW or 2, oDef and oDef.footprintH or 2)) do
								occ[cellKey(c.x, c.z)] = true
							end
						end
					end
				end
				for _, j in ipairs(rec.kingdom.constructionJobs or {}) do
					if type(j) == "table" and type(j.reservedCells) == "table" then
						for _, c in ipairs(j.reservedCells) do
							occ[cellKey(c.x, c.z)] = true
						end
					end
				end

				for _, c in ipairs(footprintCells(req.newLocalX, req.newLocalZ, w, h)) do
					if c.x < -half or c.x >= half or c.z < -half or c.z >= half then
						abortReason = "PlotBoundaryExceeded"
						return nil
					end
					if roadCells[cellKey(c.x, c.z)] then
						abortReason = "ProtectedRoadBlocked"
						return nil
					end
					if occ[cellKey(c.x, c.z)] then
						abortReason = "PlotCellOverlap"
						return nil
					end
				end

				targetB.gx = req.newLocalX
				targetB.gz = req.newLocalZ
				targetB.localX = req.newLocalX
				targetB.localZ = req.newLocalZ
				op.saveRevision = (tonumber(op.saveRevision) or 0) + 1
				op.rewardReceipts[req.operationId] = {
					operationId = req.operationId,
					kind = "MoveBuilding",
					status = "Committed",
					source = "VillageNpcService",
					fingerprint = fp,
					committedAt = req.now,
					revision = op.saveRevision,
				}
				return rec
			end)
		end)

		if isDup then
			return { status = "Committed", isDuplicate = true, newRevision = dupRec and dupRec.operations.saveRevision or req.expectedRevision, authoritativeRecord = dupRec }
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
		return { status = "Committed", isDuplicate = false, newRevision = updated.operations.saveRevision, authoritativeRecord = deepCopy(updated) }
	end

	if coordinator then
		return coordinator:Run(req.userId, "DurableReward", req.operationId, execute)
	end
	return execute()
end

function VillageNpcService.DemolishBuilding(
	adapter: any,
	req: {
		operationId: string,
		userId: number,
		expectedSessionId: string,
		expectedRevision: number,
		expectedGeneration: number,
		now: number,
		buildingId: string,
	},
	deps: { ConstructionService: any, ConstructionConfigV05: any? },
	coordinator: any?
): any
	local okReq, reqErr = validateFenceRequest(req)
	if not okReq then
		return { status = "DefinitiveFailure", reason = reqErr }
	end
	if type(req.buildingId) ~= "string" or req.buildingId == "" then
		return { status = "DefinitiveFailure", reason = "MissingBuildingId" }
	end
	local fp = "DemolishBuilding|" .. req.buildingId

	local function execute(): any
		local key = getPlayerKey(req.userId)
		local abortReason: string? = nil
		local isDup = false
		local dupRec: any = nil

		local ok, updated = pcall(function()
			return adapter:UpdateAsync(key, function(oldData: any): any?
				abortReason = nil
				isDup = false
				dupRec = nil
				local okSess, sessErr = validateSessionOwnership(oldData, req)
				if not okSess then
					abortReason = sessErr
					return nil
				end
				local rec = deepCopy(oldData)
				local op = rec.operations

				local foundLedger, existing = findReceiptAcrossLedgers(op, req.operationId)
				if existing ~= nil then
					if foundLedger == "rewardReceipts" and existing.kind == "DemolishBuilding" and existing.fingerprint == fp then
						isDup = true
						dupRec = rec
						return nil
					end
					abortReason = if foundLedger ~= "rewardReceipts" then "OperationIdLedgerCollision" else "OperationContentMismatch"
					return nil
				end
				local okRevGen, rgErr = validateRevisionAndGeneration(oldData, req)
				if not okRevGen then
					abortReason = rgErr
					return nil
				end

				-- Blocks Keep immutably AND blocks active construction
				local canDem, demErr = deps.ConstructionService.CanMoveOrDemolishBuilding(rec, req.buildingId, "Demolish", deps)
				if not canDem then
					abortReason = demErr
					return nil
				end

				-- Safe provisional protection: block demolishing a building with active trainingJobs on it!
				for _, tj in ipairs(rec.kingdom.trainingJobs or {}) do
					if type(tj) == "table" and tj.sourceBuildingId == req.buildingId then
						abortReason = "ActiveTrainingBlocksDemolish: aktif eğitim işi bulunan bina yıkılamaz"
						return nil
					end
				end

				local bIdx: number? = nil
				for idx, b in ipairs(rec.kingdom.buildings or {}) do
					if type(b) == "table" and b.buildingId == req.buildingId then
						bIdx = idx
						break
					end
				end
				if not bIdx then
					abortReason = "BuildingNotFound"
					return nil
				end

				-- Remove building; NEVER delete existing NPCs (overcap policy) and NEVER clip storage balances (U04)!
				table.remove(rec.kingdom.buildings, bIdx)

				-- Mark templates referencing demolished building as Unresolved & safely idle affected workers
				local invalidatedTplIds: { [string]: boolean } = {}
				for _, tpl in ipairs(rec.kingdom.assignmentTemplates or {}) do
					if type(tpl) == "table" and tpl.targetBuildingId == req.buildingId then
						tpl.resolutionState = "Unresolved"
						tpl.assignedWorkerIds = {}
						invalidatedTplIds[tpl.templateId] = true
					end
				end
				for _, w in ipairs(rec.kingdom.workers or {}) do
					if type(w) == "table" and invalidatedTplIds[w.assignedTemplateId] then
						w.assignedTemplateId = nil
						w.state = "Idle"
					end
				end

				op.saveRevision = (tonumber(op.saveRevision) or 0) + 1
				op.rewardReceipts[req.operationId] = {
					operationId = req.operationId,
					kind = "DemolishBuilding",
					status = "Committed",
					source = "VillageNpcService",
					fingerprint = fp,
					committedAt = req.now,
					revision = op.saveRevision,
				}
				return rec
			end)
		end)

		if isDup then
			return { status = "Committed", isDuplicate = true, newRevision = dupRec and dupRec.operations.saveRevision or req.expectedRevision, authoritativeRecord = dupRec }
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
		return { status = "Committed", isDuplicate = false, newRevision = updated.operations.saveRevision, authoritativeRecord = deepCopy(updated) }
	end

	if coordinator then
		return coordinator:Run(req.userId, "DurableReward", req.operationId, execute)
	end
	return execute()
end

function VillageNpcService.DismissNpc(
	adapter: any,
	req: {
		operationId: string,
		userId: number,
		expectedSessionId: string,
		expectedRevision: number,
		expectedGeneration: number,
		now: number,
		npcKind: string, -- "Worker" | "Soldier"
		npcId: string,
	},
	coordinator: any?
): any
	local okReq, reqErr = validateFenceRequest(req)
	if not okReq then
		return { status = "DefinitiveFailure", reason = reqErr }
	end
	if (req.npcKind ~= "Worker" and req.npcKind ~= "Soldier") or type(req.npcId) ~= "string" or req.npcId == "" then
		return { status = "DefinitiveFailure", reason = "InvalidDismissRequest" }
	end
	local fp = string.format("DismissNpc|%s|%s", req.npcKind, req.npcId)

	local function execute(): any
		local key = getPlayerKey(req.userId)
		local abortReason: string? = nil
		local isDup = false
		local dupRec: any = nil

		local ok, updated = pcall(function()
			return adapter:UpdateAsync(key, function(oldData: any): any?
				abortReason = nil
				isDup = false
				dupRec = nil
				local okSess, sessErr = validateSessionOwnership(oldData, req)
				if not okSess then
					abortReason = sessErr
					return nil
				end
				local rec = deepCopy(oldData)
				local op = rec.operations

				local foundLedger, existing = findReceiptAcrossLedgers(op, req.operationId)
				if existing ~= nil then
					if foundLedger == "rewardReceipts" and existing.kind == "DismissNpc" and existing.fingerprint == fp then
						isDup = true
						dupRec = rec
						return nil
					end
					abortReason = if foundLedger ~= "rewardReceipts" then "OperationIdLedgerCollision" else "OperationContentMismatch"
					return nil
				end
				local okRevGen, rgErr = validateRevisionAndGeneration(oldData, req)
				if not okRevGen then
					abortReason = rgErr
					return nil
				end

				local removed = false
				if req.npcKind == "Worker" then
					for idx, w in ipairs(rec.kingdom.workers or {}) do
						if type(w) == "table" and w.workerId == req.npcId then
							table.remove(rec.kingdom.workers, idx)
							removed = true
							break
						end
					end
					if removed then
						for _, tpl in ipairs(rec.kingdom.assignmentTemplates or {}) do
							if type(tpl) == "table" and type(tpl.assignedWorkerIds) == "table" then
								for i = #tpl.assignedWorkerIds, 1, -1 do
									if tpl.assignedWorkerIds[i] == req.npcId then
										table.remove(tpl.assignedWorkerIds, i)
									end
								end
							end
						end
						for _, cj in ipairs(rec.kingdom.constructionJobs or {}) do
							if type(cj) == "table" and type(cj.assignedWorkerIds) == "table" then
								for i = #cj.assignedWorkerIds, 1, -1 do
									if cj.assignedWorkerIds[i] == req.npcId then
										table.remove(cj.assignedWorkerIds, i)
									end
								end
							end
						end
					end
				else
					for idx, s in ipairs(rec.kingdom.soldiers or {}) do
						if type(s) == "table" and (s.soldierId == req.npcId or s.id == req.npcId) then
							table.remove(rec.kingdom.soldiers, idx)
							removed = true
							break
						end
					end
				end

				if not removed then
					abortReason = "NpcNotFoundForDismiss"
					return nil
				end

				op.saveRevision = (tonumber(op.saveRevision) or 0) + 1
				op.rewardReceipts[req.operationId] = {
					operationId = req.operationId,
					kind = "DismissNpc",
					status = "Committed",
					source = "VillageNpcService",
					fingerprint = fp,
					committedAt = req.now,
					revision = op.saveRevision,
				}
				return rec
			end)
		end)

		if isDup then
			return { status = "Committed", isDuplicate = true, newRevision = dupRec and dupRec.operations.saveRevision or req.expectedRevision, authoritativeRecord = dupRec }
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
		return { status = "Committed", isDuplicate = false, newRevision = updated.operations.saveRevision, authoritativeRecord = deepCopy(updated) }
	end

	if coordinator then
		return coordinator:Run(req.userId, "DurableReward", req.operationId, execute)
	end
	return execute()
end

-- ============================================================================
-- Task L: Minimum Server-Authoritative Village & NPC HUD Snapshot
-- ============================================================================

function VillageNpcService.BuildVillageHudSnapshot(
	record: any,
	now: number,
	deps: {
		VillageConfigV05: any,
		ProgressionResolver: any,
		ProgressionConfigV05: any,
		EconomyLedgerService: any?,
		EconomyConfigV05: any?,
	},
	modifierHook: ((any, string, number) -> number)?
): { [string]: any }
	local vCfg = deps.VillageConfigV05
	local curSize = math.max(12, math.floor(tonumber(record.kingdom and record.kingdom.plotSize) or 12))
	local curTier = vCfg.EXPANSION_TIERS[curSize]
	local nextExp: any = nil
	if curTier and curTier.nextSize then
		local nxtTier = vCfg.EXPANSION_TIERS[curTier.nextSize]
		local acc = deps.ProgressionResolver.EvaluateAccess(record, nxtTier.contentId, deps.ProgressionConfigV05)
		nextExp = {
			targetSize = curTier.nextSize,
			allowed = acc.allowed,
			lockReason = acc.lockReason,
			cost = deepCopy(nxtTier.cost),
		}
	end

	local trainingOut = {}
	for _, tj in ipairs((record.kingdom and record.kingdom.trainingJobs) or {}) do
		if type(tj) == "table" then
			table.insert(trainingOut, {
				jobId = tj.jobId,
				unitClass = tj.unitClass or tj.unitType,
				variantId = tj.variantId,
				remainingSeconds = math.max(0, (tonumber(tj.completesAt) or now) - now),
			})
		end
	end

	local prodOut = {}
	for _, b in ipairs((record.kingdom and record.kingdom.buildings) or {}) do
		local ps = VillageNpcService.ResolveProductionBuildingStats(b, deps, modifierHook, record)
		if ps ~= nil then
			table.insert(prodOut, ps)
		end
	end

	local activeTpl, suspendedTpl = 0, 0
	for _, tpl in ipairs((record.kingdom and record.kingdom.assignmentTemplates) or {}) do
		if type(tpl) == "table" then
			if tpl.resolutionState == nil or tpl.resolutionState == "Active" then
				activeTpl += 1
			else
				suspendedTpl += 1
			end
		end
	end

	return {
		configVersion = vCfg.CONFIG_VERSION,
		provisionalBalance = vCfg.PROVISIONAL_UNAPPROVED == true,
		plotSize = curSize,
		wallBoundary = VillageNpcService.BuildWallBoundaryContract(curSize),
		nextExpansion = nextExp,
		capacities = VillageNpcService.ResolveNpcCapacities(record, deps, modifierHook),
		trainingJobs = trainingOut,
		productionBuildings = prodOut,
		templateCounts = { active = activeTpl, suspended = suspendedTpl },
	}
end

return VillageNpcService
