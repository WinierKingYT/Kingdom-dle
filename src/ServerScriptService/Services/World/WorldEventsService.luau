--!strict
-- WorldEventsService.luau
-- R15 (A38-A40): Ancient Citadel 30-min competition (highest effective damage,
-- no last-hit steal, 0 paid damage, Crown economy/cosmetic only, Merge keeps
-- ownership) and World Boss 10-min RNG + pity guarantee, unique spawnId, R10
-- chunk protection hook, frozen combat-start scaling, R12 F02 shared cooldown,
-- overkill-excluded contribution, top-contributor bonus, and R3/R5 durable
-- reward settlement with zero double reward.
-- Pure standalone module (0 require(), 0 direct DataStoreService bindings).

local WorldEventsService = {}

local function isFiniteNumber(v: any): boolean
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

-- ============================================================================
-- ANCIENT CITADEL (A38, A40)
-- ============================================================================

function WorldEventsService.CreateCitadelState(worldRunId: string, cfg: { [string]: any }): { [string]: any }
	return {
		worldRunId = worldRunId,
		cfg = cfg,
		currentOwnerUserId = nil,
		activeContest = nil,
		nextContestSeq = 1,
		processedContests = {}, -- [contestId] = winnerUserId
	}
end

function WorldEventsService.StartCitadelContest(citadel: any, now: number): (boolean, any)
	if citadel.activeContest ~= nil and citadel.activeContest.finalized ~= true then
		return false, { code = "ContestAlreadyActive" }
	end
	local contestId = "citadel_" .. tostring(citadel.worldRunId) .. "_" .. tostring(citadel.nextContestSeq)
	citadel.nextContestSeq += 1
	local contest = {
		contestId = contestId,
		worldRunId = citadel.worldRunId,
		startedAt = now,
		endsAt = now + (citadel.cfg.CITADEL_CONTEST_DURATION_SEC or 300),
		contributions = {}, -- [userId] = effectiveDamage
		firstContributorOrder = {}, -- [userId] = orderIdx
		nextOrder = 1,
		guardian = {
			unitId = "citadel_guardian_" .. contestId,
			class = "Infantry",
			faction = "CitadelGuardian",
			alive = true,
			hp = 10000,
			defense = 10,
			x = 0,
			z = 0,
			worldRunId = citadel.worldRunId,
		},
		finalized = false,
		winnerUserId = nil,
	}
	citadel.activeContest = contest
	-- Note: citadel.currentOwnerUserId is RETAINED until FinalizeCitadelContest!
	return true, contest
end

-- Routes through R12 ExecuteAttack in "AncientCitadel" context (0 paid damage via R9, overkill excluded)
function WorldEventsService.RecordCitadelAttack(
	citadel: any,
	cState: any,
	userId: number,
	attacker: any,
	now: number,
	opts: { [string]: any }?,
	deps: {
		ArmyCombatServiceV05: any,
		ModifierServiceV05: any?,
		ModifierConfigV05: any?,
		CollectionService: any?,
		CollectionCatalogV05: any?,
	}
): (boolean, any)
	local contest = citadel.activeContest
	if not contest or contest.finalized then
		return false, { code = "NoActiveCitadelContest" }
	end
	local okHit, hitRes = deps.ArmyCombatServiceV05.ExecuteAttack(
		cState,
		attacker,
		contest.guardian,
		"AncientCitadel",
		now,
		opts,
		deps
	)
	if not okHit then
		return false, hitRes
	end
	local dmg = hitRes.actualDamage or 0
	if dmg > 0 then
		if contest.firstContributorOrder[userId] == nil then
			contest.firstContributorOrder[userId] = contest.nextOrder
			contest.nextOrder += 1
		end
		contest.contributions[userId] = (contest.contributions[userId] or 0) + dmg
	end
	return true, {
		contestId = contest.contestId,
		damageAdded = dmg,
		totalUserContribution = contest.contributions[userId] or 0,
	}
end

