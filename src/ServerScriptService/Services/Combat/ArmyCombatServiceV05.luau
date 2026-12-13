--!strict
-- ArmyCombatServiceV05.luau
-- R12: Single attack authority (F02), +25% counter triangle, deterministic Mage
-- AoE, overkill-excluded damage, kill dedup, 4 positional formations with zero
-- hidden stat multipliers, army group isolation & guard protection, command
-- generation fencing (F07), real vs copy unit death separation, and opt-in paid
-- auto-replenishment delegating to R7 VillageNpcService.
-- Pure standalone module (0 require(), 0 direct DataStoreService bindings).

local ArmyCombatServiceV05 = {}

local function isFiniteNumber(v: any): boolean
	return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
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
		processedKills = {}, -- [killId] = true
		processedAutoReplenishDeaths = {}, -- [deathId] = operationId
	}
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

	-- Validate no guard hijacking and no double-group membership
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
		if u.isGuard == true then
			return false, { code = "GuardUnitProtected", unitId = uid }
		end
		local existingGroup = cState.unitGroupMap[uid]
		if existingGroup ~= nil and existingGroup ~= groupId then
			return false, { code = "UnitAlreadyInAnotherGroup", unitId = uid, existingGroupId = existingGroup }
		end
	end

	-- Clear old memberships for this group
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
		damageMultiplier = 1.0, -- Explicitly 1.0 (no hidden formation damage buffs)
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
		-- F07: Stop / Hold / Return immediately bump commandGeneration & clear attack target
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
	if attacker.worldRunId ~= cState.worldRunId or target.worldRunId ~= cState.worldRunId then
		return false, { code = "StaleWorldRunId" }
	end
	if opts and opts.expectedChunkGeneration ~= nil and attacker.chunkGeneration ~= opts.expectedChunkGeneration then
		return false, { code = "StaleChunkGeneration" }
	end
	if opts and opts.expectedNpcGeneration ~= nil and attacker.npcGeneration ~= opts.expectedNpcGeneration then
		return false, { code = "StaleNpcGeneration" }
	end
	if opts and opts.expectedCommandGeneration ~= nil and attacker.commandGeneration ~= opts.expectedCommandGeneration then
		return false, { code = "StaleCommandGeneration" }
	end

	-- Hostility check
	if attacker.faction == target.faction then
		return false, { code = "NotHostile" }
	end
	if attacker.ownerUserId ~= nil and attacker.ownerUserId == target.ownerUserId then
		return false, { code = "FriendlyFireBlocked" }
	end

	-- Safe village ring protection
	if opts and opts.inSafeVillageRing == true and opts.isBanditCounterattack ~= true then
		return false, { code = "SafeRingProtected" }
	end

	local atkClass = cState.cfg.CLASSES[attacker.class]
	if not atkClass then
		return false, { code = "UnknownAttackerClass" }
	end

	-- Single attack cooldown authority (F02: applies equally to WorldBoss and normal enemies)
	local cooldown = attacker.attackCooldown or atkClass.attackCooldown
	if attacker.lastAttackAt ~= nil and (now - attacker.lastAttackAt) < cooldown then
		return false, { code = "OnCooldown", remaining = cooldown - (now - attacker.lastAttackAt) }
	end

	-- Range check
	local dist = distance2D(attacker.x or 0, attacker.z or 0, target.x or 0, target.z or 0)
	local range = attacker.attackRange or atkClass.attackRange
	if dist > range then
		return false, { code = "OutOfRange", distance = dist, range = range }
	end

	-- Ranged Line-of-Sight check
	if atkClass.isRanged and opts and type(opts.losChecker) == "function" then
		local hasLos = opts.losChecker(attacker, target)
		if not hasLos then
			return false, { code = "LineOfSightBlocked" }
		end
	end

	-- Evaluate effective attack and defense via R9 ModifierServiceV05 when available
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

	-- Overkill-excluded actual damage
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

	-- Deterministic Mage AoE splash
	local splashHits: { any } = {}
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

	return true, {
		contextName = contextName,
		primaryTargetId = target.unitId,
		rawDamage = rawDamage,
		actualDamage = actualDamage,
		overkillExcluded = overkill,
		counterMultiplier = counterMult,
		killedTargetIds = killedTargetIds,
		splashHits = splashHits,
	}
end

function ArmyCombatServiceV05.TryPaidAutoReplenish(
	cState: any,
	record: any,
	unit: any,
	deathId: string,
	now: number,
	opts: { [string]: any }?,
	deps: {
		VillageNpcService: any?,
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

	-- Idempotent dedup by deathId
	if cState.processedAutoReplenishDeaths[deathId] then
		return true, { idempotent = true, operationId = cState.processedAutoReplenishDeaths[deathId] }
	end

	local opId = "autoreplenish:" .. deathId
	local trainReq = {
		operationId = opId,
		npcType = "Soldier",
		soldierClass = unit.class,
		buildingId = opts.trainingBuildingId or unit.sourceBuildingId,
		cost = opts.trainingCost,
		durationSeconds = opts.trainingDurationSeconds,
	}

	local trainFn = (deps and deps.startTrainingFn)
		or (deps and deps.VillageNpcService and deps.VillageNpcService.StartTraining)
	if type(trainFn) ~= "function" then
		return false, { code = "MissingTrainingDelegate" }
	end

	-- Paid replenishment ALWAYS goes through training service (never free)
	local ok, res = trainFn(record, trainReq, now)
	if not ok then
		return false, { code = "AutoReplenishTrainingRejected", detail = res }
	end

	cState.processedAutoReplenishDeaths[deathId] = opId
	return true, {
		idempotent = false,
		operationId = opId,
		trainingResult = res,
	}
end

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

	-- Remove from mobile army group if present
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

	-- Temporary copy contexts (Encounter / ArmyDuel / CollectionArena) NEVER delete real NPCs
	if not ctxDef.realUnitLoss then
		return true, {
			idempotent = false,
			realUnitDeleted = false,
			collectionPreserved = true,
			autoReplenish = nil,
		}
	end

	-- Real open-world death: remove real soldier from kingdom, NEVER touch permanent collection
	local removedFromKingdom = false
	if record and record.kingdom and type(record.kingdom.soldiers) == "table" then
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
		local rOk, rRes = ArmyCombatServiceV05.TryPaidAutoReplenish(cState, record, unit, deathId, now, opts, deps)
		replenishResult = { ok = rOk, result = rRes }
	end

	return true, {
		idempotent = false,
		realUnitDeleted = removedFromKingdom,
		collectionPreserved = true,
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
