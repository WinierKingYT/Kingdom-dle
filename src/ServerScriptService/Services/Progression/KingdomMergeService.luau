-- ServerScriptService/Services/Progression/KingdomMergeService.luau
-- R4 (Tasks C, D, E, F, G): Atomic Keep upgrade job reservation/completion, Persistent-Kingdom Partial-Reset
-- Merge built on R3 DurableSettlement/MutationCoordinator/fencing, Post-Merge NPC assignment template refill
-- (U03 #12), External World ownership preservation & 600s Merge protection adapter, and server-authoritative
-- HUD snapshot ViewModel.
-- Pure standalone module: zero require(), zero DataStoreService/MarketplaceService bindings,
-- NEVER imported by active Schema v7 runtime services until v8 activation gate.

local KingdomMergeService = {}

local NORMAL_RESOURCES = { "Wood", "Stone", "Food", "Gold", "Iron" }

local PRESERVED_SECTIONS_SUMMARY = {
	"KingdomId",
	"KeepLevel",
	"VillageBuildingsAndLocalCoords",
	"PlotSizeWallAndGates",
	"SkillTree",
	"ShardsAndCollectionsAndStages",
	"ActiveRaceKingXPAndEquipment",
	"DungeonPityAchievementsAndMonuments",
	"NpcAssignmentAndArmyTemplates",
	"ConstructionJobsAndRemainingWork",
	"BuffInventoryAndActiveBuffRemainingTime",
	"PaidAndProtectedMigrationPendingRewards",
	"SameWorldExternalOwnerships",
}

local RESET_SECTIONS_SUMMARY = {
	"NormalResourcesZeroed(Wood/Stone/Food/Gold/Iron)",
	"PhysicalWorkersReplacedWith2Starters",
	"PhysicalSoldiersZeroed(0)",
	"NpcTrainingJobsCancelledNoRefund",
	"NormalPendingResourceRewardsReset(MixedSplitOnMerge)",
	"NpcAndKingdomGenerationIncremented",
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

-- Strict R3.4 fence validation reused identically for Keep upgrade & Merge atomic mutations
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
	local op = oldData.operations
	local fence = op.sessionFence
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

-- ============================================================================
-- Task E: NPC Generation Fence & Post-Merge Assignment Template Refill (U03 #12)
-- ============================================================================

function KingdomMergeService.ValidateNpcGeneration(npcGeneration: number, currentKingdomGeneration: number): (boolean, string?)
	if not isPosInt(npcGeneration) or not isPosInt(currentKingdomGeneration) then
		return false, "InvalidNpcGeneration"
	end
	if npcGeneration ~= currentKingdomGeneration then
		return false, string.format("StaleNpcGeneration: eski nesil NPC emri reddedildi (%d ~= %d)", npcGeneration, currentKingdomGeneration)
	end
	return true, nil
end

local function templatePriorityIndex(tpl: any, priorityList: { string }): number
	local resType = if type(tpl) == "table" and type(tpl.resourceType) == "string" then tpl.resourceType else nil
	for idx, key in ipairs(priorityList) do
		if resType == key then
			return idx
		end
	end
	-- "OtherSaved" bucket (last in priority list)
	return #priorityList
end

-- Places physical workers ONLY into existing valid, active, open-slot saved templates in strict U03 #12 order:
-- Food -> Wood -> Stone -> Iron -> OtherSaved. Never creates new templates; unassigned workers stay Idle.
function KingdomMergeService.AssignWorkersToSavedTemplates(
	workers: { any },
	assignmentTemplates: { any },
	cfg: any,
	validTargetChecker: ((any) -> boolean)?
): {
	assignedCount: number,
	idleCount: number,
	skippedInvalidCount: number,
	assignments: { { workerId: string, templateId: string, resourceType: string? } },
}
	local priorityList = (cfg and cfg.ASSIGNMENT_REFILL_PRIORITY) or { "Food", "Wood", "Stone", "Iron", "OtherSaved" }
	local result = {
		assignedCount = 0,
		idleCount = 0,
		skippedInvalidCount = 0,
		assignments = {} :: { { workerId: string, templateId: string, resourceType: string? } },
	}

	-- Reset stale physical worker references on saved templates (preserving template definitions!)
	local candidates: { { idx: number, prio: number, tpl: any } } = {}
	for idx, tpl in ipairs(assignmentTemplates) do
		if type(tpl) == "table" and (tpl.role == nil or tpl.role == "Worker") then
			tpl.assignedWorkerIds = {}
			local isActive = (tpl.resolutionState == nil or tpl.resolutionState == "Active")
			-- P2-F03: External templates MUST NEVER be assigned without an explicit validTargetChecker confirming target validity!
			local targetOk: boolean
			if type(validTargetChecker) == "function" then
				targetOk = (validTargetChecker(tpl) == true)
			elseif tpl.isExternalTarget == true then
				targetOk = false
			else
				targetOk = true
			end
			local desired = tonumber(tpl.desiredCount) or 1
			if isActive and targetOk and desired >= 1 then
				table.insert(candidates, {
					idx = idx,
					prio = templatePriorityIndex(tpl, priorityList),
					tpl = tpl,
				})
			else
				result.skippedInvalidCount += 1
			end
		end
	end

	-- Deterministic sort: U03 #12 priority first, then original template order
	table.sort(candidates, function(a, b)
		if a.prio ~= b.prio then
			return a.prio < b.prio
		end
		return a.idx < b.idx
	end)

	-- Assign each worker into the highest-priority open slot
	for _, w in ipairs(workers) do
		if type(w) == "table" then
			local placed = false
			for _, cand in ipairs(candidates) do
				local tpl = cand.tpl
				local desired = tonumber(tpl.desiredCount) or 1
				if #tpl.assignedWorkerIds < desired then
					table.insert(tpl.assignedWorkerIds, w.workerId)
					w.assignedTemplateId = tpl.templateId
					w.assignedResourceType = tpl.resourceType
					w.targetId = tpl.targetId
					w.state = "Assigned"
					table.insert(result.assignments, {
						workerId = w.workerId,
						templateId = tpl.templateId,
						resourceType = tpl.resourceType,
					})
					result.assignedCount += 1
					placed = true
					break
				end
			end
			if not placed then
				w.assignedTemplateId = nil
				w.assignedResourceType = nil
				w.targetId = nil
				w.state = "Idle"
				result.idleCount += 1
			end
		end
	end

	return result
end

-- R7 integration hook: assigns a newly trained worker into the highest-priority open saved template slot
function KingdomMergeService.AssignNewlyTrainedNpc(
	record: any,
	newWorker: { workerId: string, generation: number, [string]: any },
	cfg: any,
	validTargetChecker: ((any) -> boolean)?
): (boolean, string?)
	if type(record) ~= "table" or type(record.kingdom) ~= "table" then
		return false, "InvalidRecord"
	end
	local okGen, genErr = KingdomMergeService.ValidateNpcGeneration(newWorker.generation, record.kingdom.generation)
	if not okGen then
		return false, genErr
	end
	local priorityList = (cfg and cfg.ASSIGNMENT_REFILL_PRIORITY) or { "Food", "Wood", "Stone", "Iron", "OtherSaved" }
	local templates = if type(record.kingdom.assignmentTemplates) == "table" then record.kingdom.assignmentTemplates else {}

	local candidates: { { idx: number, prio: number, tpl: any } } = {}
	for idx, tpl in ipairs(templates) do
		if type(tpl) == "table" and (tpl.role == nil or tpl.role == "Worker") then
			local isActive = (tpl.resolutionState == nil or tpl.resolutionState == "Active")
			-- P2-F03: External templates MUST NEVER be assigned without an explicit validTargetChecker confirming target validity!
			local targetOk: boolean
			if type(validTargetChecker) == "function" then
				targetOk = (validTargetChecker(tpl) == true)
			elseif tpl.isExternalTarget == true then
				targetOk = false
			else
				targetOk = true
			end
			local desired = tonumber(tpl.desiredCount) or 1
			local assigned = if type(tpl.assignedWorkerIds) == "table" then tpl.assignedWorkerIds else {}
			if isActive and targetOk and #assigned < desired then
				table.insert(candidates, { idx = idx, prio = templatePriorityIndex(tpl, priorityList), tpl = tpl })
			end
		end
	end
	table.sort(candidates, function(a, b)
		if a.prio ~= b.prio then
			return a.prio < b.prio
		end
		return a.idx < b.idx
	end)

	if #candidates == 0 then
		newWorker.state = "Idle"
		return false, "NoOpenSavedTemplateSlot"
	end
	local chosen = candidates[1].tpl
	if type(chosen.assignedWorkerIds) ~= "table" then
		chosen.assignedWorkerIds = {}
	end
	table.insert(chosen.assignedWorkerIds, newWorker.workerId)
	newWorker.assignedTemplateId = chosen.templateId
	newWorker.assignedResourceType = chosen.resourceType
	newWorker.targetId = chosen.targetId
	newWorker.state = "Assigned"
	return true, chosen.templateId
end

-- ============================================================================
-- Task F: External World Ownership Preservation & 600s Merge Protection (A08)
-- ============================================================================

-- Compatibility adapter preserving same-server external ownerships across Merge (R11/R13/R15 integration point).
function KingdomMergeService.CreateExternalWorldMergeAdapter(initialState: {
	conqueredTerritories: { [string]: { ownerUserId: number, generation: number } }?,
	externalCamps: { [string]: { ownerUserId: number, generation: number } }?,
	externalDefenseTowers: { [string]: { ownerUserId: number, generation: number } }?,
	forwardBarracks: { [string]: { ownerUserId: number, generation: number } }?,
	ancientCitadelOwnerUserId: number?,
}?)
	local world = deepCopy(initialState or {})
	world.conqueredTerritories = world.conqueredTerritories or {}
	world.externalCamps = world.externalCamps or {}
	world.externalDefenseTowers = world.externalDefenseTowers or {}
	world.forwardBarracks = world.forwardBarracks or {}

	local adapter = {}

	function adapter:OnPlayerMergedSameWorld(userId: number, newGeneration: number): {
		territoriesPreserved: number,
		campsPreserved: number,
		towersPreserved: number,
		forwardBarracksPreserved: number,
		citadelPreserved: boolean,
	}
		local summary = {
			territoriesPreserved = 0,
			campsPreserved = 0,
			towersPreserved = 0,
			forwardBarracksPreserved = 0,
			citadelPreserved = (world.ancientCitadelOwnerUserId == userId),
		}
		for _, t in pairs(world.conqueredTerritories) do
			if t.ownerUserId == userId then
				t.generation = newGeneration
				summary.territoriesPreserved += 1
			end
		end
		for _, c in pairs(world.externalCamps) do
			if c.ownerUserId == userId then
				c.generation = newGeneration
				summary.campsPreserved += 1
			end
		end
		for _, tw in pairs(world.externalDefenseTowers) do
			if tw.ownerUserId == userId then
				tw.generation = newGeneration
				summary.towersPreserved += 1
			end
		end
		for _, fb in pairs(world.forwardBarracks) do
			if fb.ownerUserId == userId then
				fb.generation = newGeneration
				summary.forwardBarracksPreserved += 1
			end
		end
		return summary
	end

	function adapter:GetSnapshot()
		return deepCopy(world)
	end

	return adapter
end

-- Persistent timestamp-based 600s Merge protection evaluator (NEVER restarts on logout/login!)
function KingdomMergeService.EvaluateMergeProtection(record: any, now: number): {
	active: boolean,
	remainingSeconds: number,
	mergeProtectionUntil: number,
	blocksNewNpcRaids: boolean,
	blocksNewConquests: boolean,
}
	local untilTs = if type(record) == "table" and type(record.kingdom) == "table"
		then (tonumber(record.kingdom.mergeProtectionUntil) or 0)
		else 0
	local curNow = if isNonNegNum(now) then now else 0
	local rem = math.max(0, untilTs - curNow)
	local active = rem > 0
	return {
		active = active,
		remainingSeconds = rem,
		mergeProtectionUntil = untilTs,
		blocksNewNpcRaids = active,
		blocksNewConquests = active,
	}
end

-- R13 Raid integration hook
function KingdomMergeService.CanStartNpcRaidOnPlayer(record: any, now: number): (boolean, string?)
	local prot = KingdomMergeService.EvaluateMergeProtection(record, now)
	if prot.active then
		return false, string.format("MergeProtectionActive: %d sn boyunca yeni NPC baskını engelli", math.ceil(prot.remainingSeconds))
	end
	return true, nil
end

-- R11 Conquest integration hook
function KingdomMergeService.CanStartNewConquest(record: any, now: number): (boolean, string?)
	local prot = KingdomMergeService.EvaluateMergeProtection(record, now)
	if prot.active then
		return false, string.format("MergeProtectionActive: %d sn boyunca yeni fetih kısıtlı", math.ceil(prot.remainingSeconds))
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

local function buildKeepStartFingerprint(targetLevel: number, cost: { [string]: number }?): string
	local parts = { "KeepUpgradeStart", "target=" .. tostring(targetLevel) }
	if type(cost) == "table" then
		for _, resId in ipairs(NORMAL_RESOURCES) do
			if isFiniteNumber(cost[resId]) and cost[resId] > 0 then
				table.insert(parts, resId .. "=" .. tostring(cost[resId]))
			end
		end
	end
	return table.concat(parts, "|")
end

local function buildKeepCompleteFingerprint(jobId: string): string
	return "KeepUpgradeComplete|jobId=" .. tostring(jobId)
end

-- ============================================================================
-- Task C: Atomic Keep Upgrade Reservation & Completion (R6-ready, R5 G1/G3 hardened)
-- ============================================================================

function KingdomMergeService.StartKeepUpgrade(
	adapter: any,
	req: { [string]: any },
	deps: { ProgressionResolver: any, ProgressionConfigV05: any, EconomyLedgerService: any?, EconomyConfigV05: any? },
	coordinator: any?
): any
	local okReq, reqErr = validateFenceRequest(req)
	if not okReq then
		return { status = "DefinitiveFailure", reason = reqErr }
	end
	local Resolver = deps.ProgressionResolver
	local cfg = deps.ProgressionConfigV05
	local EcoLedger = deps.EconomyLedgerService
	local ecoCfg = deps.EconomyConfigV05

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

				-- R5 G1: Cross-ledger & pendingIntents collision + content fingerprint verification
				local foundLedger, existing = findReceiptAcrossLedgers(op, req.operationId)
				if existing ~= nil then
					if foundLedger ~= "rewardReceipts" then
						abortReason = "OperationIdLedgerCollision: aynı operationId farklı makbuz defterinde kayıtlı"
						return nil
					end
					if existing.kind ~= "KeepUpgradeStart" then
						abortReason = "OperationContentMismatch: aynı operationId farklı işlem türüyle kayıtlı"
						return nil
					end
					-- Verify requested targetLevel matches stored receipt fingerprint if specified
					if req.targetLevel ~= nil then
						local lvDef = cfg.KEEP_LEVELS and cfg.KEEP_LEVELS[req.targetLevel]
						local reqFp = buildKeepStartFingerprint(req.targetLevel, lvDef and lvDef.cost)
						if existing.fingerprint ~= reqFp then
							abortReason = "OperationContentMismatch: aynı operationId farklı Kale yükseltme içeriğiyle tekrarlandı"
							return nil
						end
					end
					isDup = true
					dupRec = rec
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

				local job, jobErr = Resolver.BuildKeepUpgradeJobRequest(rec, req.operationId, req.now, cfg)
				if not job then
					abortReason = jobErr or "KeepUpgradeNotAllowed"
					return nil
				end
				if req.targetLevel ~= nil and job.targetLevel ~= req.targetLevel then
					abortReason = "TargetLevelMismatch: istenen Kale seviyesi mevcut sıradaki hedefle uyuşmuyor"
					return nil
				end

				-- R5 G1: Deduct cost atomically ONCE via shared EconomyLedgerService when available
				if type(EcoLedger) == "table" and type(EcoLedger.TrySpend) == "function" then
					local okSpend, spendErr = EcoLedger.TrySpend(rec, job.paidCost, ecoCfg)
					if not okSpend then
						abortReason = spendErr or "InsufficientResourcesForKeepUpgrade"
						return nil
					end
				else
					for _, resId in ipairs(NORMAL_RESOURCES) do
						local need = job.paidCost[resId]
						if isFiniteNumber(need) and need > 0 then
							local bal = tonumber(rec.kingdom.resources[resId]) or 0
							if bal < need then
								abortReason = "InsufficientResource: " .. resId
								return nil
							end
						end
					end
					for _, resId in ipairs(NORMAL_RESOURCES) do
						local need = job.paidCost[resId]
						if isFiniteNumber(need) and need > 0 then
							rec.kingdom.resources[resId] = (tonumber(rec.kingdom.resources[resId]) or 0) - need
						end
					end
				end

				local fp = buildKeepStartFingerprint(job.targetLevel, job.paidCost)
				table.insert(rec.kingdom.constructionJobs, job)
				op.saveRevision = (tonumber(op.saveRevision) or 0) + 1
				op.rewardReceipts[req.operationId] = {
					operationId = req.operationId,
					kind = "KeepUpgradeStart",
					status = "Committed",
					source = "KingdomMergeService",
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
			-- R5 G1: NEVER bypass Unknown security gate on ambiguous adapter errors!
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

function KingdomMergeService.CompleteKeepUpgradeJob(
	adapter: any,
	req: { [string]: any },
	deps: { ProgressionResolver: any, ProgressionConfigV05: any },
	coordinator: any?
): any
	local okReq, reqErr = validateFenceRequest(req)
	if not okReq then
		return { status = "DefinitiveFailure", reason = reqErr }
	end
	if type(req.jobId) ~= "string" or req.jobId == "" then
		return { status = "DefinitiveFailure", reason = "MissingJobId" }
	end
	local Resolver = deps.ProgressionResolver
	local cfg = deps.ProgressionConfigV05
	local expectedFp = buildKeepCompleteFingerprint(req.jobId)

	local function execute(): any
		local key = getPlayerKey(req.userId)
		local abortReason: string? = nil
		local isDup = false
		local dupRec: any = nil
		local newKeepLv: number? = nil

		local ok, updated = pcall(function()
			return adapter:UpdateAsync(key, function(oldData: any): any?
				abortReason = nil
				isDup = false
				dupRec = nil
				newKeepLv = nil
				local okSess, sessErr = validateSessionOwnership(oldData, req)
				if not okSess then
					abortReason = sessErr
					return nil
				end
				local rec = deepCopy(oldData)
				local op = rec.operations

				-- R5 G1: Cross-ledger & pendingIntents collision + content fingerprint verification
				local foundLedger, existing = findReceiptAcrossLedgers(op, req.operationId)
				if existing ~= nil then
					if foundLedger == "rewardReceipts" and existing.kind == "KeepUpgradeComplete" and existing.fingerprint == expectedFp then
						isDup = true
						dupRec = rec
						return nil
					end
					abortReason = if foundLedger ~= "rewardReceipts"
						then "OperationIdLedgerCollision: aynı operationId farklı makbuz defterinde kayıtlı"
						else "OperationContentMismatch: aynı operationId farklı işlem türü veya jobId ile tekrarlandı"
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

				local jobIdx: number? = nil
				local job: any = nil
				for idx, j in ipairs(rec.kingdom.constructionJobs) do
					if type(j) == "table" and j.jobId == req.jobId and j.jobType == "KeepUpgrade" then
						jobIdx = idx
						job = j
						break
					end
				end
				if not jobIdx or not job then
					abortReason = "KeepUpgradeJobNotFound"
					return nil
				end

				-- R6 Task E: NEVER trust a bare boolean alone! Verify completionId, generation, and real remainingWork!
				if req.completionId ~= nil and job.completionId ~= nil and req.completionId ~= job.completionId then
					abortReason = "CompletionIdMismatch: geçersiz completionId"
					return nil
				end
				if cfg.ENABLED_IN_PRODUCTION == true and type(deps.ConstructionService) ~= "table" then
					abortReason = "R6ConstructionVerificationRequired: R6 inşaat servisi olmadan canlı tamamlama yasak"
					return nil
				end

				-- Authoritative remainingWork check (even if a forged boolean is set on the job!)
				local remWork = tonumber(job.remainingWork) or 0
				if remWork > 0 then
					local lastAt = tonumber(job.lastProgressAt) or tonumber(job.createdAt) or req.now
					local elapsed = math.max(0, req.now - lastAt)
					local speed = tonumber(job.currentSpeed) or 1.0
					remWork = math.max(0, remWork - (elapsed * speed))
					if remWork > 0 then
						abortReason = string.format("ConstructionNotFinished: Kale yükseltme kalan iş %.2f > 0", remWork)
						return nil
					end
				end

				local keepCap = Resolver.GetKeepLevelCap(rec.profile.mergeCount, cfg)
				local curKeep = tonumber(rec.kingdom.keepLevel) or 1
				if job.targetLevel ~= curKeep + 1 or job.targetLevel > keepCap then
					abortReason = "InvalidKeepUpgradeTargetLevel"
					return nil
				end

				rec.kingdom.keepLevel = job.targetLevel
				for _, b in ipairs(rec.kingdom.buildings) do
					if type(b) == "table" and b.definitionId == "Keep" then
						b.level = job.targetLevel
					end
				end
				table.remove(rec.kingdom.constructionJobs, jobIdx)

				op.saveRevision = (tonumber(op.saveRevision) or 0) + 1
				op.rewardReceipts[req.operationId] = {
					operationId = req.operationId,
					kind = "KeepUpgradeComplete",
					status = "Committed",
					source = "KingdomMergeService",
					fingerprint = expectedFp,
					committedAt = req.now,
					revision = op.saveRevision,
				}
				newKeepLv = job.targetLevel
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
			-- R5 G1: NEVER bypass Unknown security gate on ambiguous adapter errors!
			if coordinator then
				coordinator:SetUnknownState(req.userId, req.operationId, "DurableReward", tostring(updated))
			end
			return { status = "Unknown", reason = tostring(updated) }
		end
		return {
			status = "Committed",
			isDuplicate = false,
			newKeepLevel = newKeepLv,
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
-- Task D: Shared Merge Preview & Atomic Persistent-Kingdom Partial-Reset Merge
-- ============================================================================

-- Single authoritative evaluator shared identically by Preview (Task G) and CommitPersistentMerge (Task D)!
function KingdomMergeService.BuildMergePreview(
	record: any,
	context: {
		confirmed: boolean?,
		activeConflictReason: string?,
		isUnknownBlocked: boolean?,
	}?,
	deps: { ProgressionResolver: any, ProgressionConfigV05: any }
): {
	canMerge: boolean,
	currentMerge: number,
	targetMerge: number?,
	currentKeepLevel: number,
	keepLevelCap: number,
	nextKeepLevelCap: number?,
	goldCost: number,
	currentGold: number,
	requirements: { { id: string, label: string, current: any, target: any, met: boolean } },
	preservedSections: { string },
	resetSections: { string },
	protectionSeconds: number,
	lockReason: string?,
	provisionalBalance: boolean,
}
	local ctx = context or {}
	local Resolver = deps.ProgressionResolver
	local cfg = deps.ProgressionConfigV05
	local maxM = tonumber(cfg.MAX_MERGE) or 3

	local curMerge = if type(record) == "table" and type(record.profile) == "table"
		then (tonumber(record.profile.mergeCount) or 0)
		else 0
	local curKeep = if type(record) == "table" and type(record.kingdom) == "table"
		then (tonumber(record.kingdom.keepLevel) or 1)
		else 1
	local curGold = if type(record) == "table" and type(record.kingdom) == "table" and type(record.kingdom.resources) == "table"
		then (tonumber(record.kingdom.resources.Gold) or 0)
		else 0
	local keepCap = Resolver.GetKeepLevelCap(curMerge, cfg)
	local reqs = {}
	local canMerge = true
	local lockReason: string? = nil

	local function addReq(id: string, label: string, cur: any, target: any, met: boolean, failMsg: string)
		table.insert(reqs, { id = id, label = label, current = cur, target = target, met = met })
		if not met then
			canMerge = false
			if not lockReason then
				lockReason = failMsg
			end
		end
	end

	if curMerge >= maxM then
		addReq("MaxMerge", string.format("Merge < %d", maxM), curMerge, maxM, false, "MaxMergeReached: Merge 3 maksimum seviyedir (Merge 4 yok)")
		return {
			canMerge = false,
			currentMerge = curMerge,
			targetMerge = nil,
			currentKeepLevel = curKeep,
			keepLevelCap = keepCap,
			nextKeepLevelCap = nil,
			goldCost = 0,
			currentGold = curGold,
			requirements = reqs,
			preservedSections = deepCopy(PRESERVED_SECTIONS_SUMMARY),
			resetSections = deepCopy(RESET_SECTIONS_SUMMARY),
			protectionSeconds = cfg.MERGE_PROTECTION_SECONDS or 600,
			lockReason = lockReason,
			provisionalBalance = cfg.PROVISIONAL_UNAPPROVED == true,
		}
	end

	local targetMerge = curMerge + 1
	local nextTier = cfg.MERGE_TIERS and cfg.MERGE_TIERS[targetMerge]
	local reqKeep = if nextTier and isFiniteNumber(nextTier.requiredKeepLevel) then nextTier.requiredKeepLevel else keepCap
	local goldCost = if nextTier and isFiniteNumber(nextTier.mergeCostGold) then nextTier.mergeCostGold else 10000
	local nextKeepCap = if nextTier and isFiniteNumber(nextTier.keepLevelCap) then nextTier.keepLevelCap else keepCap

	addReq(
		"KeepCapReached",
		string.format("Kale Lv.%d tavanına ulaş", reqKeep),
		curKeep,
		reqKeep,
		curKeep >= reqKeep,
		string.format("KeepCapNotReached: Merge %d için Kale Lv.%d gerekli (Mevcut: Lv.%d)", targetMerge, reqKeep, curKeep)
	)
	addReq(
		"GoldCost",
		string.format("%d Altın (geçici U01)", goldCost),
		math.floor(curGold),
		goldCost,
		curGold >= goldCost,
		string.format("InsufficientGold: %d Altın gerekli (Mevcut: %d)", goldCost, math.floor(curGold))
	)

	local hasPendingIntents = type(record) == "table"
		and type(record.operations) == "table"
		and type(record.operations.pendingIntents) == "table"
		and next(record.operations.pendingIntents) ~= nil
	addReq(
		"NoPendingIntents",
		"Bekleyen dayanıklı işlem olmamalı",
		not hasPendingIntents,
		true,
		not hasPendingIntents,
		"PendingIntentsMustBeSettledBeforeMerge: çözülmemiş dayanıklı işlemler tamamlanmadan Merge yapılamaz"
	)

	local noConflict = (ctx.activeConflictReason == nil or ctx.activeConflictReason == "")
	addReq(
		"NoActiveConflict",
		"Aktif raid/encounter/dungeon/duel/fetih engeli yok",
		noConflict,
		true,
		noConflict,
		"ActiveConflictBlocksMerge: " .. tostring(ctx.activeConflictReason)
	)

	local notUnknown = (ctx.isUnknownBlocked ~= true)
	addReq(
		"NoUnknownTransaction",
		"Belirsiz (Unknown) işlem yok",
		notUnknown,
		true,
		notUnknown,
		"UnknownOperationBlocksMerge: belirsiz işlem doğrulanmadan Merge yapılamaz"
	)

	if ctx.confirmed ~= nil then
		addReq(
			"ExplicitConfirmation",
			"Açık kullanıcı onayı",
			ctx.confirmed == true,
			true,
			ctx.confirmed == true,
			"MergeConfirmationRequired: açık kullanıcı onayı gerekli"
		)
	end

	return {
		canMerge = canMerge,
		currentMerge = curMerge,
		targetMerge = targetMerge,
		currentKeepLevel = curKeep,
		keepLevelCap = keepCap,
		nextKeepLevelCap = nextKeepCap,
		goldCost = goldCost,
		currentGold = curGold,
		requirements = reqs,
		preservedSections = deepCopy(PRESERVED_SECTIONS_SUMMARY),
		resetSections = deepCopy(RESET_SECTIONS_SUMMARY),
		protectionSeconds = cfg.MERGE_PROTECTION_SECONDS or 600,
		lockReason = lockReason,
		provisionalBalance = cfg.PROVISIONAL_UNAPPROVED == true,
	}
end

-- Atomic Persistent-Kingdom Partial-Reset Merge (Tasks D, E, F)
function KingdomMergeService.CommitPersistentMerge(
	adapter: any,
	req: {
		operationId: string,
		userId: number,
		expectedSessionId: string,
		expectedRevision: number,
		expectedGeneration: number,
		now: number,
		confirmed: boolean,
		activeConflictChecker: ((number) -> (boolean, string?))?,
		validTargetChecker: ((any) -> boolean)?,
		externalWorldAdapter: any?,
		onPostCommitRebuild: ((any) -> (boolean, string?))?,
	},
	deps: { DurableSettlement: any, ProgressionResolver: any, ProgressionConfigV05: any },
	coordinator: any?
): any
	local okReq, reqErr = validateFenceRequest(req)
	if not okReq then
		return { status = "DefinitiveFailure", reason = reqErr }
	end
	if req.confirmed ~= true then
		return { status = "DefinitiveFailure", reason = "MergeConfirmationRequired: açık kullanıcı onayı gerekli" }
	end

	local DS = deps.DurableSettlement
	local cfg = deps.ProgressionConfigV05

	local function execute(): any
		-- R5 G2: Active combat/raid conflict check runs INSIDE coordinator critical section (zero TOCTOU race!)
		local activeConflictReason: string? = nil
		if type(req.activeConflictChecker) == "function" then
			local hasConflict, reason = req.activeConflictChecker(req.userId)
			if hasConflict then
				activeConflictReason = reason or "Aktif savaş/karşılaşma engeli"
				return { status = "DefinitiveFailure", reason = "ActiveConflictBlocksMerge: " .. tostring(activeConflictReason) }
			end
		end

		local key = getPlayerKey(req.userId)
		local abortReason: string? = nil
		local isDup = false
		local dupRecord: any = nil
		local refillReport: any = nil
		local pendingPolicyReport: any = nil

		local ok, updated = pcall(function()
			return adapter:UpdateAsync(key, function(oldData: any): any?
				abortReason = nil
				isDup = false
				dupRecord = nil
				refillReport = nil
				pendingPolicyReport = nil

				local okSess, sessErr = validateSessionOwnership(oldData, req)
				if not okSess then
					abortReason = sessErr
					return nil
				end

				local rec = deepCopy(oldData)
				local op = rec.operations

				-- Idempotent dedup: same Merge operationId NEVER applies twice or double-charges Gold!
				if type(op.recentTransitions) == "table" then
					for _, trId in ipairs(op.recentTransitions) do
						if trId == req.operationId then
							isDup = true
							dupRecord = rec
							return nil
						end
					end
				end

				local okRevGen, rgErr = validateRevisionAndGeneration(oldData, req)
				if not okRevGen then
					abortReason = rgErr
					return nil
				end

				-- Re-evaluate authoritative Merge preconditions using the EXACT same Preview evaluator!
				local preview = KingdomMergeService.BuildMergePreview(rec, {
					confirmed = req.confirmed,
					activeConflictReason = activeConflictReason,
					isUnknownBlocked = false,
				}, deps)
				if not preview.canMerge or not preview.targetMerge then
					abortReason = preview.lockReason or "MergePreconditionsNotMet"
					return nil
				end

				-- Deduct Gold fee verification already passed in preview; zero ALL 5 normal resources (zero starter bundle!)
				rec.kingdom.resources = { Wood = 0, Stone = 0, Food = 0, Gold = 0, Iron = 0 }

				-- Cancel NPC training queues without refund (U03 #11); constructionJobs are PRESERVED!
				rec.kingdom.trainingJobs = {}

				-- Filter pending rewards (U03 #9: NormalResource reset, SplitOnMerge splits, Paid/Migration/Shard preserved)
				local pRes = DS.ApplyMergePendingRewardPolicy(rec.kingdom.pendingRewards)
				rec.kingdom.pendingRewards = pRes.nextPendingRewards
				pendingPolicyReport = {
					removedCount = pRes.removedCount,
					splitCount = pRes.splitCount,
					preservedCount = pRes.preservedCount,
				}

				-- Advance Merge & Kingdom/NPC generation (invalidating all stale NPC IDs & callbacks!)
				rec.profile.mergeCount = preview.targetMerge
				local nextGen = (tonumber(rec.kingdom.generation) or 1) + 1
				rec.kingdom.generation = nextGen

				-- R6 Task G: Preserve active constructionJobs across Merge (advance pre-Merge work, clear stale workers, update gen!)
				if type(deps.ConstructionService) == "table" and type(deps.ConstructionService.PreserveConstructionOnMerge) == "function" then
					deps.ConstructionService.PreserveConstructionOnMerge(rec, req.now, nextGen, deps)
				elseif type(rec.kingdom.constructionJobs) == "table" then
					for _, cJob in ipairs(rec.kingdom.constructionJobs) do
						if type(cJob) == "table" and (cJob.generation ~= nil or cJob.assignedWorkerIds ~= nil) then
							local lastAt = tonumber(cJob.lastProgressAt) or tonumber(cJob.createdAt) or req.now
							local elapsed = math.max(0, req.now - lastAt)
							local prevSpeed = tonumber(cJob.currentSpeed) or 0
							if isFiniteNumber(cJob.remainingWork) then
								cJob.remainingWork = math.max(0, cJob.remainingWork - (elapsed * prevSpeed))
							end
							cJob.lastProgressAt = req.now
							cJob.assignedWorkerIds = {}
							cJob.generation = nextGen
						end
					end
				end

				-- Remove all physical soldiers (0) & replace physical workers with EXACTLY 2 starter workers (R01-03)
				rec.kingdom.soldiers = {}
				local newWorkers = {}
				local starterCount = tonumber(cfg.POST_MERGE_STARTER_WORKERS) or 2
				for i = 1, starterCount do
					table.insert(newWorkers, {
						workerId = string.format("Worker_G%d_%d", nextGen, i),
						generation = nextGen,
						workerVariantId = "StandardWorker",
						state = "Idle",
					})
				end

				-- Task E: Assign 2 starter workers ONLY to existing valid saved templates by U03 #12 priority
				refillReport = KingdomMergeService.AssignWorkersToSavedTemplates(
					newWorkers,
					rec.kingdom.assignmentTemplates,
					cfg,
					req.validTargetChecker
				)
				rec.kingdom.workers = newWorkers

				-- Task F: Persistent 600s Merge protection timestamp (R07-10)
				local protSec = tonumber(cfg.MERGE_PROTECTION_SECONDS) or 600
				rec.kingdom.mergeProtectionUntil = req.now + protSec

				table.insert(op.recentTransitions, req.operationId)
				if #op.recentTransitions > 32 then
					table.remove(op.recentTransitions, 1)
				end
				op.saveRevision = (tonumber(op.saveRevision) or 0) + 1
				return rec
			end)
		end)

		if isDup then
			return {
				status = "Committed",
				isDuplicate = true,
				newRevision = dupRecord and dupRecord.operations.saveRevision or req.expectedRevision,
				authoritativeRecord = dupRecord,
			}
		end
		if abortReason ~= nil then
			return { status = "DefinitiveFailure", reason = abortReason }
		end
		if not ok or type(updated) ~= "table" then
			-- Fail-closed to Unknown: player stays frozen until reconciled!
			if coordinator then
				coordinator:SetUnknownState(req.userId, req.operationId, "Merge", tostring(updated))
			end
			return { status = "Unknown", reason = tostring(updated) }
		end

		-- R5 G2: Execute external world adapter AND post-commit RAM rebuild BEFORE calling RecordSyncedState!
		-- Durable DataStore commit is NEVER rolled back; if either sync fails, lock conflicting mutations until rebuilt!
		local externalSummary: any = nil
		local rebuildFailed = false
		local rebuildError: string? = nil

		if type(req.externalWorldAdapter) == "table" and type(req.externalWorldAdapter.OnPlayerMergedSameWorld) == "function" then
			local extOk, extRes = pcall(function()
				return req.externalWorldAdapter:OnPlayerMergedSameWorld(req.userId, updated.kingdom.generation)
			end)
			if extOk then
				externalSummary = extRes
			else
				rebuildFailed = true
				rebuildError = "ExternalWorldSyncFailed: " .. tostring(extRes)
			end
		end

		if type(req.onPostCommitRebuild) == "function" then
			local rbOk, rbRes, rbErr = pcall(req.onPostCommitRebuild, deepCopy(updated))
			if not rbOk or rbRes ~= true then
				rebuildFailed = true
				local errMsg = tostring(if not rbOk then rbRes else (rbErr or "PostCommitRebuildFailed"))
				rebuildError = if rebuildError then (rebuildError .. "; " .. errMsg) else errMsg
			end
		end

		local mutationsBlockedUntilRebuild = false
		if rebuildFailed then
			if coordinator then
				coordinator:SetUnknownState(req.userId, req.operationId, "MergePostCommitRebuild", tostring(rebuildError))
				mutationsBlockedUntilRebuild = true
			end
		else
			if coordinator and type(coordinator.RecordSyncedState) == "function" then
				coordinator:RecordSyncedState(req.userId, updated.operations.saveRevision, updated.kingdom.generation)
			end
		end

		return {
			status = "Committed",
			isDuplicate = false,
			newMergeCount = updated.profile.mergeCount,
			newGeneration = updated.kingdom.generation,
			newRevision = updated.operations.saveRevision,
			mergeProtectionUntil = updated.kingdom.mergeProtectionUntil,
			refillReport = refillReport,
			pendingPolicyReport = pendingPolicyReport,
			externalWorldSummary = externalSummary,
			rebuildFailed = rebuildFailed,
			rebuildError = rebuildError,
			requiresRebuildFromAuthoritative = rebuildFailed,
			mutationsBlockedUntilRebuild = mutationsBlockedUntilRebuild,
			authoritativeRecord = deepCopy(updated),
		}
	end

	if coordinator then
		return coordinator:Run(req.userId, "Merge", req.operationId, execute)
	end
	return execute()
end

-- ============================================================================
-- Task G: Server-Authoritative Minimum HUD Snapshot Contract
-- ============================================================================

function KingdomMergeService.BuildProgressionHudSnapshot(
	record: any,
	context: {
		now: number,
		activeConflictReason: string?,
		isUnknownBlocked: boolean?,
	},
	deps: { ProgressionResolver: any, ProgressionConfigV05: any }
): { [string]: any }
	local Resolver = deps.ProgressionResolver
	local cfg = deps.ProgressionConfigV05
	local caps = Resolver.ResolveCapacities(record, cfg)
	local keepUpgrade = Resolver.EvaluateKeepUpgrade(record, cfg)
	local mergePreview = KingdomMergeService.BuildMergePreview(record, {
		confirmed = nil, -- preview omits confirmation requirement failure
		activeConflictReason = context.activeConflictReason,
		isUnknownBlocked = context.isUnknownBlocked,
	}, deps)
	local protection = KingdomMergeService.EvaluateMergeProtection(record, context.now)
	local nextGoal = Resolver.GetNextProgressionGoal(record, cfg)

	return {
		configVersion = cfg.CONFIG_VERSION,
		provisionalBalance = cfg.PROVISIONAL_UNAPPROVED == true,
		keepLevel = caps.keepLevel,
		mergeCount = caps.mergeCount,
		keepLevelCap = caps.keepLevelCap,
		nextKeepUpgrade = keepUpgrade,
		mergePreview = mergePreview,
		mergeProtection = protection,
		capacities = caps,
		nextGoal = nextGoal,
		requiresExplicitMergeConfirmation = true,
	}
end

return KingdomMergeService
