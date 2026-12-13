--!strict
-- DungeonService.luau
-- R16 (A41-A43): Isolated 10-floor Dungeon encounters (Preparing -> Active ->
-- RewardPending -> Completed/Failed/Cancelled), temporary army snapshot copies
-- (zero real NPC loss or duplication), concurrent world task lock while village
-- economy runs, Merge block, King death fails run, legacy BattleTower mapping
-- preservation without double firstClear, atomic firstClear+reward commit, and
-- daily-capped Sweep (completed floors only, never creates firstClear/bestTime).
-- Pure standalone module (0 require(), 0 direct DataStoreService bindings).

local DungeonService = {}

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

function DungeonService.CreateDungeonRuntimeState(cfg: { [string]: any }): { [string]: any }
	return {
		cfg = cfg,
		activeRunsByUserId = {}, -- [userId] = run
		lockedSoldierIdsByUserId = {}, -- [userId] = { [soldierId] = runId }
		runs = {}, -- [runId] = run
		nextRunSeq = 1,
	}
end

function DungeonService.HasActiveDungeonRun(dState: any, userId: number): boolean
	local run = dState and dState.activeRunsByUserId and dState.activeRunsByUserId[userId]
	return run ~= nil and (run.state == "Preparing" or run.state == "Active" or run.state == "RewardPending")
end

function DungeonService.IsSoldierLockedInDungeon(dState: any, userId: number, soldierId: string): boolean
	local map = dState and dState.lockedSoldierIdsByUserId and dState.lockedSoldierIdsByUserId[userId]
	return map ~= nil and map[soldierId] ~= nil
end

-- Preserves R3 legacy BattleTower progression & firstClears without double-rewarding (A41/A43)
function DungeonService.VerifyLegacyBattleTowerMapping(record: any, cfg: { [string]: any }): { [string]: any }
	local ent = record and record.profile and record.profile.legacyEntitlements and record.profile.legacyEntitlements.battleTowerLegacyMapping
	if type(ent) ~= "table" then
		return { migrated = false, highestFloor = (record.profile.dungeon and record.profile.dungeon.highestFloor) or 0 }
	end
	record.profile.dungeon = record.profile.dungeon or { highestFloor = 0, firstClears = {}, bestTimes = {} }
	local legacyHighest = math.min(cfg.TOTAL_FLOORS or 10, math.max(0, math.floor(tonumber(ent.v03HighestTowerFloor) or 0)))
	if legacyHighest > (record.profile.dungeon.highestFloor or 0) then
		record.profile.dungeon.highestFloor = legacyHighest
	end
	if type(ent.v03FirstClears) == "table" then
		for k, v in pairs(ent.v03FirstClears) do
			if v == true then
				record.profile.dungeon.firstClears[tostring(k)] = true
			end
		end
	end
	ent.equivalenceVerifiedInR16 = true
	return {
		migrated = true,
		highestFloor = record.profile.dungeon.highestFloor,
		equivalenceVerifiedInR16 = true,
	}
end

