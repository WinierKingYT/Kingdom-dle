--!strict
-- DefenseRaidService.luau
-- R13 (A33-A35): Whole-wall boundary sync & upgrades (<= Keep level), server-
-- verified gates, wall tower slots, damage/repair, and NPC Raid lifecycle
-- (Scheduled -> Warning [30s] -> Active -> Won/Lost/Cancelled) with worker
-- retreat, online AFK auto-defense, offline raid block, Merge escape block,
-- non-extending 600s Merge protection, capped main-village loss, and R11
-- external territory loss delegation.
-- Pure standalone module (0 require(), 0 direct DataStoreService bindings).

local DefenseRaidService = {}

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

local function isFiniteNumber(v: any): boolean
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

function DefenseRaidService.CreateDefenseState(worldRunId: string, cfg: { [string]: any }): { [string]: any }
	return {
		worldRunId = worldRunId,
		cfg = cfg,
		raids = {}, -- [raidId] = raid
		activeRaidByUserId = {}, -- [userId] = raidId
		processedRaidResults = {}, -- [raidId] = outcome
		nextRaidSeq = 1,
	}
end

-- A33: Sync wall boundary automatically with R7 plotSize expansion
function DefenseRaidService.SyncWallWithPlot(
	record: any,
	deps: { DefenseConfigV05: any, VillageNpcService: any? }
): { [string]: any }
	local plotSize = (record and record.kingdom and record.kingdom.plotSize) or 12
	local boundary = nil
	if deps and deps.VillageNpcService and type(deps.VillageNpcService.BuildWallBoundaryContract) == "function" then
		boundary = deps.VillageNpcService.BuildWallBoundaryContract(plotSize)
	end
	record.kingdom.wall = record.kingdom.wall or { level = 0, hp = 0, maxHp = 0, gates = {} }
	local wall = record.kingdom.wall
	wall.gates = wall.gates or {}
	if wall.gates.North == nil then
		wall.gates.North = { permission = "OwnerOnly", open = false }
	end
	if wall.gates.South == nil then
		wall.gates.South = { permission = "OwnerOnly", open = false }
	end
	local tier = deps.DefenseConfigV05.GetWallTierForLevel(math.max(1, wall.level or 1))
	return {
		plotSize = plotSize,
		boundary = boundary,
		wallLevel = wall.level or 0,
		tierName = (wall.level or 0) > 0 and tier.name or "None",
		towerSlots = (wall.level or 0) > 0 and tier.towerSlots or 0,
	}
end