-- Highest valid effective contribution wins (NO last-hit steal!)
function WorldEventsService.FinalizeCitadelContest(citadel: any, now: number): (boolean, any)
	local contest = citadel.activeContest
	if not contest then
		return false, { code = "NoActiveCitadelContest" }
	end
	if contest.finalized then
		return true, { idempotent = true, winnerUserId = contest.winnerUserId }
	end

	local bestUid: number? = nil
	local bestDmg = 0
	local bestOrder = math.huge
	for uid, dmg in pairs(contest.contributions) do
		local ord = contest.firstContributorOrder[uid] or math.huge
		if dmg > bestDmg or (dmg == bestDmg and dmg > 0 and ord < bestOrder) then
			bestDmg = dmg
			bestUid = uid
			bestOrder = ord
		end
	end

	contest.finalized = true
	contest.finalizedAt = now
	if bestUid ~= nil then
		citadel.currentOwnerUserId = bestUid
		contest.winnerUserId = bestUid
	else
		-- Empty round retains previous owner (U18)
		contest.winnerUserId = citadel.currentOwnerUserId
	end
	citadel.processedContests[contest.contestId] = contest.winnerUserId

	return true, {
		idempotent = false,
		contestId = contest.contestId,
		winnerUserId = contest.winnerUserId,
		winningDamage = bestDmg,
	}
end

-- Crown grants economy & cosmetic ONLY — ZERO combat bonus (A38)
function WorldEventsService.GetCrownModifiers(citadel: any, userId: number): { [string]: number }
	if citadel and citadel.currentOwnerUserId == userId then
		return {
			productionRate = citadel.cfg.CROWN_ECONOMY_BONUS or 0.15,
			-- Explicitly NO soldierDamage / kingDamage / soldierHp!
		}
	end
	return {}
end

function WorldEventsService.OnCitadelOwnerMergedSameWorld(citadel: any, userId: number): boolean
	-- Merge NEVER drops existing Citadel crown ownership (A08, A38)
	return citadel.currentOwnerUserId == userId
end

-- ============================================================================
-- WORLD BOSS (A39, A40)
-- ============================================================================

function WorldEventsService.CreateWorldBossState(worldRunId: string, cfg: { [string]: any }): { [string]: any }
	return {
		worldRunId = worldRunId,
		cfg = cfg,
		consecutiveMisses = 0,
		lastRollAt = -1e9,
		activeBoss = nil,
		nextSpawnSeq = 1,
		distributedSpawns = {}, -- [spawnId] = { [userId] = true }
	}
end

