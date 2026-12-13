--!strict
-- TerritoryConquestService.luau
-- R11 + P3-G0: Authoritative battle-verified PvE territory conquest (zero forged
-- booleans), ProgressionResolver + R9 territory cap, timed external construction
-- with atomic R5 spend & ownershipGeneration fencing, bandit counterattack loss
-- without zero-guard auto-loss, same-world Merge preservation, and real R3
-- SessionFenceRejoin-backed 300s rejoin bridge.
-- Pure standalone module (0 require(), 0 direct DataStoreService bindings).

local TerritoryConquestService = {}

local function isFiniteNumber(v: any): boolean
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

function TerritoryConquestService.CreateTerritoryState(world: any, cfg: { [string]: any }): { [string]: any }
	return {
		worldRunId = world and world.worldRunId or "",
		cfg = cfg,
		chunkOwnership = {}, -- [chunkId] = { ownerUserId, conqueredAt, battleId, ownershipGeneration, guardUnitIds }
		externalStructures = {}, -- [chunkId] = { structure, ... }
		externalConstructionJobs = {}, -- [jobId] = { jobId, chunkId, ownerUserId, ownershipGeneration, structureType, soldierClass, startedAt, completesAt, status, operationId }
		conquestBattlesProcessed = {}, -- [battleId] = { winnerUserId, chunkId, resolvedAt }
		buildOpsProcessed = {}, -- [operationId] = structureId or jobId
		rejoinReservations = {}, -- [userId] = { userId, worldRunId, originSessionId, disconnectedAt, expiresAt, productionActive }
		nextStructureId = 1,
		nextOwnershipGen = 1,
		nextJobId = 1,
	}
end

function TerritoryConquestService.GetOwnedTerritoryCount(tState: any, userId: number): number
	local count = 0
	for _, info in pairs(tState.chunkOwnership) do
		if info.ownerUserId == userId then
			count += 1
		end
	end
	return count
end

function TerritoryConquestService.GetOwnedChunks(tState: any, userId: number): { string }
	local out = {}
	for cid, info in pairs(tState.chunkOwnership) do
		if info.ownerUserId == userId then
			table.insert(out, cid)
		end
	end
	table.sort(out)
	return out
end

-- P3-G0: Authoritative territory cap from R4 ProgressionResolver + optional R9 modifier (NEVER from caller!)
function TerritoryConquestService.ResolveAuthoritativeTerritoryCap(
	tState: any,
	record: any,
	deps: {
		ProgressionResolver: any?,
		ProgressionConfigV05: any?,
		ModifierServiceV05: any?,
		ModifierConfigV05: any?,
	}?
): number
	local baseCap: number
	if deps and deps.ProgressionResolver and deps.ProgressionConfigV05 and record then
		local caps = deps.ProgressionResolver.ResolveCapacities(record, deps.ProgressionConfigV05)
		baseCap = (caps and caps.territoryCap) or tState.cfg.BASE_TERRITORY_CAP
	else
		local mergeCount = (record and record.profile and record.profile.mergeCount) or 0
		baseCap = tState.cfg.BASE_TERRITORY_CAP + mergeCount * tState.cfg.TERRITORY_CAP_PER_MERGE
	end
	if deps and deps.ModifierServiceV05 and deps.ModifierConfigV05 and record then
		local eval = deps.ModifierServiceV05.EvaluateStat(baseCap, "territoryCap", record, "VillageEconomy", nil, deps)
		if type(eval) == "table" and isFiniteNumber(eval.finalValue) then
			return math.max(1, math.floor(eval.finalValue))
		end
	end
	return math.max(1, math.floor(baseCap))
end

function TerritoryConquestService.CanHarvestChunkResource(
	world: any,
	tState: any,
	chunkId: string,
	userId: number
): (boolean, string?)
	local chunk = world and world.chunks and world.chunks[chunkId]
	if not chunk then
		return false, "ChunkNotFound"
	end
	if chunk.isCitadel then
		return false, "CitadelNoHarvest"
	end
	if chunk.ownerUserId ~= nil and chunk.ownerUserId ~= userId then
		return false, "OwnedByAnotherPlayer"
	end
	if chunk.villageOwnerUserId ~= nil and chunk.villageOwnerUserId ~= userId then
		return false, "AnotherPlayersVillage"
	end
	local rejoin = tState and tState.rejoinReservations and tState.rejoinReservations[userId]
	if rejoin and not rejoin.productionActive then
		return false, "DisconnectedZeroProduction"
	end
	return true, nil
end

