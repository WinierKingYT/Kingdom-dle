--!strict
-- ArmyCombatServiceV05.luau
-- R12 + P3-G0: Single attack authority (F02), authoritative battle registry
-- (zero forged victories), mandatory security contexts, +25% counter triangle,
-- deterministic Mage AoE, overkill-excluded damage, kill dedup, 4 positional
-- formations with zero hidden multipliers, army group isolation & guard
-- protection, command generation fencing (F07), durable real unit death vs
-- temporary copy isolation, and real R7 StartTraining paid auto-replenishment.
-- Pure standalone module (0 require(), 0 direct DataStoreService bindings).

local ArmyCombatServiceV05 = {}

local function isFiniteNumber(v: any): boolean
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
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

local function distance2D(ax: number, az: number, bx: number, bz: number): number
	local dx = ax - bx
	local dz = az - bz
	return math.sqrt(dx * dx + dz * dz)
end

function ArmyCombatServiceV05.CreateCombatState(worldRunId: string, cfg: { [string]: any }): { [string]: any }
	return {
		worldRunId = worldRunId,
		cfg = cfg,
		groups = {}, -- [groupId] = { groupId, userId, formation, unitIds, commandGeneration, activeCommand, targetId }
		unitGroupMap = {}, -- [unitId] = groupId
		battles = {}, -- [battleId] = authoritative battle record
		processedKills = {}, -- [killId] = true
		processedAutoReplenishDeaths = {}, -- [deathId] = operationId
		pendingReplenishRetries = {}, -- [deathId] = { userId, unitClass, sourceBuildingId, createdAt }
	}
end

-- P3-G0: Authoritative server-side battle registry (cannot be forged via boolean)
function ArmyCombatServiceV05.StartAuthoritativeBattle(
	cState: any,
	req: {
		battleId: string,
		contextName: string,
		chunkId: string?,
		chunkGeneration: number?,
		enemyUnitIds: { string },
		now: number,
	}
): (boolean, any)
	if type(req) ~= "table" or type(req.battleId) ~= "string" or req.battleId == "" then
		return false, { code = "InvalidBattleId" }
	end
	if not cState.cfg.COMBAT_CONTEXTS[req.contextName] then
		return false, { code = "InvalidCombatContext" }
	end
	if cState.battles[req.battleId] ~= nil then
		return false, { code = "BattleAlreadyExists" }
	end
	if type(req.enemyUnitIds) ~= "table" or #req.enemyUnitIds == 0 then
		return false, { code = "MissingBattleEnemies" }
	end

	local enemySet: { [string]: boolean } = {}
	for _, eid in ipairs(req.enemyUnitIds) do
		if type(eid) == "string" and eid ~= "" then
			enemySet[eid] = true
		end
	end

	local rec = {
		battleId = req.battleId,
		worldRunId = cState.worldRunId,
		contextName = req.contextName,
		chunkId = req.chunkId,
		chunkGeneration = req.chunkGeneration,
		startedAt = req.now or 0,
		completedAt = nil,
		completed = false,
		winnerUserId = nil,
		enemyUnitIds = enemySet,
		defeatedEnemyIds = {},
		participants = {}, -- [userId] = true
		contributionsByUserId = {}, -- [userId] = effectiveDamage
		firstContributorUserId = nil,
	}
	cState.battles[req.battleId] = rec
	return true, rec
end

function ArmyCombatServiceV05.GetAuthoritativeBattleRecord(cState: any, battleId: string): any?
	if type(cState) ~= "table" or type(cState.battles) ~= "table" or type(battleId) ~= "string" then
		return nil
	end
	return cState.battles[battleId]
end