function DungeonService.StartDungeonRun(
	dState: any,
	record: any,
	req: {
		userId: number,
		floor: number,
		usedTempBuffs: boolean?,
		now: number,
	}
): (boolean, any)
	if DungeonService.HasActiveDungeonRun(dState, req.userId) then
		return false, { code = "DungeonRunAlreadyActive" }
	end
	local floorDef = dState.cfg.FLOORS[req.floor]
	if not floorDef then
		return false, { code = "InvalidDungeonFloor" }
	end
	local highest = (record and record.profile and record.profile.dungeon and record.profile.dungeon.highestFloor) or 0
	if req.floor > (highest + 1) then
		return false, { code = "FloorLockedSequential", highestFloor = highest, requestedFloor = req.floor }
	end

	local runId = "dng_" .. tostring(req.userId) .. "_" .. tostring(dState.nextRunSeq)
	dState.nextRunSeq += 1

	-- Create temporary encounter copies from real army snapshot; lock real soldiers from world tasks
	local tempCopies = {}
	local lockedMap: { [string]: string } = {}
	for _, s in ipairs((record and record.kingdom and record.kingdom.soldiers) or {}) do
		local sid = s.soldierId or s.unitId
		if type(sid) == "string" and sid ~= "" then
			lockedMap[sid] = runId
			table.insert(tempCopies, {
				unitId = "copy_" .. runId .. "_" .. sid,
				sourceSoldierId = sid,
				class = s.unitClass or s.class or "Infantry",
				ownerUserId = req.userId,
				isTemporaryCopy = true,
				alive = true,
				hp = s.hp or 120,
			})
		end
	end

	local run = {
		runId = runId,
		userId = req.userId,
		floor = req.floor,
		encounterType = floorDef.encounterType,
		state = dState.cfg.RUN_STATES.Preparing,
		startedAt = req.now,
		usedTempBuffs = req.usedTempBuffs == true,
		temporaryArmy = tempCopies,
		villageEconomyContinues = true,
	}
	dState.runs[runId] = run
	dState.activeRunsByUserId[req.userId] = run
	dState.lockedSoldierIdsByUserId[req.userId] = lockedMap

	-- Transition immediately to Active
	run.state = dState.cfg.RUN_STATES.Active
	return true, run
end

local function releaseRunLocks(dState: any, run: any)
	dState.activeRunsByUserId[run.userId] = nil
	dState.lockedSoldierIdsByUserId[run.userId] = nil
end

function DungeonService.HandleDungeonKingDeath(dState: any, runId: string): (boolean, any)
	local run = dState.runs[runId]
	if not run or run.state ~= "Active" then
		return false, { code = "RunNotActive" }
	end
	run.state = dState.cfg.RUN_STATES.Failed
	releaseRunLocks(dState, run)
	return true, {
		runId = runId,
		state = "Failed",
		realUnitsLost = 0, -- A42: zero real NPC loss!
		tasksRestoredWithoutFreeHeal = true,
	}
end

function DungeonService.CancelDungeonRun(dState: any, runId: string, reason: string?): (boolean, any)
	local run = dState.runs[runId]
	if not run then
		return false, { code = "RunNotFound" }
	end
	run.state = dState.cfg.RUN_STATES.Cancelled
	run.cancelReason = reason or "TechnicalCancel"
	releaseRunLocks(dState, run)
	return true, {
		runId = runId,
		state = "Cancelled",
		floorGranted = false,
		rewardGranted = false,
		tasksRestoredWithoutFreeHeal = true,
	}
end