-- A33: Whole-wall single-action upgrade (wall.level <= keepLevel) via R5 atomic spend + R6 job
function DefenseRaidService.StartWallUpgrade(
	adapter: any,
	req: {
		operationId: string,
		userId: number,
		expectedSessionId: string,
		expectedRevision: number,
		expectedGeneration: number,
		now: number,
	},
	deps: { DefenseConfigV05: any, EconomyLedgerService: any, EconomyConfigV05: any },
	coordinator: any?
): { [string]: any }
	if type(req) ~= "table" or type(req.operationId) ~= "string" or req.operationId == "" then
		return { status = "DefinitiveFailure", reason = "InvalidRequest" }
	end

	local function execute()
		local key = "player_" .. tostring(req.userId)
		local abortReason: string? = nil
		local isDup = false
		local createdJob: any = nil

		local ok, updated = pcall(function()
			return adapter:UpdateAsync(key, function(oldData: any): any?
				abortReason = nil
				isDup = false
				createdJob = nil
				if type(oldData) ~= "table" or oldData.schemaVersion ~= 8 then
					abortReason = "InvalidSchema"
					return nil
				end
				local fence = oldData.operations and oldData.operations.sessionFence
				if not fence or fence.sessionId ~= req.expectedSessionId then
					abortReason = "SessionFenceMismatch"
					return nil
				end
				if (oldData.kingdom.generation or 0) ~= req.expectedGeneration then
					abortReason = "GenerationMismatch"
					return nil
				end
				if oldData.operations.rewardReceipts and oldData.operations.rewardReceipts[req.operationId] then
					isDup = true
					return nil
				end
				if (oldData.operations.saveRevision or 0) ~= req.expectedRevision then
					abortReason = "RevisionMismatch"
					return nil
				end

				local rec = deepCopy(oldData)
				local curWallLv = (rec.kingdom.wall and rec.kingdom.wall.level) or 0
				local targetLv = curWallLv + 1
				local keepLv = rec.kingdom.keepLevel or 1
				if targetLv > keepLv then
					abortReason = "WallCannotExceedKeepLevel"
					return nil
				end

				-- Check no active wall upgrade job
				for _, j in ipairs(rec.kingdom.constructionJobs or {}) do
					if j.buildingId == "KingdomWall" and (j.status == "Building" or j.status == "Queued") then
						abortReason = "WallUpgradeAlreadyActive"
						return nil
					end
				end

				local cost = deps.DefenseConfigV05.GetWallUpgradeCost(targetLv)
				local spendOk, spendErr = deps.EconomyLedgerService.TrySpend(rec, cost, deps.EconomyConfigV05, { operationId = req.operationId })
				if not spendOk then
					abortReason = "InsufficientResources:" .. tostring(spendErr)
					return nil
				end

				local dur = deps.DefenseConfigV05.GetWallUpgradeDuration(targetLv)
				createdJob = {
					jobId = "wallupg_" .. tostring(req.operationId),
					buildingId = "KingdomWall",
					jobType = "WallUpgrade",
					definitionId = "Wall",
					targetLevel = targetLv,
					totalWork = dur,
					remainingWork = dur,
					lastProgressAt = req.now,
					status = "Building",
					paidCost = cost,
				}
				rec.kingdom.constructionJobs = rec.kingdom.constructionJobs or {}
				table.insert(rec.kingdom.constructionJobs, createdJob)
				rec.operations.saveRevision = (tonumber(rec.operations.saveRevision) or 0) + 1
				rec.operations.rewardReceipts[req.operationId] = {
					operationId = req.operationId,
					kind = "WallUpgradeStart",
					status = "Committed",
					source = "DefenseRaidService",
					fingerprint = "WallUpgrade|" .. tostring(targetLv),
					committedAt = req.now,
					revision = rec.operations.saveRevision,
				}
				return rec
			end)
		end)

		if isDup then
			return { status = "Committed", isDuplicate = true, authoritativeRecord = updated }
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
			job = createdJob,
			newRevision = updated.operations.saveRevision,
			authoritativeRecord = deepCopy(updated),
		}
	end

	if coordinator then
		return coordinator:Run(req.userId, "SavePlayer", req.operationId, execute)
	end
	return execute()
end

function DefenseRaidService.CompleteWallUpgrade(
	adapter: any,
	req: {
		operationId: string,
		jobId: string,
		userId: number,
		expectedSessionId: string,
		expectedRevision: number,
		expectedGeneration: number,
		now: number,
	},
	deps: { DefenseConfigV05: any },
	coordinator: any?
): { [string]: any }
	local function execute()
		local key = "player_" .. tostring(req.userId)
		local abortReason: string? = nil
		local isDup = false

		local ok, updated = pcall(function()
			return adapter:UpdateAsync(key, function(oldData: any): any?
				abortReason = nil
				isDup = false
				if type(oldData) ~= "table" or oldData.schemaVersion ~= 8 then
					abortReason = "InvalidSchema"
					return nil
				end
				local fence = oldData.operations and oldData.operations.sessionFence
				if not fence or fence.sessionId ~= req.expectedSessionId then
					abortReason = "SessionFenceMismatch"
					return nil
				end
				if oldData.operations.rewardReceipts and oldData.operations.rewardReceipts[req.operationId] then
					isDup = true
					return nil
				end
				if (oldData.operations.saveRevision or 0) ~= req.expectedRevision then
					abortReason = "RevisionMismatch"
					return nil
				end

				local rec = deepCopy(oldData)
				local jobIdx = nil
				local job = nil
				for i, j in ipairs(rec.kingdom.constructionJobs or {}) do
					if j.jobId == req.jobId and j.status == "Building" then
						jobIdx = i
						job = j
						break
					end
				end
				if not job then
					abortReason = "WallJobNotFound"
					return nil
				end

				local targetLv = job.targetLevel
				local newMaxHp = deps.DefenseConfigV05.GetWallMaxHp(targetLv)
				rec.kingdom.wall = rec.kingdom.wall or { level = 0, hp = 0, maxHp = 0, gates = {} }
				rec.kingdom.wall.level = targetLv
				rec.kingdom.wall.maxHp = newMaxHp
				rec.kingdom.wall.hp = newMaxHp
				table.remove(rec.kingdom.constructionJobs, jobIdx)

				rec.operations.saveRevision = (tonumber(rec.operations.saveRevision) or 0) + 1
				rec.operations.rewardReceipts[req.operationId] = {
					operationId = req.operationId,
					kind = "WallUpgradeComplete",
					status = "Committed",
					source = "DefenseRaidService",
					fingerprint = "WallComplete|" .. tostring(targetLv),
					committedAt = req.now,
					revision = rec.operations.saveRevision,
				}
				return rec
			end)
		end)

		if isDup then
			return { status = "Committed", isDuplicate = true, authoritativeRecord = updated }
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
			newWallLevel = updated.kingdom.wall.level,
			newRevision = updated.operations.saveRevision,
			authoritativeRecord = deepCopy(updated),
		}
	end

	if coordinator then
		return coordinator:Run(req.userId, "SavePlayer", req.operationId, execute)
	end
	return execute()
