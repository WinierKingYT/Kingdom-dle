--!strict
-- TerritoryConquestService.luau
-- R11: Server-verified PvE territory conquest, single-owner mutex, resource
-- ownership enforcement, external structures (ProductionCamp/DefenseTower/
-- ForwardBarracks), bandit counterattack loss without zero-guard auto-loss,
-- same-world Merge preservation, and 300s cross-server isolated rejoin bridge.
-- Pure standalone module (0 require(), 0 direct DataStoreService bindings).

local TerritoryConquestService = {}

local function isFiniteNumber(v: any): boolean
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

function TerritoryConquestService.CreateTerritoryState(world: any, cfg: { [string]: any }): { [string]: any }
	return {
		worldRunId = world and world.worldRunId or "",
		cfg = cfg,
		chunkOwnership = {}, -- [chunkId] = { ownerUserId, conqueredAt, battleId, guardUnitIds }
		externalStructures = {}, -- [chunkId] = { structure, ... }
		conquestBattlesProcessed = {}, -- [battleId] = { winnerUserId, chunkId, resolvedAt }
		buildOpsProcessed = {}, -- [operationId] = structureId
		rejoinReservations = {}, -- [userId] = { userId, worldRunId, sessionId, disconnectedAt, expiresAt, productionActive }
		nextStructureId = 1,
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
	-- Disconnected player in rejoin reserve has zero external production
	local rejoin = tState and tState.rejoinReservations and tState.rejoinReservations[userId]
	if rejoin and not rejoin.productionActive then
		return false, "DisconnectedZeroProduction"
	end
	return true, nil
end

function TerritoryConquestService.ResolveConquest(
	world: any,
	tState: any,
	record: any,
	request: { [string]: any },
	now: number,
	deps: {
		KingdomMergeService: any?,
		ProgressionResolver: any?,
		DynamicWorldService: any?,
	}?
): (boolean, any)
	if type(request) ~= "table" then
		return false, { code = "InvalidRequest" }
	end
	local battleId = request.battleId
	local chunkId = request.chunkId
	local battleResult = request.battleResult
	if type(battleId) ~= "string" or battleId == "" then
		return false, { code = "MissingBattleId" }
	end
	if type(chunkId) ~= "string" or chunkId == "" then
		return false, { code = "MissingChunkId" }
	end
	if type(battleResult) ~= "table" or battleResult.serverVerified ~= true then
		return false, { code = "UnverifiedBattleResult" }
	end
	if battleResult.allEnemiesDefeated ~= true then
		return false, { code = "EnemiesStillAlive" }
	end

	local winnerUserId = battleResult.winnerUserId
	if type(winnerUserId) ~= "number" or winnerUserId <= 0 then
		return false, { code = "InvalidWinnerUserId" }
	end

	-- BattleId dedup & tie policy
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
	if battleResult.worldRunId ~= world.worldRunId then
		return false, { code = "StaleWorldRunId" }
	end
	if battleResult.chunkGeneration ~= nil and battleResult.chunkGeneration ~= chunk.generation then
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

	-- Territory cap check
	local territoryCap = request.territoryCap
	if territoryCap == nil then
		local mergeCount = (record and record.profile and record.profile.mergeCount) or 0
		territoryCap = tState.cfg.BASE_TERRITORY_CAP + mergeCount * tState.cfg.TERRITORY_CAP_PER_MERGE
	end
	local ownedCount = TerritoryConquestService.GetOwnedTerritoryCount(tState, winnerUserId)
	if ownedCount >= territoryCap then
		return false, { code = "TerritoryCapReached", owned = ownedCount, cap = territoryCap }
	end

	-- Atomic single-owner assignment
	chunk.ownerUserId = winnerUserId
	chunk.lastOccupiedAt = now or chunk.lastOccupiedAt
	tState.chunkOwnership[chunkId] = {
		ownerUserId = winnerUserId,
		conqueredAt = now or 0,
		battleId = battleId,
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
		ownedCount = ownedCount + 1,
		territoryCap = territoryCap,
	}
end

function TerritoryConquestService.BuildExternalStructure(
	world: any,
	tState: any,
	record: any,
	request: { [string]: any },
	now: number,
	deps: {
		EconomyLedgerService: any?,
		ProgressionResolver: any?,
		EconomyConfig: any?,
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
		return true, { idempotent = true, structureId = tState.buildOpsProcessed[operationId] }
	end

	local chunk = world.chunks[chunkId]
	if not chunk then
		return false, { code = "ChunkNotFound" }
	end
	if chunk.ownerUserId ~= userId then
		return false, { code = "NotTerritoryOwner" }
	end
	if tState.cfg.FORBIDDEN_EXTERNAL_BUILDINGS[structureType] then
		return false, { code = "ForbiddenExternalBuilding", structureType = structureType }
	end

	local def = tState.cfg.EXTERNAL_BUILDINGS[structureType]
	if not def or not def.allowedExternal then
		return false, { code = "UnknownExternalBuilding", structureType = structureType }
	end

	local list = tState.externalStructures[chunkId] or {}
	local existingOfType = 0
	for _, s in ipairs(list) do
		if s.structureType == structureType then
			existingOfType += 1
		end
	end
	if existingOfType >= (def.maxPerChunk or 1) then
		return false, { code = "ChunkStructureLimitReached", structureType = structureType }
	end

	local soldierClass = nil
	if structureType == "ForwardBarracks" then
		soldierClass = request.soldierClass or "Infantry"
		if not def.allowedClasses[soldierClass] then
			return false, { code = "InvalidSoldierClass" }
		end
		-- Enforce Merge class unlock if ProgressionResolver provided
		if deps and deps.ProgressionResolver and record then
			if type(deps.ProgressionResolver.EvaluateAccess) == "function" and deps.ProgressionConfigV05 then
				local access = deps.ProgressionResolver.EvaluateAccess(record, soldierClass, deps.ProgressionConfigV05)
				if not access or access.allowed ~= true then
					return false, { code = "SoldierClassLockedByMerge", soldierClass = soldierClass, reason = access and access.lockReason }
				end
			end
		end
	end

	-- Spend resources through R5 EconomyLedgerService if provided
	if deps and deps.EconomyLedgerService and record then
		local spendOk, spendRes = deps.EconomyLedgerService.TrySpend(
			record,
			def.cost,
			deps.EconomyConfigV05 or deps.EconomyConfig,
			{ operationId = operationId }
		)
		if not spendOk then
			return false, { code = "InsufficientResources", detail = spendRes }
		end
	end

	local structureId = "ext_" .. tostring(tState.nextStructureId)
	tState.nextStructureId += 1

	local structure = {
		structureId = structureId,
		structureType = structureType,
		chunkId = chunkId,
		ownerUserId = userId,
		soldierClass = soldierClass,
		soldierCapBonus = def.soldierCapBonus or 0,
		defensePower = def.defensePower or 0,
		productionBonus = def.productionBonus or 0,
		offlineEligible = false,
		builtAt = now or 0,
		operationId = operationId,
	}

	table.insert(list, structure)
	tState.externalStructures[chunkId] = list
	chunk.hasExternalBuilding = true
	tState.buildOpsProcessed[operationId] = structureId

	return true, {
		idempotent = false,
		structure = structure,
		offlineEligible = false,
	}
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
	-- V0.5 spec: external ProductionCamps NEVER generate offline production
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

	-- Clear structures & jobs on chunk
	local removedStructures = tState.externalStructures[chunkId] or {}
	local removedIds: { [string]: boolean } = {}
	for _, s in ipairs(removedStructures) do
		removedIds[s.structureId] = true
	end
	tState.externalStructures[chunkId] = nil

	chunk.ownerUserId = nil
	chunk.hasExternalBuilding = false
	tState.chunkOwnership[chunkId] = nil

	-- Suspend external NPC assignment templates targeting this lost chunk/structure
	-- Surviving NPCs are NEVER deleted (overcap-safe!)
	local suspendedTemplateIds: { string } = {}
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
	-- Same-world Merge preserves owned territories while R4 cooldown blocks new conquests for 600s
	local owned = TerritoryConquestService.GetOwnedChunks(tState, userId)
	return {
		preservedTerritories = owned,
		preservedCount = #owned,
	}
end

function TerritoryConquestService.CreateRejoinBridge(world: any, tState: any, sessionFenceModule: any?)
	local bridge = {}

	function bridge.OnPlayerDisconnected(userId: number, sessionId: string, now: number): (boolean, any)
		if not isFiniteNumber(now) then
			return false, { code = "InvalidTime" }
		end
		local reserveSec = tState.cfg.REJOIN_RESERVE_SECONDS or 300
		local entry = {
			userId = userId,
			worldRunId = world.worldRunId,
			sessionId = sessionId,
			disconnectedAt = now,
			expiresAt = now + reserveSec,
			productionActive = false, -- Zero production while disconnected
		}
		tState.rejoinReservations[userId] = entry

		if sessionFenceModule and type(sessionFenceModule.CreateRejoinReservation) == "function" then
			sessionFenceModule.CreateRejoinReservation(userId, world.worldRunId, sessionId, now, reserveSec)
		end

		return true, entry
	end

	function bridge.OnPlayerRejoined(
		userId: number,
		incomingWorldRunId: string,
		newSessionId: string,
		now: number
	): (boolean, any)
		local entry = tState.rejoinReservations[userId]
		if not entry then
			return false, { code = "NoActiveReservation" }
		end
		-- Cross-server isolation: different worldRunId CANNOT hijack reservation
		if incomingWorldRunId ~= world.worldRunId or incomingWorldRunId ~= entry.worldRunId then
			return false, { code = "CrossServerWorldMismatch" }
		end
		if now > entry.expiresAt then
			return false, { code = "RejoinWindowExpired" }
		end

		tState.rejoinReservations[userId] = nil
		return true, {
			rejoined = true,
			worldRunId = world.worldRunId,
			sessionId = newSessionId,
			preservedTerritories = TerritoryConquestService.GetOwnedChunks(tState, userId),
		}
	end

	function bridge.ExpireStaleRejoins(now: number): { number }
		local expiredUsers: { number } = {}
		for uid, entry in pairs(tState.rejoinReservations) do
			if now > entry.expiresAt then
				table.insert(expiredUsers, uid)
			end
		end
		table.sort(expiredUsers)

		for _, uid in ipairs(expiredUsers) do
			tState.rejoinReservations[uid] = nil
			-- Release world-scoped territories & external structures (persistent kingdom in DataStore untouched)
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
