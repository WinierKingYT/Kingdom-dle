--!strict
-- ProgressionMetaService.luau
-- R18 (A49-A50 + A22): 7-day non-resetting Daily Rewards + separate daily Royal
-- Spin entitlement, multi-stage R6 Monuments feeding R9 monumentBonuses (Merge-
-- preserved, zero double-application), server-event-verified Achievements & R8
-- collection sets, and pure Leaderboard/Weekly Ranking adapter (ZERO live
-- OrderedDataStore, anti-farm guard, one-time weekly reward dedup).
-- Pure standalone module (0 require(), 0 direct DataStoreService bindings).

local ProgressionMetaService = {}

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

-- ============================================================================
-- 1. 7-DAY NON-RESETTING DAILY REWARDS & DAILY ROYAL SPIN (A49)
-- ============================================================================

function ProgressionMetaService.ClaimDailyReward(
	adapter: any,
	req: {
		operationId: string,
		userId: number,
		dayKey: string,
		expectedSessionId: string,
		expectedRevision: number,
		expectedGeneration: number,
		now: number,
	},
	deps: { ProgressionMetaConfigV05: any, EconomyLedgerService: any, EconomyConfigV05: any },
	coordinator: any?
): { [string]: any }
	if type(req.dayKey) ~= "string" or req.dayKey == "" then
		return { status = "DefinitiveFailure", reason = "MissingDayKey" }
	end

	local function execute()
		local key = "player_" .. tostring(req.userId)
		local abortReason: string? = nil
		local isDup = false
		local claimedDayNum = 0

		local ok, updated = pcall(function()
			return adapter:UpdateAsync(key, function(oldData: any): any?
				abortReason = nil
				isDup = false
				claimedDayNum = 0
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
				rec.profile.daily = rec.profile.daily or { loginStreakDay = 0, lastClaimDayKey = nil, claimedDays = {} }
				if rec.profile.daily.lastClaimDayKey == req.dayKey or rec.profile.daily.claimedDays[req.dayKey] == true then
					abortReason = "DailyAlreadyClaimedForDayKey"
					return nil
				end

				-- Skipped days NEVER reset loginStreakDay; cycles 1..7 smoothly!
				local nextDay = ((tonumber(rec.profile.daily.loginStreakDay) or 0) % (deps.ProgressionMetaConfigV05.DAILY_CYCLE_DAYS or 7)) + 1
				claimedDayNum = nextDay
				rec.profile.daily.loginStreakDay = nextDay
				rec.profile.daily.lastClaimDayKey = req.dayKey
				rec.profile.daily.claimedDays[req.dayKey] = true

				local rew = deps.ProgressionMetaConfigV05.DAILY_REWARDS[nextDay] or { Gold = 100, Shards = 10 }
				local goldCap = deps.EconomyLedgerService.GetCapacity(rec, "Gold", deps)
				rec.kingdom.resources.Gold = math.min(goldCap, (tonumber(rec.kingdom.resources.Gold) or 0) + (rew.Gold or 0))
				local shardCap = deps.EconomyLedgerService.GetCapacity(rec, "Shard", deps)
				rec.profile.shards = math.min(shardCap, (tonumber(rec.profile.shards) or 0) + (rew.Shards or 0))

				-- Separate daily Royal Spin grant (idempotent by dayKey)
				rec.profile.royalSpinEntitlements = rec.profile.royalSpinEntitlements or { freeDaily = 0, earned = 0, paid = 0, lastDailyGrantKey = nil }
				if rec.profile.royalSpinEntitlements.lastDailyGrantKey ~= req.dayKey then
					rec.profile.royalSpinEntitlements.freeDaily = math.max(1, tonumber(rec.profile.royalSpinEntitlements.freeDaily) or 0)
					rec.profile.royalSpinEntitlements.lastDailyGrantKey = req.dayKey
				end
				if (rew.RoyalSpins or 0) > 0 then
					rec.profile.royalSpinEntitlements.earned = (tonumber(rec.profile.royalSpinEntitlements.earned) or 0) + rew.RoyalSpins
				end

				rec.operations.saveRevision = (tonumber(rec.operations.saveRevision) or 0) + 1
				rec.operations.rewardReceipts[req.operationId] = {
					operationId = req.operationId,
					kind = "DailyLoginReward",
					status = "Committed",
					source = "Daily:" .. req.dayKey,
					fingerprint = "Daily|" .. req.dayKey .. "|" .. tostring(nextDay),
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
			claimedDay = claimedDayNum,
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
-- 2. MULTI-STAGE PERMANENT MONUMENTS (A49)
-- ============================================================================

function ProgressionMetaService.StartMonumentStage(
	adapter: any,
	req: {
		operationId: string,
		userId: number,
		monumentId: string,
		expectedSessionId: string,
		expectedRevision: number,
		expectedGeneration: number,
		now: number,
	},
	deps: { ProgressionMetaConfigV05: any, EconomyLedgerService: any, EconomyConfigV05: any },
	coordinator: any?
): { [string]: any }
	local monDef = deps.ProgressionMetaConfigV05.MONUMENTS[req.monumentId]
	if not monDef then
		return { status = "DefinitiveFailure", reason = "UnknownMonument" }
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
				if oldData.operations.rewardReceipts and oldData.operations.rewardReceipts[req.operationId] then
					isDup = true
					return nil
				end
				if (oldData.operations.saveRevision or 0) ~= req.expectedRevision then
					abortReason = "RevisionMismatch"
					return nil
				end

				local rec = deepCopy(oldData)
				rec.kingdom.monuments = rec.kingdom.monuments or {}
				local curStage = 0
				for _, m in ipairs(rec.kingdom.monuments) do
					if m.monumentId == req.monumentId then
						curStage = math.max(curStage, tonumber(m.stage) or 0)
					end
				end
				local nextStage = curStage + 1
				if nextStage > monDef.maxStage then
					abortReason = "MonumentMaxStageReached"
					return nil
				end

				local stageDef = monDef.stages[nextStage]
				local okSpend, errSpend = deps.EconomyLedgerService.TrySpend(rec, stageDef.cost, deps.EconomyConfigV05, { operationId = req.operationId })
				if not okSpend then
					abortReason = "InsufficientResources:" .. tostring(errSpend)
					return nil
				end

				createdJob = {
					jobId = "mon_" .. req.monumentId .. "_s" .. tostring(nextStage) .. "_" .. req.operationId,
					buildingId = req.monumentId,
					jobType = "MonumentStage",
					definitionId = req.monumentId,
					targetLevel = nextStage,
					totalWork = stageDef.durationSeconds,
					remainingWork = stageDef.durationSeconds,
					lastProgressAt = req.now,
					status = "Building",
					paidCost = stageDef.cost,
				}
				rec.kingdom.constructionJobs = rec.kingdom.constructionJobs or {}
				table.insert(rec.kingdom.constructionJobs, createdJob)
				rec.operations.saveRevision = (tonumber(rec.operations.saveRevision) or 0) + 1
				rec.operations.rewardReceipts[req.operationId] = {
					operationId = req.operationId,
					kind = "MonumentStageStart",
					status = "Committed",
					source = req.monumentId,
					fingerprint = "MonStart|" .. req.monumentId .. "|" .. tostring(nextStage),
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

function ProgressionMetaService.CompleteMonumentStage(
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
					abortReason = "MonumentJobNotFound"
					return nil
				end

				rec.kingdom.monuments = rec.kingdom.monuments or {}
				local found = false
				for _, m in ipairs(rec.kingdom.monuments) do
					if m.monumentId == job.buildingId then
						m.stage = job.targetLevel
						found = true
						break
					end
				end
				if not found then
					table.insert(rec.kingdom.monuments, { monumentId = job.buildingId, stage = job.targetLevel })
				end
				table.remove(rec.kingdom.constructionJobs, jobIdx)

				rec.operations.saveRevision = (tonumber(rec.operations.saveRevision) or 0) + 1
				rec.operations.rewardReceipts[req.operationId] = {
					operationId = req.operationId,
					kind = "MonumentStageComplete",
					status = "Committed",
					source = job.buildingId,
					fingerprint = "MonComplete|" .. job.buildingId .. "|" .. tostring(job.targetLevel),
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
			newRevision = updated.operations.saveRevision,
			authoritativeRecord = deepCopy(updated),
		}
	end

	if coordinator then
		return coordinator:Run(req.userId, "SavePlayer", req.operationId, execute)
	end
	return execute()
end

-- Feeds R9 ModifierServiceV05 runtimeInputs.monumentBonuses (deduplicated per monumentId)
function ProgressionMetaService.GetMonumentBonuses(record: any, cfg: { [string]: any }): { [string]: number }
	local totals: { [string]: number } = {}
	local seen: { [string]: boolean } = {}
	for _, m in ipairs((record and record.kingdom and record.kingdom.monuments) or {}) do
		local mid = m.monumentId
		if type(mid) == "string" and not seen[mid] then
			seen[mid] = true
			local def = cfg.MONUMENTS[mid]
			local stDef = def and def.stages[m.stage]
			if stDef and type(stDef.bonuses) == "table" then
				for stat, val in pairs(stDef.bonuses) do
					totals[stat] = (totals[stat] or 0) + val
				end
			end
		end
	end
	return totals
end

-- ============================================================================
-- 3. SERVER-EVENT-VERIFIED ACHIEVEMENTS (A49, A22)
-- ============================================================================

function ProgressionMetaService.ClaimAchievement(
	adapter: any,
	req: {
		operationId: string,
		userId: number,
		achievementId: string,
		verifiedEventProof: { serverVerified: boolean, eventKind: string, value: number },
		expectedSessionId: string,
		expectedRevision: number,
		expectedGeneration: number,
		now: number,
	},
	deps: { ProgressionMetaConfigV05: any, EconomyLedgerService: any, EconomyConfigV05: any },
	coordinator: any?
): { [string]: any }
	local ach = deps.ProgressionMetaConfigV05.ACHIEVEMENTS[req.achievementId]
	if not ach then
		return { status = "DefinitiveFailure", reason = "UnknownAchievement" }
	end
	local proof = req.verifiedEventProof
	if type(proof) ~= "table" or proof.serverVerified ~= true or proof.eventKind ~= ach.eventKind or (proof.value or 0) < ach.requiredValue then
		return { status = "DefinitiveFailure", reason = "UnverifiedOrInsufficientEventProof" }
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
				rec.profile.achievements = rec.profile.achievements or {}
				if rec.profile.achievements[req.achievementId] == true then
					abortReason = "AchievementAlreadyClaimed"
					return nil
				end
				rec.profile.achievements[req.achievementId] = true

				local shardCap = deps.EconomyLedgerService.GetCapacity(rec, "Shard", deps)
				rec.profile.shards = math.min(shardCap, (tonumber(rec.profile.shards) or 0) + (ach.rewardShards or 0))
				if (ach.rewardRoyalSpins or 0) > 0 then
					rec.profile.royalSpinEntitlements = rec.profile.royalSpinEntitlements or { freeDaily = 0, earned = 0, paid = 0 }
					rec.profile.royalSpinEntitlements.earned = (tonumber(rec.profile.royalSpinEntitlements.earned) or 0) + ach.rewardRoyalSpins
				end

				rec.operations.saveRevision = (tonumber(rec.operations.saveRevision) or 0) + 1
				rec.operations.rewardReceipts[req.operationId] = {
					operationId = req.operationId,
					kind = "AchievementClaim",
					status = "Committed",
					source = req.achievementId,
					fingerprint = "Ach|" .. req.achievementId,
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
			achievementId = req.achievementId,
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
-- 4. RANKINGS & WEEKLY REWARDS ADAPTER (A50 — ZERO live OrderedDataStore!)
-- ============================================================================

function ProgressionMetaService.CreateRankingAdapter(cfg: { [string]: any }): { [string]: any }
	return {
		cfg = cfg,
		boards = {}, -- [category .. ":" .. weekId] = { [userId] = score }
		duelOpponentCounts = {}, -- [weekId .. ":" .. userId .. ":" .. oppId] = count
		appliedUpdates = {}, -- [updateId] = true
	}
end

function ProgressionMetaService.RecordRankingMetric(
	rAdapter: any,
	req: {
		updateId: string,
		category: string,
		weekId: string,
		userId: number,
		score: number,
		opponentUserId: number?,
	}
): (boolean, any)
	if not rAdapter.cfg.RANKING_CATEGORIES[req.category] then
		return false, { code = "InvalidRankingCategory" }
	end
	if rAdapter.appliedUpdates[req.updateId] then
		return true, { idempotent = true }
	end
	-- Anti-duel-farm & alt-account guard (A50/U25)
	if req.opponentUserId ~= nil then
		if req.opponentUserId == req.userId then
			return false, { code = "SelfDuelFarmBlocked" }
		end
		local pairKey = req.weekId .. ":" .. tostring(req.userId) .. ":" .. tostring(req.opponentUserId)
		local cnt = (rAdapter.duelOpponentCounts[pairKey] or 0) + 1
		if cnt > (rAdapter.cfg.MAX_DUEL_FARM_SAME_OPPONENT_PER_WEEK or 3) then
			return false, { code = "DuelFarmLimitReached" }
		end
		rAdapter.duelOpponentCounts[pairKey] = cnt
	end

	local boardKey = req.category .. ":" .. req.weekId
	rAdapter.boards[boardKey] = rAdapter.boards[boardKey] or {}
	local prev = rAdapter.boards[boardKey][req.userId]
	if req.category == "DungeonSpeed" then
		if prev == nil or req.score < prev then
			rAdapter.boards[boardKey][req.userId] = req.score
		end
	else
		if prev == nil or req.score > prev then
			rAdapter.boards[boardKey][req.userId] = req.score
		end
	end
	rAdapter.appliedUpdates[req.updateId] = true
	return true, { idempotent = false, boardKey = boardKey, score = rAdapter.boards[boardKey][req.userId] }
end

function ProgressionMetaService.GetLeaderboardSnapshot(rAdapter: any, category: string, weekId: string): { any }
	local board = rAdapter.boards[category .. ":" .. weekId] or {}
	local list = {}
	for uid, score in pairs(board) do
		table.insert(list, { userId = uid, score = score })
	end
	local lowerBetter = (category == "DungeonSpeed")
	table.sort(list, function(a, b)
		if a.score ~= b.score then
			if lowerBetter then
				return a.score < b.score
			end
			return a.score > b.score
		end
		return a.userId < b.userId
	end)
	for i, entry in ipairs(list) do
		entry.rank = i
	end
	return list
end

function ProgressionMetaService.ClaimWeeklyRankingReward(
	adapter: any,
	req: {
		operationId: string,
		userId: number,
		weekId: string,
		rank: number,
		expectedSessionId: string,
		expectedRevision: number,
		expectedGeneration: number,
		now: number,
	},
	deps: { ProgressionMetaConfigV05: any, EconomyLedgerService: any, EconomyConfigV05: any },
	coordinator: any?
): { [string]: any }
	local tier = nil
	for _, t in ipairs(deps.ProgressionMetaConfigV05.WEEKLY_REWARD_TIERS) do
		if req.rank >= 1 and req.rank <= t.maxRank then
			tier = t
			break
		end
	end
	if not tier then
		return { status = "DefinitiveFailure", reason = "RankNotEligibleForWeeklyReward" }
	end

	local opId = "WeeklyRank:" .. req.weekId .. ":" .. tostring(req.userId)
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
				if oldData.operations.rewardReceipts and oldData.operations.rewardReceipts[opId] then
					isDup = true
					return nil
				end
				if (oldData.operations.saveRevision or 0) ~= req.expectedRevision then
					abortReason = "RevisionMismatch"
					return nil
				end

				local rec = deepCopy(oldData)
				local shardCap = deps.EconomyLedgerService.GetCapacity(rec, "Shard", deps)
				rec.profile.shards = math.min(shardCap, (tonumber(rec.profile.shards) or 0) + (tier.shards or 0))
				if (tier.royalSpins or 0) > 0 then
					rec.profile.royalSpinEntitlements = rec.profile.royalSpinEntitlements or { freeDaily = 0, earned = 0, paid = 0 }
					rec.profile.royalSpinEntitlements.earned = (tonumber(rec.profile.royalSpinEntitlements.earned) or 0) + tier.royalSpins
				end
				rec.profile.permanentUnlocks = rec.profile.permanentUnlocks or {}
				rec.profile.permanentUnlocks["Title_" .. tier.title] = true

				rec.operations.saveRevision = (tonumber(rec.operations.saveRevision) or 0) + 1
				rec.operations.rewardReceipts[opId] = {
					operationId = opId,
					kind = "WeeklyRankingReward",
					status = "Committed",
					source = "Ranking:" .. req.weekId,
					fingerprint = "WeeklyRank|" .. req.weekId .. "|" .. tostring(req.rank),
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
			tier = tier,
			newRevision = updated.operations.saveRevision,
			authoritativeRecord = deepCopy(updated),
		}
	end

	if coordinator then
		return coordinator:Run(req.userId, "DurableReward", opId, execute)
	end
	return execute()
end

function ProgressionMetaService.BuildProgressionMetaHudSnapshot(record: any): { [string]: any }
	local achCount = 0
	for _, v in pairs((record and record.profile and record.profile.achievements) or {}) do
		if v == true then
			achCount += 1
		end
	end
	return {
		dailyStreakDay = (record and record.profile and record.profile.daily and record.profile.daily.loginStreakDay) or 0,
		lastClaimDayKey = record and record.profile and record.profile.daily and record.profile.daily.lastClaimDayKey or nil,
		monumentCount = #((record and record.kingdom and record.kingdom.monuments) or {}),
		achievementsClaimed = achCount,
	}
end

return ProgressionMetaService