-- P3-G0: Strictly derives conquest from authoritative ArmyCombatServiceV05 battle record (NO forged boolean!)
function TerritoryConquestService.ResolveConquest(
	world: any,
	tState: any,
	record: any,
	request: { [string]: any },
	now: number,
	deps: {
		ArmyCombatServiceV05: any?,
		combatState: any?,
		KingdomMergeService: any?,
		ProgressionResolver: any?,
		ProgressionConfigV05: any?,
		ModifierServiceV05: any?,
		ModifierConfigV05: any?,
		DynamicWorldService: any?,
	}?
): (boolean, any)
	if type(request) ~= "table" then
		return false, { code = "InvalidRequest" }
	end
	local battleId = request.battleId
	local chunkId = request.chunkId
	if type(battleId) ~= "string" or battleId == "" then
		return false, { code = "MissingBattleId" }
	end
	if type(chunkId) ~= "string" or chunkId == "" then
		return false, { code = "MissingChunkId" }
	end

	-- P3-G0: Must validate real authoritative battle record from ArmyCombatServiceV05
	local combatSvc = deps and deps.ArmyCombatServiceV05
	local cState = (request.combatState) or (deps and deps.combatState)
	if not combatSvc or type(combatSvc.GetAuthoritativeBattleRecord) ~= "function" or type(cState) ~= "table" then
		return false, { code = "MissingAuthoritativeCombatState" }
	end
	local battle = combatSvc.GetAuthoritativeBattleRecord(cState, battleId)
	if type(battle) ~= "table" then
		return false, { code = "UnknownAuthoritativeBattle" }
	end
	if battle.completed ~= true then
		return false, { code = "BattleNotCompleted" }
	end
	if battle.worldRunId ~= world.worldRunId then
		return false, { code = "StaleWorldRunId" }
	end
	if battle.chunkId ~= nil and battle.chunkId ~= chunkId then
		return false, { code = "BattleChunkMismatch" }
	end

	local winnerUserId = battle.winnerUserId
	if type(winnerUserId) ~= "number" or winnerUserId <= 0 or not battle.participants[winnerUserId] then
		return false, { code = "InvalidBattleWinner" }
	end

	-- BattleId dedup
	local prev = tState.conquestBattlesProcessed[battleId]
	if prev then
		if prev.winnerUserId == winnerUserId and prev.chunkId == chunkId then
			return true, { idempotent = true, chunkId = chunkId, ownerUserId = winnerUserId }
		end
		return false, { code = "DuplicateBattleConflict", previousWinner = prev.winnerUserId }
	end

	local chunk = world.chunks[chunkId]
	if not chunk then
		return false, { code = "ChunkNotFound" }
	end
	if battle.chunkGeneration ~= nil and battle.chunkGeneration ~= chunk.generation then
		return false, { code = "StaleChunkGeneration" }
	end
	if chunk.isCitadel or chunk.villageOwnerUserId ~= nil then
		return false, { code = "ProtectedChunkCannotBeConquered" }
	end

	-- Single-owner & PvP protection
	if chunk.ownerUserId ~= nil then
		if chunk.ownerUserId == winnerUserId then
			return false, { code = "AlreadyOwned" }
		end
		if not tState.cfg.PVP_TERRITORY_ATTACK_ALLOWED then
			return false, { code = "PvPTerritoryAttackDisabled", currentOwner = chunk.ownerUserId }
		end
	end

	-- R4 Merge 600s conquest protection check
	if deps and deps.KingdomMergeService and type(deps.KingdomMergeService.CanStartNewConquest) == "function" and record then
		local allowed, reason = deps.KingdomMergeService.CanStartNewConquest(record, now)
		if not allowed then
			return false, { code = reason or "MergeConquestCooldownActive" }
		end
	end

	-- Authoritative territory cap (NEVER trusted from caller request!)
	local territoryCap = TerritoryConquestService.ResolveAuthoritativeTerritoryCap(tState, record, deps)
	local ownedCount = TerritoryConquestService.GetOwnedTerritoryCount(tState, winnerUserId)
	if ownedCount >= territoryCap then
		return false, { code = "TerritoryCapReached", owned = ownedCount, cap = territoryCap }
	end

	local ownershipGen = tState.nextOwnershipGen
	tState.nextOwnershipGen += 1

	chunk.ownerUserId = winnerUserId
	chunk.lastOccupiedAt = now or chunk.lastOccupiedAt
	tState.chunkOwnership[chunkId] = {
		ownerUserId = winnerUserId,
		conqueredAt = now or 0,
		battleId = battleId,
		ownershipGeneration = ownershipGen,
		guardUnitIds = {},
	}
	tState.conquestBattlesProcessed[battleId] = {
		winnerUserId = winnerUserId,
		chunkId = chunkId,
		resolvedAt = now or 0,
	}

	if deps and deps.DynamicWorldService and type(deps.DynamicWorldService.UpdatePlayerVision) == "function" then
		deps.DynamicWorldService.UpdatePlayerVision(world, winnerUserId, { chunkId })
	end

	return true, {
		idempotent = false,
		chunkId = chunkId,
		ownerUserId = winnerUserId,
		ownershipGeneration = ownershipGen,
		ownedCount = ownedCount + 1,
		territoryCap = territoryCap,
	}