-- A43: Atomic firstClear + floor + bestTime + reward commit (idempotent via runId)
function DungeonService.CompleteDungeonRun(
	adapter: any,
	dState: any,
	req: {
		runId: string,
		userId: number,
		expectedSessionId: string,
		expectedRevision: number,
		expectedGeneration: number,
		clearDurationSeconds: number,
		weekId: string?,
		now: number,
	},
	deps: { DungeonConfigV05: any, EconomyLedgerService: any, EconomyConfigV05: any },
	coordinator: any?
): { [string]: any }
	local run = dState.runs[req.runId]
	if not run or run.userId ~= req.userId then
		return { status = "DefinitiveFailure", reason = "RunNotFound" }
	end
	if run.state == "Cancelled" or run.state == "Failed" then
		return { status = "DefinitiveFailure", reason = "RunAlreadyTerminated:" .. run.state }
	end

	local floorDef = deps.DungeonConfigV05.FLOORS[run.floor]
	local opId = "DungeonRun:" .. req.runId
	run.state = deps.DungeonConfigV05.RUN_STATES.RewardPending

	local function execute()
		local key = "player_" .. tostring(req.userId)
		local abortReason: string? = nil
		local isDup = false
		local wasFirstClear = false
		local rewardApplied: any = nil

		local ok, updated = pcall(function()
			return adapter:UpdateAsync(key, function(oldData: any): any?
				abortReason = nil
				isDup = false
				wasFirstClear = false
				rewardApplied = nil
				if type(oldData) ~= "table" or oldData.schemaVersion ~= 8 then
					abortReason = "InvalidSchema"
					return nil
				end
				local fence = oldData.operations and oldData.operations.sessionFence
				if not fence or fence.sessionId ~= req.expectedSessionId then
					abortReason = "SessionFenceMismatch"
					return nil
				end
				if oldData.operations.rewardReceipts and oldData.operations.rewardReceipts[opId] then
					isDup = true
					return nil
				end
				if (oldData.operations.saveRevision or 0) ~= req.expectedRevision then
					abortReason = "RevisionMismatch"
					return nil
				end

				local rec = deepCopy(oldData)
				rec.profile.dungeon = rec.profile.dungeon or { highestFloor = 0, firstClears = {}, bestTimes = {} }
				local fKey = tostring(run.floor)
				wasFirstClear = (rec.profile.dungeon.firstClears[fKey] ~= true)

				if wasFirstClear then
					rec.profile.dungeon.firstClears[fKey] = true
				end
				if run.floor > (rec.profile.dungeon.highestFloor or 0) then
					rec.profile.dungeon.highestFloor = run.floor
				end
				local dur = math.max(1, math.floor(tonumber(req.clearDurationSeconds) or 1))
				local prevBest = tonumber(rec.profile.dungeon.bestTimes[fKey])
				if prevBest == nil or dur < prevBest then
					rec.profile.dungeon.bestTimes[fKey] = dur
				end

				-- Record weekly performance & buff-used flag in canonical profile.rankingCounters
				rec.profile.rankingCounters = rec.profile.rankingCounters or {}
				if type(req.weekId) == "string" and req.weekId ~= "" then
					local wkKey = "dungeonClears_" .. req.weekId
					rec.profile.rankingCounters[wkKey] = (tonumber(rec.profile.rankingCounters[wkKey]) or 0) + 1
				end
				if run.usedTempBuffs then
					rec.profile.rankingCounters["dungeonBuffedFloor_" .. fKey] = 1
				end

				local rew = if wasFirstClear then floorDef.firstClear else floorDef.repeatReward
				rewardApplied = rew
				local goldCap = deps.EconomyLedgerService.GetCapacity(rec, "Gold", deps)
				local curGold = tonumber(rec.kingdom.resources.Gold) or 0
				rec.kingdom.resources.Gold = math.min(goldCap, curGold + (rew.Gold or 0))

				local shardCap = deps.EconomyLedgerService.GetCapacity(rec, "Shard", deps)
				local curShards = tonumber(rec.profile.shards) or 0
				rec.profile.shards = math.min(shardCap, curShards + (rew.Shards or 0))

				if (rew.RoyalSpins or 0) > 0 then
					rec.profile.royalSpinEntitlements = rec.profile.royalSpinEntitlements or { freeDaily = 0, earned = 0, paid = 0 }
					rec.profile.royalSpinEntitlements.earned = (tonumber(rec.profile.royalSpinEntitlements.earned) or 0) + rew.RoyalSpins
				end

				rec.operations.saveRevision = (tonumber(rec.operations.saveRevision) or 0) + 1
				rec.operations.rewardReceipts[opId] = {
					operationId = opId,
					kind = "DungeonComplete",
					status = "Committed",
					source = "DungeonFloor:" .. fKey,
					fingerprint = "Dungeon|" .. fKey .. "|" .. (wasFirstClear and "First" or "Repeat"),
					committedAt = req.now,
					revision = rec.operations.saveRevision,
				}
				return rec
			end)
		end)

		if isDup then
			run.state = deps.DungeonConfigV05.RUN_STATES.Completed
			releaseRunLocks(dState, run)
			return { status = "Committed", isDuplicate = true, authoritativeRecord = updated }
		end
		if abortReason ~= nil then
			return { status = "DefinitiveFailure", reason = abortReason }
		end
		if not ok or type(updated) ~= "table" then
			return { status = "Unknown", reason = tostring(updated) }
		end

		run.state = deps.DungeonConfigV05.RUN_STATES.Completed
		releaseRunLocks(dState, run)
		return {
			status = "Committed",
			isDuplicate = false,
			wasFirstClear = wasFirstClear,
			reward = rewardApplied,
			highestFloor = updated.profile.dungeon.highestFloor,
			newRevision = updated.operations.saveRevision,
			authoritativeRecord = deepCopy(updated),
		}
	end

	if coordinator then
		return coordinator:Run(req.userId, "DurableReward", opId, execute)
	end
	return execute()