function WorldEventsService.RollWorldBossSpawn(
	wbState: any,
	world: any,
	chunkId: string,
	now: number,
	rngFn: (() -> number)?,
	deps: { DynamicWorldService: any? }?
): (boolean, any)
	if wbState.activeBoss ~= nil and wbState.activeBoss.alive then
		return false, { code = "WorldBossAlreadyActive" }
	end
	if (now - wbState.lastRollAt) < (wbState.cfg.BOSS_ROLL_INTERVAL_SEC or 600) then
		return false, { code = "RollIntervalNotElapsed" }
	end
	wbState.lastRollAt = now

	local guaranteed = wbState.consecutiveMisses >= (wbState.cfg.BOSS_GUARANTEED_AFTER_MISSES or 5)
	local roll = if type(rngFn) == "function" then rngFn() else 0.5
	local spawned = guaranteed or (roll < (wbState.cfg.BOSS_BASE_SPAWN_CHANCE or 0.25))

	if not spawned then
		wbState.consecutiveMisses += 1
		return true, { spawned = false, consecutiveMisses = wbState.consecutiveMisses }
	end

	wbState.consecutiveMisses = 0
	local seq = wbState.nextSpawnSeq
	wbState.nextSpawnSeq += 1
	local spawnId = "wb_" .. tostring(wbState.worldRunId) .. "_" .. tostring(seq)
	local bossType = wbState.cfg.BOSS_TYPES[((seq - 1) % #wbState.cfg.BOSS_TYPES) + 1]

	-- Lock chunk via R10 DynamicWorldService so chunk refresh CANNOT delete active boss!
	if deps and deps.DynamicWorldService and type(deps.DynamicWorldService.TriggerWorldEventHook) == "function" then
		deps.DynamicWorldService.TriggerWorldEventHook(world, chunkId, "WorldBossR15", { spawnId = spawnId }, now)
	end

	local baseHp = wbState.cfg.BOSS_BASE_HP or 5000
	local boss = {
		spawnId = spawnId,
		bossType = bossType,
		chunkId = chunkId,
		worldRunId = wbState.worldRunId,
		unitId = "boss_" .. spawnId,
		class = "Infantry",
		faction = "WorldBoss",
		alive = true,
		hp = baseHp,
		maxHp = baseHp,
		defense = 12,
		x = 0,
		z = 0,
		combatStarted = false,
		scalingLocked = false,
		participantsAtStart = 1,
		contributions = {}, -- [userId] = effectiveDamage
		totalEffectiveDamage = 0,
		spawnedAt = now,
		defeatedAt = nil,
	}
	wbState.activeBoss = boss
	return true, { spawned = true, guaranteed = guaranteed, boss = boss }
end

-- Locks participant scaling ONCE when combat starts; routes attack via R12 (F02 shared cooldown + overkill excluded)
function WorldEventsService.RecordBossAttack(
	wbState: any,
	cState: any,
	userId: number,
	attacker: any,
	activeParticipantCount: number,
	now: number,
	opts: { [string]: any }?,
	deps: {
		ArmyCombatServiceV05: any,
		ModifierServiceV05: any?,
		ModifierConfigV05: any?,
		CollectionService: any?,
		CollectionCatalogV05: any?,
		DynamicWorldService: any?,
		world: any?,
	}
): (boolean, any)
	local boss = wbState.activeBoss
	if not boss or not boss.alive then
		return false, { code = "NoActiveWorldBoss" }
	end

	-- Controlled participant scaling locked at combat start (NO mid-fight HP inflation!)
	if not boss.scalingLocked then
		boss.combatStarted = true
		boss.scalingLocked = true
		local pCount = math.max(1, math.floor(activeParticipantCount or 1))
		boss.participantsAtStart = pCount
		local mult = 1 + (pCount - 1) * (wbState.cfg.BOSS_SCALING_PER_EXTRA_PLAYER or 0.35)
		boss.maxHp = math.floor((wbState.cfg.BOSS_BASE_HP or 5000) * mult)
		boss.hp = boss.maxHp
	end

	local okHit, hitRes = deps.ArmyCombatServiceV05.ExecuteAttack(
		cState,
		attacker,
		boss,
		"WorldBoss",
		now,
		opts,
		deps
	)
	if not okHit then
		return false, hitRes
	end

	local dmg = hitRes.actualDamage or 0
	if dmg > 0 then
		boss.contributions[userId] = (boss.contributions[userId] or 0) + dmg
		boss.totalEffectiveDamage += dmg
	end

	if not boss.alive then
		boss.defeatedAt = now
		if deps.DynamicWorldService and deps.world and type(deps.DynamicWorldService.ClearWorldEventHook) == "function" then
			deps.DynamicWorldService.ClearWorldEventHook(deps.world, boss.chunkId)
		end
	end

	return true, {
		spawnId = boss.spawnId,
		actualDamage = dmg,
		overkillExcluded = hitRes.overkillExcluded or 0,
		bossDefeated = not boss.alive,
		scalingLocked = boss.scalingLocked,
		bossMaxHp = boss.maxHp,
	}
end

-- Durable reward distribution via R3 DurableSettlement / R5 EconomyLedgerService with WorldBoss:<spawnId>:<userId> dedup
function WorldEventsService.DistributeBossRewards(
	wbState: any,
	adapter: any,
	fenceByUserId: { [number]: { expectedSessionId: string, expectedRevision: number, expectedGeneration: number } },
	now: number,
	deps: {
		EconomyLedgerService: any,
		EconomyConfigV05: any,
		DurableSettlement: any?,
		SchemaV8: any?,
	},
	coordinator: any?
): (boolean, any)
	local boss = wbState.activeBoss
	if not boss or boss.alive then
		return false, { code = "BossNotDefeatedYet" }
	end
	if boss.totalEffectiveDamage <= 0 then
		return false, { code = "NoValidContributions" }
	end

	-- Find top contributor deterministically
	local topUid: number? = nil
	local topDmg = -1
	local uids = {}
	for uid in pairs(boss.contributions) do
		table.insert(uids, uid)
	end
	table.sort(uids)
	for _, uid in ipairs(uids) do
		local d = boss.contributions[uid]
		if d > topDmg then
			topDmg = d
			topUid = uid
		end
	end

	wbState.distributedSpawns[boss.spawnId] = wbState.distributedSpawns[boss.spawnId] or {}
	local minRatio = wbState.cfg.BOSS_MIN_VALID_CONTRIBUTION_RATIO or 0.01
	local results: { [number]: any } = {}

	for _, uid in ipairs(uids) do
		local ratio = boss.contributions[uid] / boss.totalEffectiveDamage
		if ratio >= minRatio then
			local rewardId = "WorldBoss:" .. boss.spawnId .. ":" .. tostring(uid)
			local goldShare = math.max(1, math.floor((wbState.cfg.BOSS_BASE_REWARD_GOLD or 800) * ratio + 0.5))
			local shardShare = math.max(1, math.floor((wbState.cfg.BOSS_BASE_REWARD_SHARDS or 40) * ratio + 0.5))
			if uid == topUid then
				shardShare += (wbState.cfg.BOSS_TOP_CONTRIBUTOR_BONUS_SHARDS or 25)
			end
			local fence = fenceByUserId[uid]
			if fence and adapter and deps.EconomyLedgerService and type(deps.EconomyLedgerService.GrantReward) == "function" then
				local grantRes = deps.EconomyLedgerService.GrantReward(adapter, {
					operationId = rewardId,
					rewardId = rewardId,
					userId = uid,
					expectedSessionId = fence.expectedSessionId,
					expectedRevision = fence.expectedRevision,
					expectedGeneration = fence.expectedGeneration,
					now = now,
					source = "WorldBoss:" .. boss.bossType,
					immutableOutcome = {
						resources = { Gold = goldShare },
						shards = shardShare,
					},
				}, deps, coordinator)
				results[uid] = {
					rewardId = rewardId,
					isTopContributor = (uid == topUid),
					gold = goldShare,
					shards = shardShare,
					grantResult = grantRes,
				}
				if grantRes.status == "Committed" then
					wbState.distributedSpawns[boss.spawnId][uid] = true
				end
			else
				results[uid] = { rewardId = rewardId, skipped = true, reason = "MissingFenceOrAdapter" }
			end
		else
			results[uid] = { skipped = true, reason = "BelowMinContribution", ratio = ratio }
		end
	end

	return true, {
		spawnId = boss.spawnId,
		topContributorUserId = topUid,
		results = results,
	}
end

function WorldEventsService.BuildWorldEventsHudSnapshot(citadel: any, wbState: any): { [string]: any }
	local boss = wbState and wbState.activeBoss or nil
	return {
		citadelOwnerUserId = citadel and citadel.currentOwnerUserId or nil,
		citadelContestActive = citadel and citadel.activeContest ~= nil and not citadel.activeContest.finalized or false,
		activeBossSpawnId = boss and boss.alive and boss.spawnId or nil,
		activeBossType = boss and boss.alive and boss.bossType or nil,
		activeBossHp = boss and boss.alive and boss.hp or 0,
		activeBossMaxHp = boss and boss.alive and boss.maxHp or 0,
		bossConsecutiveMisses = wbState and wbState.consecutiveMisses or 0,
	}
end

return WorldEventsService