end

function DefenseRaidService.SetGatePermission(
	record: any,
	gateId: string,
	permission: string,
	cfg: { [string]: any }
): (boolean, string?)
	if not cfg.GATE_PERMISSIONS[permission] then
		return false, "InvalidGatePermission"
	end
	record.kingdom.wall = record.kingdom.wall or { level = 0, hp = 0, maxHp = 0, gates = {} }
	record.kingdom.wall.gates = record.kingdom.wall.gates or {}
	record.kingdom.wall.gates[gateId] = { permission = permission, open = (permission == "Open") }
	return true, nil
end

function DefenseRaidService.CanTraverseGate(
	record: any,
	gateId: string,
	ownerUserId: number,
	requesterUserId: number,
	isAlly: boolean
): boolean
	if requesterUserId == ownerUserId then
		return true
	end
	local gate = record and record.kingdom and record.kingdom.wall and record.kingdom.wall.gates and record.kingdom.wall.gates[gateId]
	local perm = (gate and gate.permission) or "OwnerOnly"
	if perm == "Open" then
		return true
	end
	if perm == "Allies" and isAlly == true then
		return true
	end
	return false
end

function DefenseRaidService.RepairWall(
	record: any,
	operationId: string,
	deps: { DefenseConfigV05: any, EconomyLedgerService: any, EconomyConfigV05: any }
): (boolean, any)
	local wall = record and record.kingdom and record.kingdom.wall
	if not wall or (wall.maxHp or 0) <= 0 then
		return false, { code = "NoWallToRepair" }
	end
	local missingHp = math.max(0, (wall.maxHp or 0) - (wall.hp or 0))
	if missingHp <= 0 then
		return true, { repairedHp = 0, cost = {} }
	end
	local units = math.ceil(missingHp / 100)
	local cost = {
		Wood = units * deps.DefenseConfigV05.REPAIR_WOOD_PER_100_HP,
		Stone = units * deps.DefenseConfigV05.REPAIR_STONE_PER_100_HP,
	}
	local okSpend, errSpend = deps.EconomyLedgerService.TrySpend(record, cost, deps.EconomyConfigV05, { operationId = operationId })
	if not okSpend then
		return false, { code = "InsufficientRepairResources", detail = errSpend }
	end
	wall.hp = wall.maxHp
	return true, { repairedHp = missingHp, cost = cost }
end

-- A34-A35: NPC Raid lifecycle (Scheduled -> Warning -> Active -> Won/Lost/Cancelled)
function DefenseRaidService.HasActiveRaidForPlayer(dState: any, userId: number): boolean
	local rid = dState and dState.activeRaidByUserId and dState.activeRaidByUserId[userId]
	if not rid then
		return false
	end
	local raid = dState.raids[rid]
	return raid ~= nil and (raid.state == "Warning" or raid.state == "Active")
end

-- A35: Merge protection NEVER extends on rejoin (reads immutable record.kingdom.mergeProtectionUntil)
function DefenseRaidService.IsUnderMergeProtection(record: any, now: number): boolean
	local untilTs = (record and record.kingdom and record.kingdom.mergeProtectionUntil) or 0
	return isFiniteNumber(now) and now < untilTs