end

-- P3-G0: Real timed external construction with R5 atomic spend, construction slot check & ownershipGeneration fencing
function TerritoryConquestService.StartExternalConstruction(
	world: any,
	tState: any,
	record: any,
	request: { [string]: any },
	now: number,
	deps: {
		EconomyLedgerService: any?,
		EconomyConfigV05: any?,
		ProgressionResolver: any?,
		ProgressionConfigV05: any?,
		ConstructionService: any?,
		ConstructionConfigV05: any?,
		adapter: any?,
		coordinator: any?,
	}?
): (boolean, any)
	if type(request) ~= "table" then
		return false, { code = "InvalidRequest" }
	end
	local userId = request.userId
	local chunkId = request.chunkId
	local structureType = request.structureType
	local operationId = request.operationId

	if type(operationId) ~= "string" or operationId == "" then
		return false, { code = "MissingOperationId" }
	end
	if tState.buildOpsProcessed[operationId] then
		local existingJob = tState.externalConstructionJobs[tState.buildOpsProcessed[operationId]]
		return true, { idempotent = true, jobId = tState.buildOpsProcessed[operationId], job = existingJob }
	end

	local chunk = world.chunks[chunkId]
	local ownInfo = tState.chunkOwnership[chunkId]
	if not chunk or not ownInfo then
		return false, { code = "ChunkNotOwned" }
	end
	if chunk.ownerUserId ~= userId or ownInfo.ownerUserId ~= userId then
		return false, { code = "NotTerritoryOwner" }
	end
	if request.expectedOwnershipGeneration ~= nil and ownInfo.ownershipGeneration ~= request.expectedOwnershipGeneration then
		return false, { code = "StaleOwnershipGeneration" }
	end
	if tState.cfg.FORBIDDEN_EXTERNAL_BUILDINGS[structureType] then
		return false, { code = "ForbiddenExternalBuilding", structureType = structureType }
	end

	local def = tState.cfg.EXTERNAL_BUILDINGS[structureType]
	if not def or not def.allowedExternal then
		return false, { code = "UnknownExternalBuilding", structureType = structureType }
	end

	-- Count built + in-progress jobs of this type on chunk
	local existingOfType = 0
	for _, s in ipairs(tState.externalStructures[chunkId] or {}) do
		if s.structureType == structureType then
			existingOfType += 1
		end
	end
	for _, j in pairs(tState.externalConstructionJobs) do
		if j.chunkId == chunkId and j.structureType == structureType and j.status == "Building" then
			existingOfType += 1
		end
	end
	if existingOfType >= (def.maxPerChunk or 1) then
		return false, { code = "ChunkStructureLimitReached", structureType = structureType }
	end

	-- Construction slot check (village active jobs + external active jobs <= slotCap)
	if deps and deps.ConstructionService and deps.ConstructionConfigV05 and record then
		local slotCap = deps.ConstructionService.GetConstructionSlotCap(record, deps)
		local activeVillageJobs = 0
		for _, vj in ipairs(record.kingdom.constructionJobs or {}) do
			if vj.status == "Building" or vj.status == "Queued" then
				activeVillageJobs += 1
			end
		end
		local activeExtJobs = 0
		for _, ej in pairs(tState.externalConstructionJobs) do
			if ej.ownerUserId == userId and ej.status == "Building" then
				activeExtJobs += 1
			end
		end
		if (activeVillageJobs + activeExtJobs) >= slotCap then
			return false, { code = "ConstructionSlotCapReached", active = activeVillageJobs + activeExtJobs, cap = slotCap }
		end
	end

	local soldierClass = nil
	if structureType == "ForwardBarracks" then
		soldierClass = request.soldierClass or "Infantry"
		if not def.allowedClasses[soldierClass] then
			return false, { code = "InvalidSoldierClass" }
		end
		if deps and deps.ProgressionResolver and deps.ProgressionConfigV05 and record then
			local access = deps.ProgressionResolver.EvaluateAccess(record, soldierClass, deps.ProgressionConfigV05)
			if not access or access.allowed ~= true then
				return false, { code = "SoldierClassLockedByMerge", soldierClass = soldierClass, reason = access and access.lockReason }
			end
		end
	end

	-- Spend resources atomically via R5 EconomyLedgerService + P2-R01 persistent ExternalConstructionIntent!
	local newRevision = request.expectedRevision
	local authRecord = record
	if deps and deps.EconomyLedgerService and record then
		if deps.adapter and request.expectedSessionId then
			local key = "player_" .. tostring(userId)
			local abortReason: string? = nil
			local isDupSpend = false
			local fp = "ExtBuildIntent|" .. chunkId .. "|" .. structureType .. "|" .. tostring(ownInfo.ownershipGeneration)
			local okUpd, updated = pcall(function()
				return deps.adapter:UpdateAsync(key, function(oldData: any): any?
					abortReason = nil
					isDupSpend = false
					if deps.MutationGuardV05 then
						local pre = deps.MutationGuardV05.ValidatePreconditions(oldData, {
							operationId = operationId,
							expectedSessionId = request.expectedSessionId,
							expectedRevision = request.expectedRevision,
							expectedGeneration = request.expectedGeneration or record.kingdom.generation or 1,
							now = now,
						}, "rewardReceipts", "ExternalConstructionStart", fp)
						if not pre.ok then abortReason = pre.reason; return nil end
						if pre.isDuplicate then isDupSpend = true; return nil end
					else
						if type(oldData) ~= "table" or oldData.schemaVersion ~= 8 then abortReason = "InvalidSchema"; return nil end
						local fence = oldData.operations and oldData.operations.sessionFence
						if not fence or fence.sessionId ~= request.expectedSessionId then abortReason = "SessionFenceMismatch"; return nil end
						if oldData.operations.rewardReceipts and oldData.operations.rewardReceipts[operationId] then isDupSpend = true; return nil end
						if (oldData.operations.saveRevision or 0) ~= request.expectedRevision then abortReason = "RevisionMismatch"; return nil end
					end
					local nextRec = {}
					for k, v in pairs(oldData) do nextRec[k] = v end
					-- Deep clone mutated subtables cleanly
					local function dc(val: any): any
						if type(val) ~= "table" then return val end
						local o = {}
						for k2, v2 in pairs(val) do o[dc(k2)] = dc(v2) end
						return o
					end
					nextRec = dc(oldData)
					local okSpend, errSpend = deps.EconomyLedgerService.TrySpend(
						nextRec, def.cost, deps.EconomyConfigV05 or (deps :: any).EconomyConfig, { operationId = operationId }
					)
					if not okSpend then
						abortReason = "InsufficientResources:" .. tostring(errSpend)
						return nil
					end
					nextRec.operations.saveRevision = (tonumber(nextRec.operations.saveRevision) or 0) + 1
					-- P2-R01: Persist ExternalConstructionIntent in SAME UpdateAsync as spend!
					nextRec.operations.pendingIntents = nextRec.operations.pendingIntents or {}
					nextRec.operations.pendingIntents[operationId] = {
						operationId = operationId,
						operationKind = "ExternalConstructionIntent",
						kind = "ExternalConstructionIntent",
						status = "Pending",
						fingerprint = fp,
						worldRunId = world.worldRunId,
						chunkId = chunkId,
						ownershipGeneration = ownInfo.ownershipGeneration,
						structureType = structureType,
						paidCost = dc(def.cost),
						createdAt = now,
						epoch = request.epoch,
					}
					return nextRec
				end)
			end)
			if abortReason ~= nil then
				return false, { code = "AtomicSpendFailed", reason = abortReason }
			end
			if not okUpd or type(updated) ~= "table" then
				return false, { code = "AtomicSpendUnknown", detail = tostring(updated) }
			end
			if not isDupSpend then
				newRevision = updated.operations.saveRevision
				authRecord = updated
				if authRecord and record.kingdom then
					record.kingdom.resources = authRecord.kingdom.resources
					record.operations.saveRevision = authRecord.operations.saveRevision
					record.operations.pendingIntents = authRecord.operations.pendingIntents
				end
			end
		else
			local spendOk, spendErr = deps.EconomyLedgerService.TrySpend(
				record,
				def.cost,
				deps.EconomyConfigV05 or (deps :: any).EconomyConfig,
				{ operationId = operationId }
			)
			if not spendOk then
				return false, { code = "InsufficientResources", detail = spendErr }
			end
		end
	end

	local durationSec = def.buildDurationSeconds or 30
	local jobId = "extjob_" .. tostring(tState.nextJobId)
	tState.nextJobId += 1

	local job = {
		jobId = jobId,
		chunkId = chunkId,
		ownerUserId = userId,
		ownershipGeneration = ownInfo.ownershipGeneration,
		structureType = structureType,
		soldierClass = soldierClass,
		startedAt = now or 0,
		completesAt = (now or 0) + durationSec,
		status = "Building",
		operationId = operationId,
		paidCost = def.cost,
		halfCommitRecoveryNote = "P2-R01: persistent spend committed; if world ownership lost before completion, job cancels safely without duplicate structure",
	}
	tState.externalConstructionJobs[jobId] = job
	tState.buildOpsProcessed[operationId] = jobId
	chunk.hasExternalBuilding = true

	return true, {
		idempotent = false,
		jobId = jobId,
		job = job,
		newRevision = newRevision,
		authoritativeRecord = authRecord,
	}