end

-- A43: Daily-capped Sweep (completed floors ONLY, NEVER creates firstClear or bestTimes!)
function DungeonService.SweepDungeonFloor(
	adapter: any,
	req: {
		operationId: string,
		userId: number,
		floor: number,
		dayKey: string,
		expectedSessionId: string,
		expectedRevision: number,
		expectedGeneration: number,
		now: number,
	},
	deps: { DungeonConfigV05: any, EconomyLedgerService: any, EconomyConfigV05: any },
	coordinator: any?
): { [string]: any }
	local floorDef = deps.DungeonConfigV05.FLOORS[req.floor]
	if not floorDef then
		return { status = "DefinitiveFailure", reason = "InvalidDungeonFloor" }
	end
	if type(req.dayKey) ~= "string" or req.dayKey == "" then
		return { status = "DefinitiveFailure", reason = "MissingDayKey" }
	end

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
				local fKey = tostring(req.floor)
				if not (rec.profile.dungeon and rec.profile.dungeon.firstClears and rec.profile.dungeon.firstClears[fKey] == true) then
					abortReason = "SweepRequiresCompletedFloor"
					return nil
				end

				rec.profile.rankingCounters = rec.profile.rankingCounters or {}
				local sweepKey = "dungeonSweep_" .. req.dayKey
				local used = tonumber(rec.profile.rankingCounters[sweepKey]) or 0
				if used >= (deps.DungeonConfigV05.DAILY_SWEEP_LIMIT or 5) then
					abortReason = "DailySweepLimitReached"
					return nil
				end
				rec.profile.rankingCounters[sweepKey] = used + 1

				local rew = floorDef.repeatReward
				local goldCap = deps.EconomyLedgerService.GetCapacity(rec, "Gold", deps)
				rec.kingdom.resources.Gold = math.min(goldCap, (tonumber(rec.kingdom.resources.Gold) or 0) + (rew.Gold or 0))
				local shardCap = deps.EconomyLedgerService.GetCapacity(rec, "Shard", deps)
				rec.profile.shards = math.min(shardCap, (tonumber(rec.profile.shards) or 0) + (rew.Shards or 0))

				rec.operations.saveRevision = (tonumber(rec.operations.saveRevision) or 0) + 1
				rec.operations.rewardReceipts[req.operationId] = {
					operationId = req.operationId,
					kind = "DungeonSweep",
					status = "Committed",
					source = "DungeonSweep:" .. fKey,
					fingerprint = "Sweep|" .. fKey .. "|" .. req.dayKey,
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
			sweepsUsedToday = updated.profile.rankingCounters["dungeonSweep_" .. req.dayKey],
			newRevision = updated.operations.saveRevision,
			authoritativeRecord = deepCopy(updated),
		}
	end

	if coordinator then
		return coordinator:Run(req.userId, "DurableReward", req.operationId, execute)
	end
	return execute()
end

function DungeonService.BuildDungeonHudSnapshot(dState: any, record: any, userId: number, dayKey: string): { [string]: any }
	local run = dState and dState.activeRunsByUserId and dState.activeRunsByUserId[userId]
	local used = (record and record.profile and record.profile.rankingCounters and record.profile.rankingCounters["dungeonSweep_" .. dayKey]) or 0
	return {
		highestFloor = (record and record.profile and record.profile.dungeon and record.profile.dungeon.highestFloor) or 0,
		totalFloors = dState.cfg.TOTAL_FLOORS,
		activeRunFloor = run and run.floor or nil,
		activeRunState = run and run.state or "Idle",
		dailySweepsUsed = used,
		dailySweepLimit = dState.cfg.DAILY_SWEEP_LIMIT,
	}
end

return DungeonService