end

function DefenseRaidService.ScheduleRaid(
	dState: any,
	record: any,
	req: {
		userId: number,
		targetType: string,
		targetChunkId: string?,
		isPlayerOnline: boolean,
		wavePower: number,
		now: number,
	}
): (boolean, any)
	-- A34: ZERO new raids for genuinely offline players!
	if req.isPlayerOnline ~= true then
		return false, { code = "OfflinePlayerCannotBeRaided" }
	end
	if not dState.cfg.RAID_TARGETS[req.targetType] then
		return false, { code = "InvalidRaidTarget" }
	end
	if DefenseRaidService.HasActiveRaidForPlayer(dState, req.userId) then
		return false, { code = "PlayerAlreadyInRaid" }
	end
	if DefenseRaidService.IsUnderMergeProtection(record, req.now) then
		return false, { code = "MergeProtectionActive" }
	end

	local raidId = "raid_" .. tostring(dState.worldRunId) .. "_" .. tostring(dState.nextRaidSeq)
	dState.nextRaidSeq += 1
	local raid = {
		raidId = raidId,
		userId = req.userId,
		targetType = req.targetType,
		targetChunkId = req.targetChunkId,
		wavePower = math.max(1, req.wavePower or 100),
		state = dState.cfg.RAID_STATES.Scheduled,
		scheduledAt = req.now,
		warnedAt = nil,
		activeAt = nil,
		resolvedAt = nil,
		workersRetreated = false,
		autoDefenseEngaged = false,
	}
	dState.raids[raidId] = raid
	return true, raid
end

function DefenseRaidService.WarnRaid(dState: any, record: any, raidId: string, now: number): (boolean, any)
	local raid = dState.raids[raidId]
	if not raid or raid.state ~= "Scheduled" then
		return false, { code = "InvalidRaidTransition" }
	end
	raid.state = dState.cfg.RAID_STATES.Warning
	raid.warnedAt = now
	raid.activeAt = now + dState.cfg.WARNING_SECONDS
	raid.workersRetreated = true
	dState.activeRaidByUserId[raid.userId] = raidId

	-- Retreat village workers to safe zone automatically (A34)
	if record and record.kingdom and type(record.kingdom.workers) == "table" then
		for _, w in ipairs(record.kingdom.workers) do
			if type(w) == "table" and w.state ~= "Building" then
				w.previousStateBeforeRaid = w.state
				w.state = "SafeRetreat"
			end
		end
	end
	return true, raid
end

function DefenseRaidService.StartRaid(dState: any, raidId: string, now: number): (boolean, any)
	local raid = dState.raids[raidId]
	if not raid or raid.state ~= "Warning" then
		return false, { code = "InvalidRaidTransition" }
	end
	if now < (raid.activeAt or 0) then
		return false, { code = "WarningWindowNotElapsed", remaining = (raid.activeAt or 0) - now }
	end
	raid.state = dState.cfg.RAID_STATES.Active
	raid.autoDefenseEngaged = true -- Online AFK guards + wall towers auto-defend (A34)
	return true, raid
end