end

function TerritoryConquestService.CompleteExternalConstruction(
	world: any,
	tState: any,
	jobId: string,
	now: number,
	persistOpts: {
		adapter: any?,
		userId: number?,
		expectedSessionId: string?,
		expectedRevision: number?,
		expectedGeneration: number?,
	}?
): (boolean, any)
	local job = tState.externalConstructionJobs[jobId]
	if not job then
		return false, { code = "ExternalJobNotFound" }
	end
	if job.status == "Completed" then
		return true, { idempotent = true, structure = job.completedStructure }
	end
	if job.status ~= "Building" then
		return false, { code = "ExternalJobNotActive", status = job.status }
	end
	if (now or 0) < job.completesAt then
		return false, { code = "ExternalJobStillBuilding", remaining = job.completesAt - (now or 0) }
	end

	-- Verify ownership & ownershipGeneration did NOT change while building (P2-R01 safety)
	local chunk = world.chunks[job.chunkId]
	local ownInfo = tState.chunkOwnership[job.chunkId]
	if not chunk or not ownInfo or chunk.ownerUserId ~= job.ownerUserId or ownInfo.ownershipGeneration ~= job.ownershipGeneration then
		job.status = "CancelledOwnershipLost"
		return false, { code = "OwnershipLostDuringConstruction" }
	end

	-- If adapter provided, atomically finalize & clear the P2-R01 pendingIntent!
	local newRevision = persistOpts and persistOpts.expectedRevision or nil
	local authRecord = nil
	if persistOpts and persistOpts.adapter and persistOpts.userId and persistOpts.expectedSessionId then
		local key = "player_" .. tostring(persistOpts.userId)
		local okUpd, updated = pcall(function()
			return persistOpts.adapter:UpdateAsync(key, function(oldData: any): any?
				if type(oldData) ~= "table" or oldData.schemaVersion ~= 8 then return nil end
				local function dc(val: any): any
					if type(val) ~= "table" then return val end
					local o = {}
					for k2, v2 in pairs(val) do o[dc(k2)] = dc(v2) end
					return o
				end
				local nextRec = dc(oldData)
				if nextRec.operations and nextRec.operations.pendingIntents then
					nextRec.operations.pendingIntents[job.operationId] = nil
				end
				nextRec.operations.saveRevision = (tonumber(nextRec.operations.saveRevision) or 0) + 1
				nextRec.operations.rewardReceipts = nextRec.operations.rewardReceipts or {}
				nextRec.operations.rewardReceipts[job.operationId] = {
					operationId = job.operationId,
					kind = "ExternalConstructionComplete",
					status = "Committed",
					source = job.structureType,
					fingerprint = "ExtDone|" .. job.chunkId .. "|" .. job.structureType,
					committedAt = now,
					revision = nextRec.operations.saveRevision,
				}
				return nextRec
			end)
		end)
		if okUpd and type(updated) == "table" then
			newRevision = updated.operations.saveRevision
			authRecord = updated
		end
	end

	local def = tState.cfg.EXTERNAL_BUILDINGS[job.structureType]
	local structureId = "ext_" .. tostring(tState.nextStructureId)
	tState.nextStructureId += 1

	local structure = {
		structureId = structureId,
		structureType = job.structureType,
		chunkId = job.chunkId,
		ownerUserId = job.ownerUserId,
		ownershipGeneration = job.ownershipGeneration,
		soldierClass = job.soldierClass,
		soldierCapBonus = def.soldierCapBonus or 0,
		defensePower = def.defensePower or 0,
		productionBonus = def.productionBonus or 0,
		offlineEligible = false,
		builtAt = now or 0,
		operationId = job.operationId,
	}

	local list = tState.externalStructures[job.chunkId] or {}
	table.insert(list, structure)
	tState.externalStructures[job.chunkId] = list
	chunk.hasExternalBuilding = true
	job.status = "Completed"
	job.completedStructure = structure

	return true, {
		idempotent = false,
		structure = structure,
		offlineEligible = false,
		newRevision = newRevision,
		authoritativeRecord = authRecord,
	}