local function updateAuthoritativeBattle(
	battle: any,
	attacker: any,
	actualDamage: number,
	killedTargetIds: { string },
	now: number
)
	if not battle or battle.completed then
		return
	end
	local uid = attacker.ownerUserId
	if type(uid) == "number" and uid > 0 then
		battle.participants[uid] = true
		if battle.firstContributorUserId == nil and actualDamage > 0 then
			battle.firstContributorUserId = uid
		end
		battle.contributionsByUserId[uid] = (battle.contributionsByUserId[uid] or 0) + actualDamage
	end
	for _, kid in ipairs(killedTargetIds) do
		if battle.enemyUnitIds[kid] then
			battle.defeatedEnemyIds[kid] = true
		end
	end

	-- Check if all registered enemies are defeated
	local allDefeated = true
	for eid in pairs(battle.enemyUnitIds) do
		if not battle.defeatedEnemyIds[eid] then
			allDefeated = false
			break
		end
	end
	if allDefeated then
		battle.completed = true
		battle.completedAt = now
		-- Deterministic winner: highest effective contribution, tie-break by first valid contributor
		local bestUid = battle.firstContributorUserId
		local bestDmg = -1
		local uids = {}
		for pUid in pairs(battle.contributionsByUserId) do
			table.insert(uids, pUid)
		end
		table.sort(uids)
		for _, pUid in ipairs(uids) do
			local dmg = battle.contributionsByUserId[pUid]
			if dmg > bestDmg then
				bestDmg = dmg
				bestUid = pUid
			end
		end
		battle.winnerUserId = bestUid
	end
end

function ArmyCombatServiceV05.CreateOrUpdateArmyGroup(
	cState: any,
	userId: number,
	groupId: string,
	units: { any },
	formationName: string
): (boolean, any)
	if type(groupId) ~= "string" or groupId == "" then
		return false, { code = "InvalidGroupId" }
	end
	if not cState.cfg.FORMATIONS[formationName] then
		return false, { code = "InvalidFormation", formation = formationName }
	end
	if type(units) ~= "table" then
		return false, { code = "InvalidUnitsList" }
	end

	local seenInCall: { [string]: boolean } = {}
	for _, u in ipairs(units) do
		local uid = u.unitId
		if type(uid) ~= "string" or uid == "" then
			return false, { code = "InvalidUnitId" }
		end
		if seenInCall[uid] then
			return false, { code = "DuplicateUnitInGroup", unitId = uid }
		end
		seenInCall[uid] = true
		if u.ownerUserId ~= userId then
			return false, { code = "UnitNotOwnedByPlayer", unitId = uid }
		end
		if u.isTemporaryCopy == true then
			return false, { code = "TemporaryCopyCannotJoinRealGroup", unitId = uid }
		end
		if u.isGuard == true then
			return false, { code = "GuardUnitProtected", unitId = uid }
		end
		local existingGroup = cState.unitGroupMap[uid]
		if existingGroup ~= nil and existingGroup ~= groupId then
			return false, { code = "UnitAlreadyInAnotherGroup", unitId = uid, existingGroupId = existingGroup }
		end
	end

	local prevGroup = cState.groups[groupId]
	if prevGroup then
		for _, oldUid in ipairs(prevGroup.unitIds) do
			if cState.unitGroupMap[oldUid] == groupId then
				cState.unitGroupMap[oldUid] = nil
			end
		end
	end

	local unitIds: { string } = {}
	for _, u in ipairs(units) do
		table.insert(unitIds, u.unitId)
		cState.unitGroupMap[u.unitId] = groupId
	end

	local group = {
		groupId = groupId,
		userId = userId,
		formation = formationName,
		unitIds = unitIds,
		commandGeneration = (prevGroup and prevGroup.commandGeneration or 0) + 1,
		activeCommand = prevGroup and prevGroup.activeCommand or "Hold",
		targetId = nil,
	}
	cState.groups[groupId] = group
	return true, group
end

function ArmyCombatServiceV05.ComputeFormationPositions(
	cfg: { [string]: any },
	formationName: string,
	anchorX: number,
	anchorZ: number,
	headingRad: number,
	units: { any }
): (boolean, any)
	local form = cfg.FORMATIONS[formationName]
	if not form then
		return false, { code = "InvalidFormation" }
	end

	local cosH = math.cos(headingRad or 0)
	local sinH = math.sin(headingRad or 0)

	local front = {}
	local back = {}
	for _, u in ipairs(units) do
		local cDef = cfg.CLASSES[u.class]
		if cDef and cDef.isRanged then
			table.insert(back, u)
		else
			table.insert(front, u)
		end
	end
	table.sort(front, function(a, b)
		return tostring(a.unitId) < tostring(b.unitId)
	end)
	table.sort(back, function(a, b)
		return tostring(a.unitId) < tostring(b.unitId)
	end)

	local positions = {}
	local function placeRow(row: { any }, depth: number, role: string)
		local n = #row
		local half = (n - 1) / 2
		for i, u in ipairs(row) do
			local lateral = (i - 1 - half) * form.spacing
			local wx = anchorX + depth * cosH - lateral * sinH
			local wz = anchorZ + depth * sinH + lateral * cosH
			table.insert(positions, {
				unitId = u.unitId,
				class = u.class,
				role = role,
				x = wx,
				z = wz,
			})
		end
	end

	placeRow(front, form.frontlineDepth, "Frontline")
	placeRow(back, form.rangedDepth, "Ranged")

	return true, {
		formation = formationName,
		damageMultiplier = 1.0,
		defenseMultiplier = 1.0,
		positions = positions,
	}