function DefenseRaidService.ResolveRaid(
	dState: any,
	record: any,
	raidId: string,
	outcome: {
		defendersWon: boolean,
		lostSoldierUnits: { any }?,
		rewardShards: number?,
		world: any?,
		territoryState: any?,
	},
	now: number,
	deps: {
		TerritoryConquestService: any?,
		ArmyCombatServiceV05: any?,
		combatState: any?,
		EconomyLedgerService: any?,
		EconomyConfigV05: any?,
	}?
): (boolean, any)
	local raid = dState.raids[raidId]
	if not raid then
		return false, { code = "RaidNotFound" }
	end
	-- A35: Deduplicate raid outcome (never apply reward or loss twice!)
	if dState.processedRaidResults[raidId] then
		return true, { idempotent = true, result = dState.processedRaidResults[raidId] }
	end
	if raid.state ~= "Active" then
		return false, { code = "RaidNotActive" }
	end

	raid.resolvedAt = now
	dState.activeRaidByUserId[raid.userId] = nil

	-- Restore retreated workers
	if record and record.kingdom and type(record.kingdom.workers) == "table" then
		for _, w in ipairs(record.kingdom.workers) do
			if type(w) == "table" and w.state == "SafeRetreat" then
				w.state = w.previousStateBeforeRaid or "Idle"
				w.previousStateBeforeRaid = nil
			end
		end
	end

	local summary: { [string]: any } = {
		raidId = raidId,
		defendersWon = outcome.defendersWon == true,
		mainVillageLost = false, -- Always false (A33)
		wallDamageApplied = 0,
		resourcesLost = {},
		soldiersLostCount = 0,
		externalTerritoryLost = false,
		rewardShardsGranted = 0,
	}

	if outcome.defendersWon == true then
		raid.state = dState.cfg.RAID_STATES.Won
		local rewardShards = math.max(0, math.floor(tonumber(outcome.rewardShards) or 0))
		if rewardShards > 0 and record and record.profile then
			record.profile.shards = (record.profile.shards or 0) + rewardShards
			summary.rewardShardsGranted = rewardShards
		end
	else
		raid.state = dState.cfg.RAID_STATES.Lost
		if raid.targetType == "MainVillage" then
			-- Capped wall damage + capped normal resource loss + real soldier loss; main village NEVER lost!
			local wall = record and record.kingdom and record.kingdom.wall
			if wall and (wall.maxHp or 0) > 0 then
				local dmg = math.floor(wall.maxHp * dState.cfg.MAIN_VILLAGE_WALL_DAMAGE_CAP_RATIO)
				wall.hp = math.max(0, (wall.hp or 0) - dmg)
				summary.wallDamageApplied = dmg
			end
			if record and record.kingdom and type(record.kingdom.resources) == "table" then
				for _, resName in ipairs({ "Wood", "Stone", "Food", "Gold", "Iron" }) do
					local cur = tonumber(record.kingdom.resources[resName]) or 0
					local loss = math.floor(cur * dState.cfg.MAIN_VILLAGE_RESOURCE_LOSS_CAP_RATIO)
					if loss > 0 then
						record.kingdom.resources[resName] = cur - loss
						summary.resourcesLost[resName] = loss
					end
				end
			end
			-- Real soldier losses routed through R12 ProcessUnitDeath
			if type(outcome.lostSoldierUnits) == "table" and deps and deps.ArmyCombatServiceV05 and deps.combatState then
				for i, u in ipairs(outcome.lostSoldierUnits) do
					local okD = deps.ArmyCombatServiceV05.ProcessUnitDeath(
						deps.combatState,
						record,
						u,
						"WorldCombat",
						"raiddeath:" .. raidId .. ":" .. tostring(i),
						now,
						nil,
						deps
					)
					if okD then
						summary.soldiersLostCount += 1
					end
				end
			end
		elseif raid.targetChunkId and deps and deps.TerritoryConquestService and outcome.world and outcome.territoryState then
			-- Delegate external territory loss to R11
			local okLoss, resLoss = deps.TerritoryConquestService.ResolveTerritoryLossFromBanditCounterattack(
				outcome.world,
				outcome.territoryState,
				record,
				raid.targetChunkId,
				{ serverVerified = true, banditsWon = true },
				now
			)
			summary.externalTerritoryLost = okLoss and resLoss.lost == true
		end
	end

	dState.processedRaidResults[raidId] = summary
	return true, { idempotent = false, result = summary }
end

function DefenseRaidService.BuildDefenseHudSnapshot(dState: any, record: any, userId: number, now: number): { [string]: any }
	local wall = (record and record.kingdom and record.kingdom.wall) or { level = 0, hp = 0, maxHp = 0 }
	local activeRid = dState and dState.activeRaidByUserId and dState.activeRaidByUserId[userId]
	local activeRaid = activeRid and dState.raids[activeRid] or nil
	return {
		wallLevel = wall.level or 0,
		wallHp = wall.hp or 0,
		wallMaxHp = wall.maxHp or 0,
		activeRaidState = activeRaid and activeRaid.state or "None",
		activeRaidTarget = activeRaid and activeRaid.targetType or nil,
		mergeProtected = DefenseRaidService.IsUnderMergeProtection(record, now),
	}
end

return DefenseRaidService