end

-- R20-A B3 / P2-R01: Crash/world-loss recovery for persisted ExternalConstructionIntent!
-- If the world or chunk ownership no longer exists, safely refunds paidCost ONCE via
-- R5 overflow delivery and clears the pending intent (zero double-charge, zero double-refund).
function TerritoryConquestService.RecoverExternalConstructionIntent(
	adapter: any,
	req: {
		intentOperationId: string,
		userId: number,
		expectedSessionId: string,
		expectedRevision: number,
		expectedGeneration: number,
		now: number,
	},
	worldValidityChecker: (string, string, number) -> boolean,
	deps: { EconomyLedgerService: any, EconomyConfigV05: any, MutationGuardV05: any? },
	coordinator: any?
): { [string]: any }
	local refundOpId = "ExtRefund:" .. tostring(req.intentOperationId)
	local function execute()
		local key = "player_" .. tostring(req.userId)
		local abortReason: string? = nil
		local isDup = false
		local actionTaken = "None"

		local ok, updated = pcall(function()
			return adapter:UpdateAsync(key, function(oldData: any): any?
				abortReason = nil
				isDup = false
				actionTaken = "None"
				if type(oldData) ~= "table" or oldData.schemaVersion ~= 8 then
					abortReason = "InvalidSchema"
					return nil
				end
				local fence = oldData.operations and oldData.operations.sessionFence
				if not fence or fence.sessionId ~= req.expectedSessionId then
					abortReason = "SessionFenceMismatch"
					return nil
				end
				if oldData.operations.rewardReceipts and oldData.operations.rewardReceipts[refundOpId] then
					isDup = true
					return nil
				end
				if (oldData.operations.saveRevision or 0) ~= req.expectedRevision then
					abortReason = "RevisionMismatch"
					return nil
				end

				local intent = oldData.operations.pendingIntents and oldData.operations.pendingIntents[req.intentOperationId]
				if type(intent) ~= "table" or intent.kind ~= "ExternalConstructionIntent" then
					abortReason = "ExternalIntentNotFound"
					return nil
				end

				local stillValid = worldValidityChecker(intent.worldRunId, intent.chunkId, intent.ownershipGeneration)
				if stillValid then
					actionTaken = "StillValidKeepIntent"
					return nil
				end

				local function dc(val: any): any
					if type(val) ~= "table" then return val end
					local o = {}
					for k2, v2 in pairs(val) do o[dc(k2)] = dc(v2) end
					return o
				end
				local rec = dc(oldData)
				if deps.MutationGuardV05 then
					local dOk, dInfo = deps.MutationGuardV05.DeliverSpecialRewardWithOverflow(
						rec, refundOpId, "ExternalConstructionCrashRefund",
						{ resources = intent.paidCost }, req.now, deps
					)
					if not dOk then
						abortReason = dInfo.reason or "RefundOverflowFailed"
						return nil
					end
				else
					for rName, rAmt in pairs(intent.paidCost or {}) do
						rec.kingdom.resources[rName] = (tonumber(rec.kingdom.resources[rName]) or 0) + (tonumber(rAmt) or 0)
					end
				end

				rec.operations.pendingIntents[req.intentOperationId] = nil
				rec.operations.saveRevision = (tonumber(rec.operations.saveRevision) or 0) + 1
				rec.operations.rewardReceipts[refundOpId] = {
					operationId = refundOpId,
					kind = "ExternalConstructionRefund",
					status = "Committed",
					source = "P2-R01-Recovery",
					fingerprint = "ExtRefund|" .. req.intentOperationId,
					committedAt = req.now,
					revision = rec.operations.saveRevision,
				}
				actionTaken = "RefundedAndCleared"
				return rec
			end)
		end)

		if isDup then
			return { status = "Committed", isDuplicate = true, action = "AlreadyRefunded", authoritativeRecord = updated }
		end
		if actionTaken == "StillValidKeepIntent" then
			return { status = "Skipped", action = actionTaken }
		end
		if abortReason ~= nil then
			return { status = "DefinitiveFailure", reason = abortReason }
		end
		if not ok or type(updated) ~= "table" then
			return { status = "Unknown", reason = tostring(updated) }
		end
		return {
			status = "Committed",
			isDuplicate = false,
			action = actionTaken,
			newRevision = updated.operations.saveRevision,
			authoritativeRecord = updated,
		}
	end

	if coordinator then
		return coordinator:Run(req.userId, "DurableReward", refundOpId, execute)
	end
	return execute()