end

function ArmyCombatServiceV05.IssueGroupCommand(
	cState: any,
	userId: number,
	groupId: string,
	commandType: string,
	payload: { [string]: any }?,
	_now: number
): (boolean, any)
	local group = cState.groups[groupId]
	if not group then
		return false, { code = "GroupNotFound" }
	end
	if group.userId ~= userId then
		return false, { code = "NotGroupOwner" }
	end
	local cmdDef = cState.cfg.COMMANDS[commandType]
	if not cmdDef then
		return false, { code = "InvalidCommand", commandType = commandType }
	end

	group.activeCommand = commandType
	if cmdDef.resetsAttackOrder then
		group.commandGeneration += 1
		group.targetId = nil
	else
		group.targetId = payload and payload.targetId or nil
	end

	return true, {
		groupId = groupId,
		activeCommand = group.activeCommand,
		commandGeneration = group.commandGeneration,
		targetId = group.targetId,
	}
end

function ArmyCombatServiceV05.ExecuteAttack(
	cState: any,
	attacker: any,
	target: any,
	contextName: string,
	now: number,
	opts: { [string]: any }?,
	deps: {
		ModifierServiceV05: any?,
		ModifierConfigV05: any?,
		CollectionService: any?,
		CollectionCatalogV05: any?,
	}?
): (boolean, any)
	local ctxDef = cState.cfg.COMBAT_CONTEXTS[contextName]
	if not ctxDef then
		return false, { code = "InvalidCombatContext", contextName = contextName }
	end
	if not isFiniteNumber(now) then
		return false, { code = "InvalidTime" }
	end
	if type(attacker) ~= "table" or type(target) ~= "table" then
		return false, { code = "InvalidCombatant" }
	end
	if attacker.alive ~= true or (attacker.hp or 0) <= 0 then
		return false, { code = "AttackerDead" }
	end
	if target.alive ~= true or (target.hp or 0) <= 0 then
		return false, { code = "TargetDead" }
	end
	-- Mandatory worldRunId check
	if type(attacker.worldRunId) ~= "string" or attacker.worldRunId ~= cState.worldRunId then
		return false, { code = "StaleWorldRunId" }
	end
	if type(target.worldRunId) ~= "string" or target.worldRunId ~= cState.worldRunId then
		return false, { code = "StaleWorldRunId" }
	end

	-- P3-G0: Mandatory session active check when sessionContext supplied
	if opts and opts.sessionActive == false then
		return false, { code = "DisconnectedSessionCannotAttack" }
	end

	-- P3-G0: Mandatory battle membership & generation checks
	local battle = nil
	if opts and type(opts.battleId) == "string" and opts.battleId ~= "" then
		battle = cState.battles[opts.battleId]
		if not battle then
			return false, { code = "UnknownBattleId" }
		end
		if battle.contextName ~= contextName then
			return false, { code = "BattleContextMismatch" }
		end
		if battle.completed then
			return false, { code = "BattleAlreadyCompleted" }
		end
		if not battle.enemyUnitIds[target.unitId] then
			return false, { code = "TargetNotInBattle" }
		end
		if battle.chunkGeneration ~= nil and opts.expectedChunkGeneration ~= nil and battle.chunkGeneration ~= opts.expectedChunkGeneration then
			return false, { code = "StaleChunkGeneration" }
		end
	end

	if opts and opts.expectedChunkGeneration ~= nil and attacker.chunkGeneration ~= nil and attacker.chunkGeneration ~= opts.expectedChunkGeneration then
		return false, { code = "StaleChunkGeneration" }
	end
	if opts and opts.expectedNpcGeneration ~= nil and attacker.npcGeneration ~= opts.expectedNpcGeneration then
		return false, { code = "StaleNpcGeneration" }
	end
	if opts and opts.expectedCommandGeneration ~= nil and attacker.commandGeneration ~= opts.expectedCommandGeneration then
		return false, { code = "StaleCommandGeneration" }
	end

	-- Hostility & PvP territory protection (A40)
	if attacker.faction == target.faction then
		return false, { code = "NotHostile" }
	end
	if attacker.ownerUserId ~= nil and attacker.ownerUserId == target.ownerUserId then
		return false, { code = "FriendlyFireBlocked" }
	end
	if (contextName == "WorldCombat" or contextName == "Conquest") and attacker.ownerUserId ~= nil and target.ownerUserId ~= nil then
		return false, { code = "PvPOpenWorldAttackForbidden" }
	end

	if opts and opts.inSafeVillageRing == true and opts.isBanditCounterattack ~= true then
		return false, { code = "SafeRingProtected" }
	end

	local atkClass = cState.cfg.CLASSES[attacker.class]
	if not atkClass then
		return false, { code = "UnknownAttackerClass" }
	end

	-- Single attack cooldown authority (F02)
	local cooldown = attacker.attackCooldown or atkClass.attackCooldown
	if attacker.lastAttackAt ~= nil and (now - attacker.lastAttackAt) < cooldown then
		return false, { code = "OnCooldown", remaining = cooldown - (now - attacker.lastAttackAt) }
	end

	local dist = distance2D(attacker.x or 0, attacker.z or 0, target.x or 0, target.z or 0)
	local range = attacker.attackRange or atkClass.attackRange
	if dist > range then
		return false, { code = "OutOfRange", distance = dist, range = range }
	end

	if atkClass.isRanged then
		if opts and opts.requireLoS == true and type(opts.losChecker) ~= "function" then
			return false, { code = "MissingLineOfSightChecker" }
		end
		if opts and type(opts.losChecker) == "function" then
			local hasLos = opts.losChecker(attacker, target)
			if not hasLos then
				return false, { code = "LineOfSightBlocked" }
			end
		end
	end

	local baseAtk = attacker.attack or atkClass.attack
	local effectiveAtk = baseAtk
	if deps and deps.ModifierServiceV05 and deps.ModifierConfigV05 and opts and opts.attackerRecord then
		local evalRes = deps.ModifierServiceV05.EvaluateStat(
			baseAtk,
			"soldierDamage",
			opts.attackerRecord,
			contextName,
			opts.attackerRuntimeInputs,
			deps
		)
		if type(evalRes) == "table" and isFiniteNumber(evalRes.finalValue) then
			effectiveAtk = evalRes.finalValue
		end
	end

	local defClass = cState.cfg.CLASSES[target.class]
	local baseDef = target.defense or (defClass and defClass.defense) or 0
	local effectiveDef = baseDef
	if deps and deps.ModifierServiceV05 and deps.ModifierConfigV05 and opts and opts.defenderRecord then
		local evalRes = deps.ModifierServiceV05.EvaluateStat(
			baseDef,
			"soldierDefense",
			opts.defenderRecord,
			contextName,
			opts.defenderRuntimeInputs,
			deps
		)
		if type(evalRes) == "table" and isFiniteNumber(evalRes.finalValue) then
			effectiveDef = evalRes.finalValue
		end
	end

	local counterMult = cState.cfg.GetCounterMultiplier(attacker.class, target.class or "")
	local rawDamage = math.max(
		cState.cfg.MIN_DAMAGE,
		math.floor(effectiveAtk * counterMult - effectiveDef * 0.5 + 0.5)
	)

	local prevTargetHp = target.hp
	local actualDamage = math.min(prevTargetHp, rawDamage)
	local overkill = math.max(0, rawDamage - actualDamage)
	target.hp = prevTargetHp - actualDamage
	attacker.lastAttackAt = now

	local killedTargetIds: { string } = {}
	if target.hp <= 0 then
		target.hp = 0
		target.alive = false
		table.insert(killedTargetIds, target.unitId)
	end

	local splashHits: { any } = {}
	local totalEffectiveDamage = actualDamage
	if attacker.class == "Mage" and (atkClass.aoeRadius or 0) > 0 and opts and type(opts.nearbyEnemies) == "table" then
		local candidates = {}
		for _, enemy in ipairs(opts.nearbyEnemies) do
			if
				enemy.unitId ~= target.unitId
				and enemy.alive == true
				and (enemy.hp or 0) > 0
				and enemy.faction ~= attacker.faction
				and enemy.worldRunId == cState.worldRunId
			then
				local d = distance2D(target.x or 0, target.z or 0, enemy.x or 0, enemy.z or 0)
				if d <= atkClass.aoeRadius then
					table.insert(candidates, { unit = enemy, dist = d })
				end
			end
		end
		table.sort(candidates, function(a, b)
			if a.dist ~= b.dist then
				return a.dist < b.dist
			end
			return tostring(a.unit.unitId) < tostring(b.unit.unitId)
		end)

		local splashRaw = math.max(cState.cfg.MIN_DAMAGE, math.floor(rawDamage * atkClass.aoeDamageRatio + 0.5))
		local limit = math.min(#candidates, atkClass.aoeMaxTargets or 3)
		for i = 1, limit do
			local e = candidates[i].unit
			local prevHp = e.hp
			local dealt = math.min(prevHp, splashRaw)
			e.hp = prevHp - dealt
			totalEffectiveDamage += dealt
			local died = false
			if e.hp <= 0 then
				e.hp = 0
				e.alive = false
				died = true
				table.insert(killedTargetIds, e.unitId)
			end
			table.insert(splashHits, {
				unitId = e.unitId,
				damage = dealt,
				killed = died,
			})
		end
	end

	if battle then
		updateAuthoritativeBattle(battle, attacker, totalEffectiveDamage, killedTargetIds, now)
	end

	return true, {
		contextName = contextName,
		primaryTargetId = target.unitId,
		rawDamage = rawDamage,
		actualDamage = actualDamage,
		totalEffectiveDamage = totalEffectiveDamage,
		overkillExcluded = overkill,
		counterMultiplier = counterMult,
		killedTargetIds = killedTargetIds,
		splashHits = splashHits,
		battleCompleted = battle and battle.completed or false,
	}
end

-- P3-G0: Paid auto-replenishment wired to real R7 VillageNpcService.StartTraining
function ArmyCombatServiceV05.TryPaidAutoReplenish(
	cState: any,
	record: any,
	unit: any,
	deathId: string,
	now: number,
	opts: { [string]: any }?,
	deps: {
		VillageNpcService: any?,
		VillageConfigV05: any?,
		EconomyLedgerService: any?,
		EconomyConfigV05: any?,
		ProgressionResolver: any?,
		ProgressionConfigV05: any?,
		adapter: any?,
		coordinator: any?,
		startTrainingFn: ((any, any, number) -> (boolean, any))?,
	}?
): (boolean, any)
	if not opts or opts.autoReplenishEnabled ~= true then
		return false, { code = "AutoReplenishDisabled" }
	end
	if opts.isMergeReset == true then
		return false, { code = "BlockedOnMergeReset" }
	end
	if type(deathId) ~= "string" or deathId == "" then
		return false, { code = "MissingDeathId" }
	end
	if cState.processedAutoReplenishDeaths[deathId] then
		return true, { idempotent = true, operationId = cState.processedAutoReplenishDeaths[deathId] }
	end

	local opId = "autoreplenish:" .. deathId

	-- Prefer real R7 VillageNpcService.StartTraining with adapter + fence (zero forged cost!)
	if deps and deps.VillageNpcService and deps.adapter and opts.expectedSessionId then
		local r7Req = {
			operationId = opId,
			userId = opts.userId or unit.ownerUserId,
			expectedSessionId = opts.expectedSessionId,
			expectedRevision = opts.expectedRevision,
			expectedGeneration = opts.expectedGeneration or (record and record.kingdom and record.kingdom.generation) or 1,
			now = now,
			unitClass = unit.class,
			variantId = unit.variantId,
			sourceBuildingId = opts.trainingBuildingId or unit.sourceBuildingId,
		}
		local res = deps.VillageNpcService.StartTraining(deps.adapter, r7Req, deps, deps.coordinator)
		if res.status == "Committed" then
			cState.processedAutoReplenishDeaths[deathId] = opId
			cState.pendingReplenishRetries[deathId] = nil
			return true, {
				idempotent = res.isDuplicate == true,
				operationId = opId,
				trainingResult = res,
				newRevision = res.newRevision,
				authoritativeRecord = res.authoritativeRecord,
			}
		end
		-- Insufficient resources -> safe retryable waiting state (never free, never double-charged)
		local reasonStr = tostring(res.reason or "")
		if string.find(reasonStr, "Insufficient", 1, true) or string.find(reasonStr, "Yetersiz", 1, true) then
			cState.pendingReplenishRetries[deathId] = {
				deathId = deathId,
				userId = r7Req.userId,
				unitClass = unit.class,
				sourceBuildingId = r7Req.sourceBuildingId,
				queuedAt = now,
			}
			return false, { code = "PendingResources", retryable = true, detail = res }
		end
		return false, { code = "AutoReplenishTrainingRejected", retryable = false, detail = res }
	end

	-- Fallback delegate only when explicitly injected by caller (must not be free)
	local trainFn = deps and deps.startTrainingFn
	if type(trainFn) ~= "function" then
		return false, { code = "MissingTrainingDelegate" }
	end
	local ok, res = trainFn(record, {
		operationId = opId,
		unitClass = unit.class,
		buildingId = opts.trainingBuildingId or unit.sourceBuildingId,
	}, now)
	if not ok then
		return false, { code = "AutoReplenishTrainingRejected", detail = res }
	end
	cState.processedAutoReplenishDeaths[deathId] = opId
	return true, { idempotent = false, operationId = opId, trainingResult = res }
end

-- P3-G0: Durable real unit death (with optional adapter persistence) vs temporary copy isolation
function ArmyCombatServiceV05.ProcessUnitDeath(
	cState: any,
	record: any,
	unit: any,
	contextName: string,
	deathId: string,
	now: number,
	opts: { [string]: any }?,
	deps: { [string]: any }?
): (boolean, any)
	local ctxDef = cState.cfg.COMBAT_CONTEXTS[contextName]
	if not ctxDef then
		return false, { code = "InvalidCombatContext" }
	end
	if type(deathId) ~= "string" or deathId == "" then
		return false, { code = "MissingDeathId" }
	end
	if cState.processedKills[deathId] then
		return true, { idempotent = true, deathId = deathId }
	end

	cState.processedKills[deathId] = true
	unit.alive = false
	unit.hp = 0

	-- Temporary copy contexts (Encounter / ArmyDuel / CollectionArena) NEVER touch real NPCs or real army groups!
	if not ctxDef.realUnitLoss or unit.isTemporaryCopy == true then
		return true, {
			idempotent = false,
			realUnitDeleted = false,
			collectionPreserved = true,
			autoReplenish = nil,
		}
	end

	-- Remove real unit from mobile army group
	local grpId = cState.unitGroupMap[unit.unitId]
	if grpId then
		cState.unitGroupMap[unit.unitId] = nil
		local grp = cState.groups[grpId]
		if grp then
			for i, uid in ipairs(grp.unitIds) do
				if uid == unit.unitId then
					table.remove(grp.unitIds, i)
					break
				end
			end
		end
	end

	-- Durable persistent deletion when adapter + fence supplied (P3-G0 §6)
	local removedFromKingdom = false
	local newRevision = opts and opts.expectedRevision or nil
	local authRecord = record

	if deps and deps.adapter and opts and opts.userId and opts.expectedSessionId then
		local key = "player_" .. tostring(opts.userId)
		local opId = "unitdeath:" .. deathId
		local abortReason: string? = nil
		local isDup = false
		local okUpd, updated = pcall(function()
			return deps.adapter:UpdateAsync(key, function(oldData: any): any?
				abortReason = nil
				isDup = false
				if type(oldData) ~= "table" or oldData.schemaVersion ~= 8 then
					abortReason = "InvalidSchemaForDeath"
					return nil
				end
				local fence = oldData.operations and oldData.operations.sessionFence
				if not fence or fence.sessionId ~= opts.expectedSessionId then
					abortReason = "SessionFenceMismatch"
					return nil
				end
				if opts.expectedGeneration ~= nil and (oldData.kingdom.generation or 0) ~= opts.expectedGeneration then
					abortReason = "GenerationMismatch"
					return nil
				end
				if oldData.operations.rewardReceipts and oldData.operations.rewardReceipts[opId] then
					isDup = true
					return nil
				end
				if opts.expectedRevision ~= nil and (oldData.operations.saveRevision or 0) ~= opts.expectedRevision then
					abortReason = "RevisionMismatch"
					return nil
				end
				local nextRec = deepCopy(oldData)
				if type(nextRec.kingdom.soldiers) == "table" then
					for i, s in ipairs(nextRec.kingdom.soldiers) do
						if s.soldierId == unit.unitId or s.unitId == unit.unitId then
							table.remove(nextRec.kingdom.soldiers, i)
							removedFromKingdom = true
							break
						end
					end
				end
				nextRec.operations.saveRevision = (tonumber(nextRec.operations.saveRevision) or 0) + 1
				nextRec.operations.rewardReceipts = nextRec.operations.rewardReceipts or {}
				nextRec.operations.rewardReceipts[opId] = {
					operationId = opId,
					kind = "UnitDeath",
					status = "Committed",
					source = contextName,
					fingerprint = "UnitDeath|" .. tostring(unit.unitId) .. "|" .. tostring(deathId),
					committedAt = now,
					revision = nextRec.operations.saveRevision,
				}
				return nextRec
			end)
		end)
		if abortReason ~= nil then
			cState.processedKills[deathId] = nil
			return false, { code = abortReason }
		end
		if not okUpd or type(updated) ~= "table" then
			cState.processedKills[deathId] = nil
			return false, { code = "DeathPersistUnknown", detail = tostring(updated) }
		end
		if isDup then
			return true, { idempotent = true, deathId = deathId, authoritativeRecord = updated }
		end
		authRecord = updated
		newRevision = updated.operations.saveRevision
		-- Sync in-memory record if provided
		if type(record) == "table" and type(record.kingdom) == "table" then
			record.kingdom.soldiers = deepCopy(updated.kingdom.soldiers)
			if type(record.operations) == "table" then
				record.operations.saveRevision = updated.operations.saveRevision
			end
		end
	elseif record and record.kingdom and type(record.kingdom.soldiers) == "table" then
		for i, s in ipairs(record.kingdom.soldiers) do
			if s.soldierId == unit.unitId or s.unitId == unit.unitId then
				table.remove(record.kingdom.soldiers, i)
				removedFromKingdom = true
				break
			end
		end
	end

	local replenishResult = nil
	if ctxDef.allowAutoReplenish and opts and opts.autoReplenishEnabled == true then
		local replOpts = deepCopy(opts)
		if newRevision ~= nil then
			replOpts.expectedRevision = newRevision
		end
		local rOk, rRes = ArmyCombatServiceV05.TryPaidAutoReplenish(cState, authRecord, unit, deathId, now, replOpts, deps)
		replenishResult = { ok = rOk, result = rRes }
		if rOk and type(rRes) == "table" and rRes.newRevision ~= nil then
			newRevision = rRes.newRevision
			authRecord = rRes.authoritativeRecord or authRecord
		end
	end

	return true, {
		idempotent = false,
		realUnitDeleted = removedFromKingdom,
		collectionPreserved = true,
		newRevision = newRevision,
		authoritativeRecord = authRecord,
		autoReplenish = replenishResult,
	}
end

function ArmyCombatServiceV05.BuildArmyHudSnapshot(cState: any, userId: number): { [string]: any }
	local groupsSummary = {}
	for gid, grp in pairs(cState.groups) do
		if grp.userId == userId then
			table.insert(groupsSummary, {
				groupId = gid,
				formation = grp.formation,
				unitCount = #grp.unitIds,
				activeCommand = grp.activeCommand,
				commandGeneration = grp.commandGeneration,
			})
		end
	end
	table.sort(groupsSummary, function(a, b)
		return a.groupId < b.groupId
	end)
	return {
		worldRunId = cState.worldRunId,
		groupCount = #groupsSummary,
		groups = groupsSummary,
	}
end

return ArmyCombatServiceV05