end

-- Backwards-compatible helper delegating to StartExternalConstruction + CompleteExternalConstruction
function TerritoryConquestService.BuildExternalStructure(
	world: any,
	tState: any,
	record: any,
	request: { [string]: any },
	now: number,
	deps: { [string]: any }?
): (boolean, any)
	local okStart, resStart = TerritoryConquestService.StartExternalConstruction(world, tState, record, request, now, deps)
	if not okStart then
		return false, resStart
	end
	if resStart.idempotent and resStart.job and resStart.job.completedStructure then
		return true, { idempotent = true, structureId = resStart.job.completedStructure.structureId, structure = resStart.job.completedStructure }
	end
	return TerritoryConquestService.CompleteExternalConstruction(world, tState, resStart.jobId, resStart.job.completesAt)
end

function TerritoryConquestService.GetExternalSoldierCapBonus(
	tState: any,
	userId: number,
	soldierClass: string?
): number
	local total = 0
	for _, list in pairs(tState.externalStructures) do
		for _, s in ipairs(list) do
			if s.ownerUserId == userId and s.structureType == "ForwardBarracks" then
				if soldierClass == nil or s.soldierClass == soldierClass then
					total += (s.soldierCapBonus or 0)
				end
			end
		end
	end
	return total
end

function TerritoryConquestService.GetOfflineEligibleExternalProduction(): number
	return 0
end

function TerritoryConquestService.CheckZeroGuardAutoLoss(_world: any, _tState: any, _chunkId: string): { [string]: any }
	return {
		autoLost = false,
		reason = "ZeroGuardsNeverAutoLose",
	}
end

function TerritoryConquestService.ResolveTerritoryLossFromBanditCounterattack(
	world: any,
	tState: any,
	record: any,
	chunkId: string,
	counterattackResult: { [string]: any },
	_now: number
): (boolean, any)
	if type(counterattackResult) ~= "table" or counterattackResult.serverVerified ~= true then
		return false, { code = "UnverifiedCounterattack" }
	end
	if counterattackResult.banditsWon ~= true then
		return true, { lost = false, reason = "BanditsDefeated" }
	end

	local chunk = world.chunks[chunkId]
	if not chunk then
		return false, { code = "ChunkNotFound" }
	end
	local prevOwner = chunk.ownerUserId
	if prevOwner == nil then
		return false, { code = "ChunkNotOwned" }
	end

	local removedStructures = tState.externalStructures[chunkId] or {}
	local removedIds: { [string]: boolean } = {}
	for _, s in ipairs(removedStructures) do
		removedIds[s.structureId] = true
	end
	tState.externalStructures[chunkId] = nil

	-- Cancel any in-progress external construction jobs on this chunk
	for _, job in pairs(tState.externalConstructionJobs) do
		if job.chunkId == chunkId and job.status == "Building" then
			job.status = "CancelledTerritoryLost"
		end
	end

	chunk.ownerUserId = nil
	chunk.hasExternalBuilding = false
	tState.chunkOwnership[chunkId] = nil

	local suspendedTemplateIds: { string } = {}
	if record and record.kingdom and type(record.kingdom.assignmentTemplates) == "table" then
		for _, tpl in ipairs(record.kingdom.assignmentTemplates) do
			if tpl.isExternalTarget == true then
				if tpl.targetChunkId == chunkId or (tpl.targetBuildingId and removedIds[tpl.targetBuildingId]) then
					tpl.resolutionState = "SuspendedExternal"
					table.insert(suspendedTemplateIds, tostring(tpl.templateId or tpl.targetBuildingId or chunkId))
				end
			end
		end
	end
	if record and record.kingdom and type(record.kingdom.npcAssignments) == "table" then
		for _, tpl in ipairs(record.kingdom.npcAssignments) do
			if tpl.isExternalTarget == true then
				if tpl.targetChunkId == chunkId or (tpl.targetBuildingId and removedIds[tpl.targetBuildingId]) then
					tpl.status = "SuspendedExternalLoss"
					table.insert(suspendedTemplateIds, tostring(tpl.templateId or tpl.targetBuildingId or chunkId))
				end
			end
		end
	end

	return true, {
		lost = true,
		lostChunkId = chunkId,
		previousOwnerUserId = prevOwner,
		clearedStructureCount = #removedStructures,
		suspendedTemplateIds = suspendedTemplateIds,
		survivingNpcsPreserved = true,
	}
end

function TerritoryConquestService.OnPlayerMergedSameWorld(
	_world: any,
	tState: any,
	userId: number
): { [string]: any }
	local owned = TerritoryConquestService.GetOwnedChunks(tState, userId)
	return {
		preservedTerritories = owned,
		preservedCount = #owned,
	}
end

-- P3-G0: Wired directly to R3 SessionFenceRejoin.CreateRejoinRegistry & ValidateSessionAuthority
function TerritoryConquestService.CreateRejoinBridge(world: any, tState: any, sessionFenceModule: any)
	local registry = sessionFenceModule
		and type(sessionFenceModule.CreateRejoinRegistry) == "function"
		and sessionFenceModule.CreateRejoinRegistry(world.worldRunId)
		or nil

	local bridge = {}

	function bridge.OnPlayerDisconnected(userId: number, sessionHandle: any, now: number): (boolean, any)
		if not isFiniteNumber(now) then
			return false, { code = "InvalidTime" }
		end
		-- P3-G0: Reject bare sessionId string! Must pass real SessionHandle table
		if type(sessionHandle) ~= "table" or type(sessionHandle.sessionId) ~= "string" or sessionHandle.userId ~= userId then
			return false, { code = "InvalidSessionHandle" }
		end
		if sessionHandle.serverWorldRunId ~= world.worldRunId then
			return false, { code = "CrossServerReserveForbidden" }
		end

		-- Revoke old session write/combat authority immediately
		sessionHandle.active = false

		local ownedSnap = TerritoryConquestService.GetOwnedChunks(tState, userId)
		if registry then
			local okRes, _entry, errRes = registry:CreateReserve(userId, sessionHandle, { ownedChunks = ownedSnap }, now)
			if not okRes then
				return false, { code = errRes or "ReserveCreateFailed" }
			end
		end

		local reserveSec = tState.cfg.REJOIN_RESERVE_SECONDS or 300
		local entry = {
			userId = userId,
			worldRunId = world.worldRunId,
			originSessionId = sessionHandle.sessionId,
			disconnectedAt = now,
			expiresAt = now + reserveSec,
			productionActive = false, -- Zero production while disconnected
		}
		tState.rejoinReservations[userId] = entry
		return true, entry
	end

	function bridge.OnPlayerRejoined(
		userId: number,
		record: any,
		newSessionHandle: any,
		now: number
	): (boolean, any)
		-- P3-G0: Reject bare sessionId string; require authoritative SessionHandle + record validation!
		if type(newSessionHandle) ~= "table" or type(newSessionHandle.sessionId) ~= "string" or newSessionHandle.userId ~= userId then
			return false, { code = "InvalidSessionHandle" }
		end
		local entry = tState.rejoinReservations[userId]
		if not entry then
			return false, { code = "NoActiveReservation" }
		end
		if newSessionHandle.serverWorldRunId ~= world.worldRunId or newSessionHandle.serverWorldRunId ~= entry.worldRunId then
			return false, { code = "CrossServerWorldMismatch" }
		end
		if now > entry.expiresAt then
			return false, { code = "RejoinWindowExpired" }
		end

		-- Validate real session authority via R3 SessionFenceRejoin
		if sessionFenceModule and type(sessionFenceModule.ValidateSessionAuthority) == "function" then
			local okAuth, authErr = sessionFenceModule.ValidateSessionAuthority(record, newSessionHandle, now)
			if not okAuth then
				return false, { code = authErr or "SessionAuthorityDenied" }
			end
		end

		if registry and type(registry.TryReattachOnRejoin) == "function" then
			local reattach = registry:TryReattachOnRejoin(userId, newSessionHandle, record, now)
			if type(reattach) == "table" and reattach.reattached ~= true then
				return false, { code = reattach.reason or "ReattachDenied" }
			end
		end

		tState.rejoinReservations[userId] = nil
		return true, {
			rejoined = true,
			worldRunId = world.worldRunId,
			sessionId = newSessionHandle.sessionId,
			preservedTerritories = TerritoryConquestService.GetOwnedChunks(tState, userId),
		}
	end

	function bridge.ExpireStaleRejoins(now: number): { number }
		if registry and type(registry.PurgeExpiredReserves) == "function" then
			registry:PurgeExpiredReserves(now)
		end
		local expiredUsers: { number } = {}
		for uid, entry in pairs(tState.rejoinReservations) do
			if now > entry.expiresAt then
				table.insert(expiredUsers, uid)
			end
		end
		table.sort(expiredUsers)

		for _, uid in ipairs(expiredUsers) do
			tState.rejoinReservations[uid] = nil
			local owned = TerritoryConquestService.GetOwnedChunks(tState, uid)
			for _, cid in ipairs(owned) do
				local c = world.chunks[cid]
				if c then
					c.ownerUserId = nil
					c.hasExternalBuilding = false
				end
				tState.chunkOwnership[cid] = nil
				tState.externalStructures[cid] = nil
			end
		end
		return expiredUsers
	end

	return bridge
end

function TerritoryConquestService.BuildTerritoryHudSnapshot(
	_world: any,
	tState: any,
	userId: number
): { [string]: any }
	local owned = TerritoryConquestService.GetOwnedChunks(tState, userId)
	local structureCount = 0
	for _, cid in ipairs(owned) do
		local list = tState.externalStructures[cid]
		if list then
			structureCount += #list
		end
	end
	return {
		ownedCount = #owned,
		ownedChunkIds = owned,
		externalStructureCount = structureCount,
		forwardBarracksCapBonus = TerritoryConquestService.GetExternalSoldierCapBonus(tState, userId, nil),
		pvpAttackAllowed = tState.cfg.PVP_TERRITORY_ATTACK_ALLOWED,
	}
end

return TerritoryConquestService
